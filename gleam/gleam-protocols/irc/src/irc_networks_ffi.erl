%% One BEAM VM. Each worker receives just its own runtime. Never print exception
%% arguments, which could contain credentials or decrypted history.
-module(irc_networks_ffi).
-export([supervise/3]).

supervise(Runtimes, Launch, Cleanup) ->
    Workers = [spawn_monitor(fun() ->
        try Launch(Runtime) of
            {error, Reason} -> exit({stopped, Reason});
            _ -> ok
        catch _:_ -> exit(network_failed)
        after Cleanup(Runtime) end
    end) || Runtime <- Runtimes],
    wait(Workers).

wait(Workers) ->
    receive
        {'DOWN', Ref, process, Pid, Why} ->
            case lists:member({Pid, Ref}, Workers) of
                true ->
                    Reason = case Why of
                        {stopped, Text} -> Text;
                        _ -> <<"IRC network stopped">>
                    end,
                    case lists:delete({Pid, Ref}, Workers) of
                        [] -> {error, Reason};
                        Rest ->
                            io:format(standard_error, "~ts~n", [Reason]),
                            wait(Rest)
                    end;
                false -> wait(Workers)
            end
    end.
