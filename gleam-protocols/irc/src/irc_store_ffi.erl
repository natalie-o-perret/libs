%% A single SQLite row is the atomic unit of recovery. No Erlang terms are
%% deserialised. The authenticated envelope contains only UTF-8 JSON strings.
-module(irc_store_ffi).
-include_lib("kernel/include/file.hrl").
-export([open/7, write/3, close/1]).

-define(SCHEMA, "CREATE TABLE ircb(id INTEGER PRIMARY KEY CHECK(id=1), payload BLOB NOT NULL)").
-define(MAX, 32000000). % two bounded windows of base64-encoded wire lines

open(Path, Password, Host, Port, TLS, Nick, Network) ->
    try
        New = private_file(Path),
        {ok, DB} = esqlite3:open(unicode:characters_to_list(Path)),
        try
            ok = esqlite3:exec(DB, "PRAGMA trusted_schema=OFF; PRAGMA synchronous=FULL;"
                                  "PRAGMA locking_mode=EXCLUSIVE; BEGIN EXCLUSIVE"),
            %% The original single-network mode can read its existing snapshots.
            Identity = case Network of
                <<>> -> [<<"gleam-ircb-v1">>, Host, Port, TLS, Nick];
                _ -> [<<"gleam-ircb-v2">>, Network, Host, Port, TLS, Nick]
            end,
            AAD = iolist_to_binary(json:encode(Identity)),
            {Store, Saved, History} = load(DB, New, Password, AAD, Nick),
            ok = esqlite3:exec(DB, "COMMIT"),
            {ok, {Store, Saved, History}}
        catch _:_ ->
            esqlite3:close(DB),
            {error, <<"cannot lock or authenticate IRC state database">>}
        end
    catch _:_ -> {error, <<"IRC_STATE_FILE requires a private directory and regular file">>} end.

%% The parent must already be private before a database or journal is created.
%% Accept neither symlinks nor hard links to an existing file.
private_file(Path) ->
    absolute = filename:pathtype(Path),
    {ok, #file_info{type=directory, mode=Mode}} = file:read_link_info(filename:dirname(Path)),
    0 = Mode band 8#077,
    case file:open(Path, [write, raw, exclusive]) of
        {ok, File} ->
            ok = file:close(File),
            ok = file:change_mode(Path, 8#600),
            true;
        {error, eexist} ->
            {ok, #file_info{type=regular, links=1, mode=FileMode, size=Size}} = file:read_link_info(Path),
            0 = FileMode band 8#077,
            true = Size > 0 andalso Size =< 67108864,
            false
    end.

load(DB, true, Password, AAD, Nick) ->
    ok = esqlite3:exec(DB, ?SCHEMA),
    Store = store(DB, Password, crypto:strong_rand_bytes(16), AAD),
    Saved = {snapshot, Nick, [], []},
    History = {journal, 0, [], #{}},
    ok = replace(Store, Saved, History),
    {Store, Saved, History};
load(DB, false, Password, AAD, _) ->
    [[<<?SCHEMA>>]] = esqlite3:q(DB, "SELECT sql FROM sqlite_schema LIMIT 2"),
    [[1, <<"blob">>, Length]] = esqlite3:q(DB, "SELECT id, typeof(payload), length(payload) FROM ircb LIMIT 2"),
    true = Length =< ?MAX,
    [[<<"IRC1", Salt:16/binary, Nonce:12/binary, Tag:16/binary, Data/binary>>]] =
        esqlite3:q(DB, "SELECT payload FROM ircb WHERE id=1"),
    Store = {_, Key, _, _} = store(DB, Password, Salt, AAD),
    Plain = crypto:crypto_one_time_aead(aes_256_gcm, Key, Nonce, Data, AAD, Tag, false),
    {Nick, Channels, Lines, History} = unpack(json:decode(Plain)),
    true = is_binary(Nick) andalso byte_size(Nick) =< 30,
    true = strings(Channels, 100, 50) andalso strings(Lines, 1000, 4608),
    {Store, {snapshot, Nick, Channels, Lines}, History}.

unpack([Nick, Channels, Lines]) ->
    {Nick, Channels, Lines, {journal, 0, [], #{}}};
unpack([Nick, Channels, Lines, Last, Messages, Positions])
  when is_integer(Last), Last >= 0, map_size(Positions) =< 64 ->
    true = lists:all(fun({Label, N}) ->
        is_binary(Label) andalso byte_size(Label) =< 32 andalso is_integer(N)
    end, maps:to_list(Positions)),
    {Nick, Channels, decode_lines(Lines), {journal, Last, decode_lines(Messages), Positions}}.

decode_lines(Lines) ->
    true = strings(Lines, 1000, 6144),
    lists:map(fun(Bin) ->
        Line = base64:decode(Bin),
        Line = unicode:characters_to_binary(Line)
    end, Lines).

strings(Items, Count, Max) ->
    is_list(Items) andalso length(Items) =< Count andalso
        lists:all(fun(B) -> is_binary(B) andalso byte_size(B) =< Max end, Items).

store(DB, Password, Salt, AAD) ->
    {DB, crypto:pbkdf2_hmac(sha256, Password, Salt, 600000, 32), Salt, AAD}.

%% SQLite's single-statement transaction commits and syncs before success.
replace({DB, Key, Salt, AAD}, {snapshot, Nick, Channels, Lines}, {journal, Last, Messages, Positions}) ->
    Nonce = crypto:strong_rand_bytes(12),
    Plain = iolist_to_binary(json:encode([Nick, Channels, lists:map(fun base64:encode/1, Lines),
                                          Last, lists:map(fun base64:encode/1, Messages), Positions])),
    {Data, Tag} = crypto:crypto_one_time_aead(aes_256_gcm, Key, Nonce, Plain, AAD, 16, true),
    Payload = <<"IRC1", Salt/binary, Nonce/binary, Tag/binary, Data/binary>>,
    true = byte_size(Payload) =< ?MAX,
    [] = esqlite3:q(DB, "INSERT OR REPLACE INTO ircb VALUES (1, ?)", [{blob, Payload}]),
    ok.

write(Store, Snapshot, History) ->
    try ok = replace(Store, Snapshot, History), {ok, nil}
    catch _:_ -> {error, <<"cannot commit IRC state, stopping bouncer">>} end.

close({DB, _, _, _}) -> esqlite3:close(DB), nil.
