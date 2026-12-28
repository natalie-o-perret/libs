%% A deterministic slow writer. Delivery tests never depend on OS socket buffers.
-module(irc_terminals_test_ffi).
-export([blocked/0, responsive/0, drained/1]).

blocked() -> spawn(fun() -> receive stop -> ok after 10000 -> ok end end).
responsive() -> spawn(fun() -> sink([]) end).

sink(Lines) ->
    receive
        ready -> sink(Lines);
        {write, Batch, _} -> sink([Batch | Lines]);
        {drain, Owner, Ref} ->
            Owner ! {Ref, lists:append(lists:reverse(Lines))},
            sink([]);
        stop -> ok
    after 10000 -> ok end.

drained(Pid) ->
    Ref = make_ref(),
    Pid ! {drain, self(), Ref},
    receive {Ref, Lines} -> Lines after 2000 -> error(terminal_timeout) end.
