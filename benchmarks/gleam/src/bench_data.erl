-module(bench_data).
-export([run/0]).
-import(bench_runner,[compare/5]).

run() ->
    {ok,_} = application:ensure_all_started(yamerl),
    Nums = lists:seq(1,64),
    Fields = maps:from_list([{integer_to_binary(I), {number, integer_to_binary(I)}} || I <- Nums]),
    compare(1, "Order 64 scalar object children by key", "OTP lists:keysort",
        fun() -> gleam_data:children({object,Fields}) end,
        fun() -> [{{key,K},V} || {K,V} <- lists:keysort(1,maps:to_list(Fields))] end),

    Keys = [<<"user_id">>, <<"AccountUUID">>, <<"id">>, <<"identifiers">>,
            <<"Account">>, <<"email">>, <<"ids">>, <<"x.identifier">>],
    {ok, Pattern} = re:compile(
        <<"^(?i:id|ids|uuid|uuids|identifier|identifiers)$|[^\\p{L}\\p{N}](?i:id|ids|uuid|uuids|identifier|identifiers)$|[A-Z](?i:d|ds|uid|uids|dentifier|dentifiers)$">>,
        [unicode]),
    compare(2, "Classify 8 field names before anonymisation", "OTP re (compiled)",
        fun() -> [gleam_data@anonymize:identifier_name(K) || K <- Keys] end,
        fun() -> [re:run(K,Pattern,[{capture,none}]) =:= match || K <- Keys] end),

    Json = iolist_to_binary(["[\n",lists:join(",\n", [["  [ ",integer_to_binary(I),", \"a b\", false ]"] || I <- Nums]),"\n]"]),
    compare(3, "Compact JSON array of 64 records", "OTP json decode + encode",
        fun() -> {ok,Bytes} = gleam_data@json:compact(Json), Bytes end,
        fun() -> iolist_to_binary(json:encode(json:decode(Json))) end),

    Yaml = iolist_to_binary([["- item",integer_to_binary(I),"\n"] || I <- Nums]),
    compare(4, "Read YAML list of 64 strings", "yamerl",
        fun() -> {ok,{array,Items}} = gleam_data@yaml:decode(Yaml),
                 [V || {text,V} <:- Items] end,
        fun() -> [Items] = yamerl_constr:string(unicode:characters_to_list(Yaml),
                  [{str_node_as_binary,true},{schema,core}]), Items end),

    Toml = iolist_to_binary([["key",integer_to_binary(I)," = \"item\"\n"] || I <- Nums]),
    compare(5, "Read TOML table of 64 string fields", "tom",
        fun() -> {ok,{object,Obj}} = gleam_data@toml:decode(Toml),
                 maps:map(fun(_,{text,V}) -> V end, Obj) end,
        fun() -> {ok,Obj} = tom:parse(Toml),
                 maps:map(fun(_,{string,V}) -> V end, Obj) end),

    Xml = iolist_to_binary(["<root>", [["<name>item",integer_to_binary(I),"</name>"] || I <- Nums], "</root>"]),
    compare(6, "Read text of 64 XML sibling elements", "OTP xmerl SAX",
        fun() -> {ok,{document,[{element,<<"root">>,[],Children}]}} = gleam_data@xml:decode(Xml),
                 [Text || {element,<<"name">>,[],[{content,Text}]} <:- Children] end,
        fun() -> {ok,Rev,<<>>} = xmerl_sax_parser:stream(Xml, [disallow_entities,
                     {external_entities,none}, {event_fun,fun text_event/3},{event_state,[]}]),
                 lists:reverse(Rev) end),

    Rows = [{object, #{<<"name">> => {text, <<"item-", (integer_to_binary(I))/binary>>},
                       <<"value">> => {text, <<"line\nbreak">>}}} || I <- Nums],
    compare(7, "Format 64 two-column rows with escaped newlines", "OTP string + iolist",
        fun() -> {ok,Out} = gleam_data@pretty:table(Rows), Out end,
        fun() -> table(Rows) end),

    Digits = <<"5512345">>,
    compare(8, "EAN-8 check digit and 67 modules", "Erlang bit syntax",
        fun() -> {ok,Sym} = gleam_data@barcode:encode(Digits,ean8),
                 [Row] = gleam_data@barcode:modules(Sym), Row end,
        fun() -> ean8(Digits) end),

    Text = <<"https://example.test/items/12345">>,
    compare(9, "QR medium ECC to Boolean grid", "glqr",
        fun() -> {ok,Sym} = gleam_data@barcode:encode(Text,qr_code),
                 gleam_data@barcode:modules(Sym) end,
        fun() -> {ok,QR} = glqr:generate(glqr:new(Text)), {W,Bits} = glqr:to_bits(QR),
                 [[B =:= 1 || <<B:1>> <= Line] || <<Line:W/bits>> <= Bits] end).

text_event({characters,Text},_,Acc) -> [unicode:characters_to_binary(Text)|Acc];
text_event(_,_,Acc) -> Acc.

%% Specialised native recipe for the same two-column text table.
table(Rows) ->
    Lines = [{escape(K),escape(V)} || {object,#{<<"name">> := {text,K}, <<"value">> := {text,V}}} <:- Rows],
    Width = lists:max([4 | [string:length(K) || {K,_} <- Lines]]),
    Other = lists:max([5 | [string:length(V) || {_,V} <- Lines]]),
    iolist_to_binary([string:pad(<<"Name">>,Width)," | Value\n",
        binary:copy(<<"-">>,Width),"-+-",binary:copy(<<"-">>,Other),"\n",
        [[string:pad(K,Width)," | ",V,"\n"] || {K,V} <- Lines]]).

escape(Text) ->
    binary:replace(binary:replace(binary:replace(Text,<<"\n">>,<<"\\n">>,[global]),
        <<"\r">>,<<"\\r">>,[global]),<<"\t">>,<<"\\t">>,[global]).

%% Left-hand EAN digits as seven-bit patterns. Right-hand digits invert them.
ean8(<<A,B,C,D,E,F,G>>) ->
    Digits = [I-$0 || I <- [A,B,C,D,E,F,G]],
    true = lists:all(fun(I) -> I >= 0 andalso I < 10 end, Digits),
    Sum = lists:sum(lists:zipwith(fun erlang:'*'/2,Digits,[3,1,3,1,3,1,3])),
    Codes = {13,25,19,61,35,49,47,59,55,11},
    {Left,Right} = lists:split(4,Digits ++ [(10-Sum rem 10) rem 10]),
    L = << <<(element(I+1,Codes)):7>> || I <- Left >>,
    R = << <<(127 bxor element(I+1,Codes)):7>> || I <- Right >>,
    [N =:= 1 || <<N:1>> <= <<5:3,L/bits,10:5,R/bits,5:3>>].
