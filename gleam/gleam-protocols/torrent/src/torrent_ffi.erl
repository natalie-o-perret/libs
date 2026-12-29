-module(torrent_ffi).
-export([lookup/2, ipv4/4, sha1/1, args/0, read/1, hex/1, fail/1]).
sha1(Data) -> crypto:hash(sha, Data).
args() -> [unicode:characters_to_binary(A) || A <- init:get_plain_arguments()].
read(Path) ->
    case file:open(Path, [read, binary, raw]) of
        {ok, File} ->
            Result = case file:read(File, 16777217) of
                {ok, Data} when byte_size(Data) =< 16777216 -> {ok, Data};
                {ok, _} -> {error, <<"file exceeds 16 MiB">>};
                eof -> {ok, <<>>};
                {error, Why} -> {error, atom_to_binary(Why)}
            end,
            file:close(File),
            Result;
        {error, Why} -> {error, atom_to_binary(Why)}
    end.
hex(Data) -> binary:encode_hex(Data, lowercase).
fail(Message) -> io:format(standard_error, "~ts~n", [Message]), halt(1).

lookup(Fields, Key) ->
    case lists:keyfind(Key, 1, Fields) of
        {_, Value} -> {ok, Value};
        false -> {error, nil}
    end.

%% Format a decoded IPv4 tuple with OTP's network address formatter.
ipv4(A, B, C, D) -> list_to_binary(inet:ntoa({A, B, C, D})).
