-module(bench_ftp).
-export([run/0]).
-include_lib("kernel/include/file.hrl").
-include_lib("public_key/include/public_key.hrl").
-import(bench_runner,[compare/5,selected/1,scratch/1]).

run() ->
    Reply = <<"220 Welcome to the transfer service\r\n">>,
    compare(20,"Parse FTP greeting code and text","OTP ftp_response",
        fun() -> {ok,{Code,true,Text}} = gleam_ftp:reply_line(Reply), {Code,Text} end,
        fun() ->
            {ok,Line,<<>>} = ftp_response:parse_lines(Reply,[],start),
            {N,[$ |Text]} = string:to_integer(Line),
            {N,list_to_binary(string:trim(Text,trailing))}
        end),
    Payload = binary:copy(<<0,1,13,10,255,1,2,3>>,512),
    Session = gleam_ftp@server:new(fun(User,Pass) ->
        User =:= <<"demo">> andalso Pass =:= <<"fixture">>
    end),
    case selected(21) of
        true -> transfer(Session,Payload);
        false -> ok
    end,
    case selected(22) of
        true -> secure();
        false -> ok
    end,
    Path = <<"/fixture.bin">>,
    compare(23,"Put and get a 4 KiB file in memory","OTP maps (root files)",
        fun() ->
            {ok,S} = gleam_ftp@server:put(Session,Path,Payload),
            {ok,Data} = gleam_ftp@server:get(S,Path), Data
        end,
        fun() -> virtual_file(#{<<"/">> => directory},Path,Payload) end),
    case selected(24) of
        true -> read_file(Payload);
        false -> ok
    end,
    Config = <<"root=\"/srv/ftp\"\n[server]\nlisten=\"127.0.0.1:2345\"\n"
               "[[users]]\nname=\"demo\"\npassword=\"fixture\"\n">>,
    compare(25,"Read FTP root, loopback port and one user from TOML","tom + Erlang patterns",
        fun() ->
            {ok,{config,Root,Port,_,_,_,_,_,[{user,U,P}]}} = gleam_ftp@config:parse(Config),
            {Root,Port,U,P}
        end,
        fun() ->
            {ok,#{<<"root">> := {string,Root},<<"server">> := {table,Server},
                  <<"users">> := {array_of_tables,[User]}}} = tom:parse(Config),
            #{<<"listen">> := {string,<<"127.0.0.1:",Raw/binary>>}} = Server,
            Port = binary_to_integer(Raw),
            true = Port >= 0 andalso Port =< 65535,
            #{<<"name">> := {string,U}, <<"password">> := {string,P}} = User,
            {Root,Port,U,P}
        end).

%% Reuse two independent authenticated control streams to the same daemon.
transfer(Session,Payload) ->
    {ok,_} = application:ensure_all_started(ftp),
    {ok,Stock} = gleam_ftp@server:put(Session,<<"/fixture.bin">>,Payload),
    {ok,Daemon} = gleam_ftp@daemon:start(Stock,0),
    try
        Port = gleam_ftp@daemon:port(Daemon),
        {ok,G} = gleam_ftp@client:connect(<<"127.0.0.1">>,Port,false),
        try
            {ok,nil} = gleam_ftp@client:login(G,<<"demo">>,<<"fixture">>),
            {ok,nil} = gleam_ftp@client:representation(G,false),
            {ok,E} = ftp:open({127,0,0,1},[{port,Port},{mode,passive},{timeout,5000}]),
            try
                ok = ftp:user(E,"demo","fixture"),
                ok = ftp:type(E,binary),
                compare(21,"Passive binary RETR 4 KiB on loopback","OTP ftp:recv_bin",
                    fun() ->
                        {ok,Payload} = gleam_ftp@client:retrieve(G,<<"fixture.bin">>,4096),
                        Payload
                    end,
                    fun() -> {ok,Payload} = ftp:recv_bin(E,"fixture.bin"), Payload end)
            after ftp:close(E) end
        after gleam_ftp@client:close(G) end
    after gleam_ftp@daemon:stop(Daemon) end.

%% Both paths upgrade a passive TCP stream with the same ephemeral CA, SNI
%% and HTTPS hostname matcher. The listener only sends a control greeting.
secure() ->
    {ok,_} = application:ensure_all_started(ssl),
    CertOpts = [{digest,sha256},{key,{rsa,2048,65537}}],
    %% A runner's short hostname can differ from OTP's default certificate name.
    Name = "localhost",
    San = #'Extension'{extnID = ?'id-ce-subjectAltName',
                       extnValue = [{dNSName,Name}], critical = false},
    Peer = [{extensions,[San]}|CertOpts],
    Identity = public_key:pkix_test_data(#{root=>CertOpts,intermediates=>[],peer=>Peer}),
    true = public_key:pkix_verify_hostname(proplists:get_value(cert,Identity),[{dns_id,Name}]),
    false = public_key:pkix_verify_hostname(proplists:get_value(cert,Identity),[{dns_id,"other.invalid"}]),
    Roots = proplists:get_value(cacerts,Identity),
    {ok,L} = ssl:listen(0,[binary,{ip,{127,0,0,1}},{active,false}|Identity]),
    {ok,{_,Port}} = ssl:sockname(L),
    Acceptor = spawn_link(fun() -> greetings(L) end),
    try
        Opts = [{verify,verify_peer},{cacerts,Roots},{server_name_indication,Name},
                {customize_hostname_check,[{match_fun,public_key:pkix_verify_hostname_match_fun(https)}]}],
        compare(22,"FTPS verified TLS handshake and greeting on loopback","OTP ssl",
            fun() ->
                {ok,Tcp} = gleam_ftp@transport:connect(<<"127.0.0.1">>,Port,true),
                {ok,Tls} = gleam_ftp@transport:upgrade_with_roots(Tcp,list_to_binary(Name),Roots),
                try {ok,Line} = gleam_ftp@transport:receive_line(Tls), Line
                after gleam_ftp@transport:close(Tls) end
            end,
            fun() ->
                {ok,Tcp} = gen_tcp:connect("127.0.0.1",Port,[binary,{active,false},{packet,line},
                    {packet_size,512},{send_timeout,5000},{send_timeout_close,true}],5000),
                {ok,Tls} = ssl:connect(Tcp,Opts,5000),
                try {ok,Line} = ssl:recv(Tls,0,5000), Line
                after ssl:close(Tls) end
            end)
    after unlink(Acceptor), ssl:close(L), exit(Acceptor,shutdown) end.

greetings(L) ->
    case ssl:transport_accept(L) of
        {ok,S} ->
            {ok,T} = ssl:handshake(S,5000),
            ok = ssl:send(T,<<"220 ready\r\n">>),
            ssl:close(T),
            greetings(L);
        {error,closed} -> ok
    end.

virtual_file(Files,Path,Bytes) ->
    [Root = <<"/">>, Name] = filename:split(Path),
    directory = maps:get(Root,Files),
    false = lists:member(Name,[<<".">>,<<"..">>]),
    false = maps:get(Path,Files,undefined) =:= directory,
    Next = maps:put(Path,{file,Bytes},Files),
    true = map_size(Next) =< 1000,
    true = lists:sum([byte_size(B) || {file,B} <- maps:values(Next)]) =< 16777216,
    {file,Data} = maps:get(Path,Next),
    Data.

read_file(Payload) ->
    Root = list_to_binary(filename:absname(scratch("ftp"))),
    ok = file:make_dir(Root),
    File = filename:join(Root,"fixture.bin"),
    ok = file:write_file(File,Payload),
    {ok,Fs} = gleam_ftp@filesystem:os(Root),
    Read = element(2,Fs),
    compare(24,"Read a 4 KiB file from a warmed local directory","OTP global + file:read_file",
        fun() -> {ok,Payload} = Read(<<"/fixture.bin">>), Payload end,
        fun() ->
            {ok,Payload} = bench_runner:root_file(Root,<<"/fixture.bin">>,
                fun(P,#file_info{size=S}) when S =< 16777216 -> file:read_file(P) end),
            Payload
        end).
