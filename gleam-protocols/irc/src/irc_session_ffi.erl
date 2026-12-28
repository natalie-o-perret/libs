%% Only the owner touches the upstream. Stalled local logins cannot block
%% upstream PING handling. A bounded pool handles local registrations.
-module(irc_session_ffi).
-export([start/2, arm/1, event/3, now_seconds/0]).

start(Listener, Credential) ->
    Owner = self(),
    {Pid, _} = irc_transport_ffi:acceptors(Listener, fun(L) -> accept(Owner, L, Credential) end),
    erlang:send_after(1000, Owner, session_tick),
    Pid.

accept(Owner, Listener, Credential) ->
    case irc_transport_ffi:accept_client(Listener) of
        {ok, S} ->
            case authenticate(S, Credential) of
                {ok, _} ->
                    case irc_transport_ffi:handoff(S, Owner) of
                        ok ->
                            Owner ! {attach, self(), S},
                            receive accepted -> ok after 10000 -> irc_transport_ffi:close(S) end;
                        _ -> irc_transport_ffi:close(S)
                    end;
                _ ->
                    irc_transport_ffi:send(S, <<"ERROR :Registration failed\r\n">>),
                    irc_transport_ffi:close(S)
            end,
            accept(Owner, Listener, Credential);
        _ -> ok
    end.

authenticate(S, Credential) ->
    case irc_transport_ffi:setopts(S, [{send_timeout, 250}]) of
        ok ->
            {ok, Timer} = timer:apply_after(30000, irc_transport_ffi, close, [S]),
            try gleam_irc@bouncer:authenticate(S, Credential)
            after timer:cancel(Timer) end;
        Error -> Error
    end.

now_seconds() -> erlang:monotonic_time(second).

arm({tcp, S}) -> inet:setopts(S, [{active, once}]) =:= ok;
arm({tls, S}) -> ssl:setopts(S, [{active, once}]) =:= ok.

event(Acceptor, Up, Down) ->
    receive
        {attach, Worker, Socket} ->
            Worker ! accepted,
            {attached, Socket};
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
