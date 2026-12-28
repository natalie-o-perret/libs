%% Only the owner touches the upstream. Stalled local logins cannot block
%% upstream PING handling. One bounded handshake may be in flight at a time.
-module(irc_session_ffi).
-export([start/2, arm/1, event/3, now_seconds/0]).

start(Listener, Credential) ->
    Owner = self(),
    {Pid, _} = spawn_monitor(fun() -> accept(Owner, Listener, Credential) end),
    erlang:send_after(1000, Owner, session_tick),
    Pid.

accept(Owner, Listener, Credential) ->
    case gen_tcp:accept(Listener) of
        {ok, S} ->
            case authenticate(S, Credential) of
                {ok, _} ->
                    case gen_tcp:controlling_process(S, Owner) of
                        ok ->
                            Owner ! {attach, self(), S},
                            receive accepted -> ok after 10000 -> gen_tcp:close(S) end;
                        _ -> gen_tcp:close(S)
                    end;
                _ ->
                    gen_tcp:send(S, <<"ERROR :Registration failed\r\n">>),
                    gen_tcp:close(S)
            end,
            accept(Owner, Listener, Credential);
        _ -> ok
    end.

authenticate(S, Credential) ->
    case inet:setopts(S, [{send_timeout, 250}]) of
        ok ->
            {ok, Timer} = timer:apply_after(30000, gen_tcp, close, [S]),
            try gleam_irc@bouncer:authenticate({tcp, S}, Credential)
            after timer:cancel(Timer) end;
        Error -> Error
    end.

now_seconds() -> erlang:monotonic_time(second).

arm({tcp, S}) -> inet:setopts(S, [{active, once}]) =:= ok;
arm({tls, S}) -> ssl:setopts(S, [{active, once}]) =:= ok.

event(Acceptor, Up, Down) ->
    receive
        {attach, Acceptor, S} ->
            Acceptor ! accepted,
            {attached, {tcp, S}};
        {'DOWN', _, process, Acceptor, _} -> stopped;
        session_tick ->
            erlang:send_after(1000, self(), session_tick),
            tick;
        {Kind, S, Line} when Kind =:= tcp; Kind =:= ssl ->
            Socket = case Kind of tcp -> {tcp, S}; ssl -> {tls, S} end,
            case {some, Socket} of
                Up -> parsed(true, Line);
                Down -> parsed(false, Line);
                _ -> event(Acceptor, Up, Down)
            end;
        {Kind, S} when Kind =:= tcp_closed; Kind =:= ssl_closed ->
            closed(S, Acceptor, Up, Down);
        {Kind, S, _} when Kind =:= tcp_error; Kind =:= ssl_error ->
            closed(S, Acceptor, Up, Down)
    end.

closed(S, _, {some, {_, S}}, _) -> {closed, true};
closed(S, _, _, {some, {_, S}}) -> {closed, false};
closed(_, A, U, D) -> event(A, U, D).

parsed(Upstream, Line) ->
    case unicode:characters_to_binary(Line) of
        Line ->
            case gleam_irc:parse(Line) of
                {ok, Message} -> {incoming, Upstream, Message};
                _ -> {closed, Upstream}
            end;
        _ -> {closed, Upstream}
    end.
