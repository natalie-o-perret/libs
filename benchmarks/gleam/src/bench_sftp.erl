-module(bench_sftp).
-export([run/0]).
-import(bench_runner,[compare/5,selected/1,scratch/1]).
-include_lib("kernel/include/file.hrl").

run() ->
    Attr = <<15:32,4096:64,1001:32,1002:32,33188:32,17000:32,18000:32>>,
    compare(34,"Decode SFTP v3 size, ownership, permissions and times","OTP ssh_xfer",
        fun() ->
            {ok,{{attributes,{some,S},{some,{U,G}},{some,M},{some,{A,B}},[]},<<>>}} =
                gleam_sftp@attrs:decode(Attr),
            {S,U,G,M,A,B}
        end,
        fun() ->
            {{ssh_xfer_attr,_,S,U,G,M,A,_,_,_,B,_,_,_,_},<<>>} = ssh_xfer:decode_ATTR(3,Attr),
            {S,U,G,M,A,B}
        end),
    Payload = binary:copy(<<0,255,1,2>>,1024),
    Root = list_to_binary(filename:absname(scratch("sftp"))),
    ok = file:make_dir(Root),
    File = filename:join(Root,<<"sample.bin">>),
    ok = file:write_file(File,Payload),
    case selected(35) orelse selected(38) of
        true -> ssh_cases(Root,Payload);
        false -> ok
    end,
    case selected(36) of true -> memory(Payload); false -> ok end,
    case selected(37) of true -> disk(Root); false -> ok end.

memory(Payload) ->
    {ok,S} = gleam_sftp@server:put(gleam_sftp@server:new(),<<"/sample.bin">>,Payload),
    Open = {open,<<"/sample.bin">>,1,gleam_sftp@attrs:empty()},
    {FS,{handle,H}} = gleam_sftp@server:handle(S,Open),
    {ok,Ram} = file:open(Payload,[ram,binary,read]),
    try
        compare(36,"Read 1024 bytes at offset 128 on open memory handle","OTP ram_file",
            fun() ->
                {FS,{data,Bytes}} = gleam_sftp@server:handle(FS,{read,H,128,1024}), Bytes
            end,
            fun() -> {ok,Bytes} = file:pread(Ram,128,1024), Bytes end)
    after file:close(Ram) end.

disk(Root) ->
    {ok,FS} = gleam_sftp@osfs:new(Root),
    try
        compare(37,"Stat file size, owner, mode and times on warm disk","OTP global + file:read_link_info",
            fun() ->
                {FS,{attrs,Attrs}} = gleam_sftp@osfs:handle(FS,{stat,<<"/sample.bin">>}),
                Attrs
            end,
            fun() ->
                #file_info{size=S,uid=U,gid=G,mode=M,atime=A,mtime=B} =
                    bench_runner:root_file(Root,<<"/sample.bin">>,fun(_,Info) -> Info end),
                {attributes,{some,S},{some,{U,G}},{some,M},{some,{A,B}},[]}
            end)
    after gleam_sftp@osfs:close_all(FS) end.

ssh_cases(Root,Payload) ->
    HostDir = list_to_binary(filename:absname(scratch("host"))),
    UserDir = list_to_binary(filename:absname(scratch("user"))),
    {ok,Public} = file:read_file(filename:join(HostDir,"ssh_host_ed25519_key.pub")),
    {ok,L} = gen_tcp:listen(0,[{ip,{127,0,0,1}}]),
    {ok,{_,Port}} = inet:sockname(L),
    gen_tcp:close(L),
    {ok,Daemon} = gleam_sftp@ssh:listen(
        {server_config,<<"127.0.0.1">>,Port,Root,HostDir,UserDir,<<"demo">>,10000}),
    try
        ok = file:write_file(filename:join(UserDir,"known_hosts"),
            ["[127.0.0.1]:",integer_to_binary(Port)," ",Public]),
        Local = fun() ->
            Config = {client_config,<<"127.0.0.1">>,Port,<<"demo">>,UserDir,10000},
            {ok,Conn} = gleam_sftp@ssh:connect(Config),
            {ok,C} = gleam_sftp@client:connect(gleam_sftp@ssh:channel(Conn)),
            {Conn,C}
        end,
        Otp = fun() ->
            {ok,P,Conn} = ssh_sftp:start_channel("127.0.0.1",Port,
                [{user,"demo"},{user_dir,binary_to_list(UserDir)},
                 {auth_methods,"publickey"},{user_interaction,false},
                 {silently_accept_hosts,false},{save_accepted_host,false},
                 {sftp_vsn,3},{connect_timeout,10000}]),
            {Conn,P}
        end,
        case selected(35) of
            true -> read_ssh(Local,Otp,Payload);
            false -> ok
        end,
        compare(38,"Authenticate SSH key, start v3 channel, stat file and close","OTP ssh_sftp",
            fun() ->
                {Conn,C} = Local(),
                try
                    {ok,{_,{attributes,{some,Size},_,_,_,_}}} =
                        gleam_sftp@client:stat(C,<<"/sample.bin">>), Size
                after gleam_sftp@ssh:close(Conn) end
            end,
            fun() ->
                {Conn,P} = Otp(),
                try
                    {ok,#file_info{size=Size}} = ssh_sftp:read_file_info(P,"/sample.bin",5000),
                    Size
                after ssh_sftp:stop_channel(P), ssh:close(Conn) end
            end)
    after gleam_sftp@ssh:stop(Daemon) end.

read_ssh(Local,Otp,Payload) ->
    {Conn,Initial} = Local(),
    put(gleam_client,Initial),
    try
        {Session,P} = Otp(),
        try
            compare(35,"SFTP open, read 4 KiB and close on established SSH","OTP ssh_sftp",
                fun() ->
                    {ok,{C1,F}} = gleam_sftp@client:open(get(gleam_client),<<"/sample.bin">>),
                    {ok,{C2,F2,{some,Payload}}} = gleam_sftp@client:read(C1,F,4096),
                    {ok,C3} = gleam_sftp@client:close_file(C2,F2),
                    put(gleam_client,C3), Payload
                end,
                fun() ->
                    {ok,F} = ssh_sftp:open(P,"/sample.bin",[read,binary],5000),
                    try {ok,Payload} = ssh_sftp:read(P,F,4096,5000), Payload
                    after ssh_sftp:close(P,F,5000) end
                end)
        after ssh_sftp:stop_channel(P), ssh:close(Session) end
    after gleam_sftp@ssh:close(Conn), erase(gleam_client) end.
