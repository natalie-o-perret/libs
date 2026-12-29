-module(bench_torrent).
-export([run/0]).
-import(bench_runner,[compare/5]).

run() ->
    {ok,_} = application:ensure_all_started(crypto),
    Integers = iolist_to_binary(["l", [["i",integer_to_binary(I),"e"] || I <- lists:seq(1,64)],"e"]),
    compare(39,"Decode a bencoded list of 64 integers","beencode",
        fun() -> {ok,{items,Items}} = gleam_torrent@bencode:decode(Integers),
                 [N || {integer,N} <:- Items] end,
        fun() -> {ok,{b_list,Items}} = beencode:decode(Integers),
                 [N || {b_int,N} <:- Items] end),

    Bits = <<(binary:copy(<<85>>,511))/binary,248>>,
    compare(40,"Validate 4093-piece bitfield length and padding","Erlang bit syntax",
        fun() -> gleam_torrent@bitfield:validate(Bits,4093) end,
        fun() -> validate(Bits,4093) end),

    Payload = binary:copy(<<"ABCD">>,4096),
    Hash = crypto:hash(sha,Payload),
    Torrent = <<"d4:infod6:lengthi16384e4:name4:demo12:piece lengthi16384e6:pieces20:",Hash/binary,"ee">>,
    compare(41,"Single-file torrent name, length and v1 info hash","beencode + OTP crypto",
        fun() -> {ok,Meta} = gleam_torrent@metainfo:decode(Torrent),
                 {element(2,Meta),gleam_torrent@metainfo:total_length(Meta),element(3,Meta)} end,
        fun() -> info(Torrent) end),

    Frames = [<<13:32,6,I:32,0:32,16384:32>> || I <- lists:seq(0,63)],
    compare(42,"Decode 64 BEP 3 request frames","Erlang bit syntax",
        fun() -> [begin {ok,{Msg,<<>>}} = gleam_torrent@peer:decode(Frame),
                         Msg end || Frame <- Frames] end,
        fun() -> [request(Frame) || Frame <- Frames] end),

    Blocks = [{16384, binary:copy(<<"Z">>,16384)}, {0,Payload}],
    Digest = crypto:hash(sha,[Payload,proplists:get_value(16384,Blocks)]),
    compare(43,"Assemble and verify two reversed 16 KiB blocks","OTP maps + crypto",
        fun() -> {ok,Piece} = gleam_torrent@piece:new(0,Digest,32768),
                 Filled = lists:foldl(fun({Offset,Data},P) ->
                     {ok,Next} = gleam_torrent@piece:store(P,Offset,Data), Next
                 end, Piece, Blocks),
                 {ok,Bytes} = gleam_torrent@piece:data(Filled), Bytes end,
        fun() -> assemble(Blocks,Digest) end),

    Addresses = << <<192,0,2,I,6881:16>> || I <- lists:seq(1,12) >>,
    Reply = <<"d8:intervali900e5:peers72:",Addresses/binary,"e">>,
    compare(44,"Read tracker interval and 12 compact peers","beencode + OTP inet",
        fun() -> {ok,{response,I,_,_,_,_,Ps}} = gleam_torrent@tracker:decode(Reply),
                 {I,Ps} end,
        fun() -> tracker(Reply) end).

validate(Bin,N) when N >= 0, N =< 134217728 ->
    Pad = (8 - N rem 8) rem 8,
    case Bin of
        <<_:N,0:Pad>> -> {ok,nil};
        _ -> {error, invalid}
    end.

%% Only the common single-file v1 fields are requested here.
info(Bytes) ->
    {ok,{b_dict,#{<<"info">> := {b_dict,Info}=Value}}} = beencode:decode(Bytes),
    #{<<"name">> := {b_string,Name}, <<"length">> := {b_int,Size},
      <<"piece length">> := {b_int,N}, <<"pieces">> := {b_string,Hashes}} = Info,
    true = N > 0 andalso Size >= 0 andalso byte_size(Hashes) =:= 20*((Size+N-1) div N),
    {Name,Size,crypto:hash(sha,beencode:encode(Value))}.

request(<<13:32,6,I:32,O:32,N:32>>) when N >= 1, N =< 16384 -> {request,I,O,N}.

assemble(Blocks,Hash) ->
    Indexed = lists:foldl(fun({Offset,Data},Acc)
            when Offset rem 16384 =:= 0, byte_size(Data) =:= 16384 ->
        Data = maps:get(Offset,Acc,Data),
        Acc#{Offset => Data}
    end,#{},Blocks),
    Bytes = iolist_to_binary([maps:get(I,Indexed) || I <- [0,16384]]),
    Hash = crypto:hash(sha,Bytes),
    Bytes.

tracker(Reply) ->
    {ok,{b_dict,#{<<"interval">> := {b_int,I}, <<"peers">> := {b_string,Ps}}}} =
        beencode:decode(Reply),
    true = byte_size(Ps) rem 6 =:= 0,
    {I,[{peer,list_to_binary(inet:ntoa({A,B,C,D})),Port} ||
         <<A,B,C,D,Port:16>> <= Ps]}.
