-module(bench_irc).
-export([run/0]).
-import(bench_runner,[compare/5,selected/1]).

run() ->
    Line = <<":alice!user@localhost PRIVMSG #room :hello, world">>,
    compare(26,"Parse prefixed IRC PRIVMSG and trailing text","irc_parser",
        fun() -> {ok,{message,[],{some,{prefix,N,U,H}},Cmd,Args}} = gleam_irc:parse(Line),
                 {<<N/binary,"!",U/binary,"@",H/binary>>,Cmd,Args} end,
        fun() -> {ircmesg,From,Cmd,Args} = irc_parser:parse(Line),
                 {list_to_binary(From),list_to_binary(Cmd),lists:map(fun list_to_binary/1,Args)} end),
    case selected(27) of true -> ping(); false -> ok end,

    User = <<"client">>, Password = <<"fixture-password">>,
    compare(28,"Encode one SASL PLAIN response on trusted transport","OTP base64",
        fun() -> {ok,Chunks} = gleam_irc@sasl:plain(<<>>,User,Password,true), Chunks end,
        fun() -> plain(User,Password) end),

    Names = [<<"alice">>,<<"bad name">>,<<"Phone-42">>,<<"[guest]">>,<<"9user">>,
             <<"dev_1">>,<<"-nick">>,binary:copy(<<"a">>,31)],
    {ok,Pattern} = re:compile(<<"^[A-Za-z\\x5b-\\x60{}|][A-Za-z0-9\\x5b-\\x60{}|-]{0,29}\\z">>),
    compare(29,"Server nickname validation for 8 candidates","OTP re (compiled)",
        fun() -> [gleam_irc@server:valid_nick(N) || N <- Names] end,
        fun() -> [re:run(N,Pattern,[{capture,none}]) =:= match || N <- Names] end),

    case selected(30) of true -> history(); false -> ok end,
    Allowed = [<<"PRIVMSG">>, <<"NOTICE">>, <<"JOIN">>, <<"PART">>, <<"NICK">>, <<"TOPIC">>,
               <<"MODE">>, <<"WHO">>, <<"WHOIS">>, <<"WHOWAS">>, <<"NAMES">>, <<"LIST">>,
               <<"AWAY">>, <<"KICK">>, <<"INVITE">>, <<"ISON">>, <<"USERHOST">>, <<"MOTD">>,
               <<"LUSERS">>, <<"QUIT">>],
    Permit = sets:from_list(Allowed),
    Inputs = [{message,[{<<"a">>,<<"v">>}],{some,{prefix,<<"n">>,<<"u">>,<<"h">>}},C,[<<"#room">>]}
              || C <- Allowed++[<<"PASS">>,<<"OPER">>]],
    compare(31,"Bouncer filter 22 commands and strip untrusted tags","OTP sets",
        fun() -> [gleam_irc@bouncer:filter(M) || M <- Inputs] end,
        fun() -> [case sets:is_element(C,Permit) of
                     true -> {ok,{message,[],none,C,Args}};
                     false -> {error,<<"command not allowed through relay">>}
                 end || {message,_,_,C,Args} <- Inputs] end),

    Offer = <<"file.bin 2130706433 4242 16384">>,
    compare(32,"Parse active DCC SEND offer with integer IPv4","OTP binary:split",
        fun() -> {ok,V} = gleam_irc@dcc:parse_send(Offer), V end,
        fun() -> offer(Offer) end),

    Notice = <<"#7 42x [12.5M] fixture archive.zip">>,
    {ok,Pack} = re:compile(<<"^#([0-9]+) +([0-9]+)x +\\[([0-9]+(?:\\.[0-9]+)?)([KMG]?)\\] +(.+)\\z">>),
    compare(33,"Decode a decimal-size XDCC pack notice","OTP re (compiled)",
        fun() -> {ok,V} = gleam_irc@xdcc:parse_notice(Notice), V end,
        fun() -> pack(Notice,Pack) end).

plain(User,Password) ->
    true = User =/= <<>>,
    nomatch = binary:match(<<User/binary,Password/binary>>,<<0>>),
    Chunk = base64:encode(<<0,User/binary,0,Password/binary>>),
    true = byte_size(Chunk) < 400, [Chunk].

%% Both callbacks consume one control line on an established connection,
%% recognise a PING and return the PONG observed by the other endpoint.
ping() ->
    {ok,L} = gen_tcp:listen(0,[binary,{packet,line},{ip,{127,0,0,1}},{active,false}]),
    {ok,{_,Port}} = inet:sockname(L),
    {ok,{tcp,Tcp}=Socket} = gleam_irc@transport:connect(<<"127.0.0.1">>,Port,false),
    {ok,S} = gen_tcp:accept(L,5000),
    gen_tcp:close(L),
    try
        compare(27,"Client PING to PONG on established loopback stream","irc_parser + gen_tcp",
            fun() ->
                ok = gen_tcp:send(S,<<"PING cookie\r\n">>),
                {ok,_} = gleam_irc@client:'receive'(Socket),
                {ok,Pong} = gen_tcp:recv(S,0,5000), Pong
            end,
            fun() ->
                ok = gen_tcp:send(S,<<"PING cookie\r\n">>),
                {ok,Raw} = gen_tcp:recv(Tcp,0,5000),
                {ircmesg,[],"PING",[Arg]} = irc_parser:parse(string:trim(Raw,trailing)),
                ok = gen_tcp:send(Tcp,["PONG ",Arg,"\r\n"]),
                {ok,Pong} = gen_tcp:recv(S,0,5000), Pong
            end)
    after gleam_irc@transport:close(Socket), gen_tcp:close(S) end.

history() ->
    Entries = [begin
        Channel = case I rem 2 of 0 -> <<"#room">>; 1 -> <<"#test">> end,
        {entry,I,integer_to_binary(I),Channel,gleam_irc:message(<<"PRIVMSG">>,[Channel,<<"line">>])}
    end || I <- lists:seq(1,256)],
    {ok,Empty} = gleam_irc@history:new(256),
    History = lists:foldl(fun(E,H) -> gleam_irc@history:append(H,E) end,Empty,Entries),
    Newest = lists:reverse(Entries),
    compare(30,"Latest 16 of 256 entries across two IRC channels","OTP lists + string",
        fun() -> {ok,Page} = gleam_irc@history:select(History,<<"#Room">>,latest,16), Page end,
        fun() -> latest(Newest,fold_name(<<"#Room">>),16,[]) end).

latest([],_,_,Acc) -> {Acc,true};
latest([{entry,_,_,Target,_}=E|Rest],Folded,N,Acc) ->
    case fold_name(Target) =:= Folded of
        true when N =:= 0 -> {Acc,false};
        true -> latest(Rest,Folded,N-1,[E|Acc]);
        false -> latest(Rest,Folded,N,Acc)
    end.

fold_name(S) ->
    << <<(case C of 91 -> 123; 93 -> 125; 92 -> 124; 94 -> 126; _ -> C end)>>
       || <<C>> <= string:lowercase(S) >>.

offer(Bin) ->
    [File,A,P,S] = binary:split(Bin,<<" ">>,[global,trim_all]),
    false = lists:member(File,[<<>>,<<".">>,<<"..">>]),
    nomatch = binary:match(File,[<<"/">>,<<"\\">>,<<"\r">>,<<"\n">>,<<0>>,<<1>>]),
    Address = binary_to_integer(A), Port = binary_to_integer(P), Size = binary_to_integer(S),
    true = Address >= 0 andalso Address < 4294967296 andalso Port > 0 andalso Port < 65536
           andalso Size >= 0 andalso Size < 9223372036854775808,
    {offer,File,Address,Port,Size,0}.

pack(Notice,Pattern) ->
    {match,[N,G,Value,Suffix,File]} = re:run(Notice,Pattern,[{capture,all_but_first,binary}]),
    Unit = case Suffix of <<"K">> -> 1024; <<"M">> -> 1048576; <<"G">> -> 1073741824; _ -> 1 end,
    Number = binary_to_integer(N),
    Size = case binary:match(Value,<<".">>) of
        nomatch -> binary_to_integer(Value);
        _ -> binary_to_float(Value)
    end,
    true = Number > 0 andalso Size =< 8000000000,
    {pack,Number,binary_to_integer(G),trunc(Size*Unit),string:trim(File)}.
