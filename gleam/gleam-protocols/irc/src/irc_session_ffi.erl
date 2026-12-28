%% One process owns the upstream. Each terminal owns its socket, so neither
%% a stalled TLS write nor a slow local login can block the other terminals.
-module(irc_session_ffi).
-export([start/2, arm/1, event/2, now_seconds/0, output/3, ready/1, disconnect/1]).

start(Listener, Credential) ->
    Owner = self(),
    {Pid, _} = irc_transport_ffi:acceptors(Listener, fun(L) -> accept(Owner, L, Credential) end),
    erlang:send_after(1000, Owner, session_tick),
    Pid.

accept(Owner, Listener, Credential) ->
    case irc_transport_ffi:accept_client(Listener) of
        {ok, S} ->
            case authenticate(S, Credential) of
                {ok, {Echo, Label}} ->
                    Pid = spawn(fun() -> terminal(Owner, S) end),
                    case irc_transport_ffi:handoff(S, Pid) of
                        ok ->
                            Owner ! {attach, self(), Pid, Echo, Label},
                            receive accepted -> ok after 10000 -> disconnect(Pid) end;
                        _ -> disconnect(Pid), irc_transport_ffi:close(S)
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
            try gleam_irc@bouncer:authenticate_device(S, Credential)
            after timer:cancel(Timer) end;
        Error -> Error
    end.

now_seconds() -> erlang:monotonic_time(second).

arm(Socket) -> irc_transport_ffi:setopts(Socket, [{active, once}]) =:= ok.

%% The session is the sole producer. The welcome snapshot and one bounded
%% replay are each a single work item. All other items contain one IRC line.
output(Pid, Lines, Receipt) ->
    case process_info(Pid, message_queue_len) of
        {message_queue_len, N} when N < 64 -> Pid ! {write, Lines, Receipt}, true;
        %% The worker owns its socket. Do not drain a stalled backlog on eviction.
        {message_queue_len, _} -> exit(Pid, kill), false;
        undefined -> false
    end.

ready(Pid) -> Pid ! ready, nil.
disconnect(Pid) -> Pid ! stop, nil.

terminal(Owner, Socket) ->
    monitor(process, Owner),
    try terminal_loop(Owner, Socket)
    after irc_transport_ffi:close(Socket) end.

terminal_loop(Owner, Socket = {_, S}) ->
    receive
        ready ->
            case arm(Socket) of
                true -> terminal_loop(Owner, Socket);
                false -> ok
            end;
        {write, Lines, Receipt} ->
            case lists:all(fun(Line) -> irc_transport_ffi:send(Socket, Line) =:= {ok, nil} end, Lines) of
                true ->
                    case Receipt of
                        shared -> Owner ! {replayed, self()};
                        {cursor, Seq} -> Owner ! {confirmed, self(), Seq};
                        no_receipt -> ok
                    end,
                    terminal_loop(Owner, Socket);
                false -> ok
            end;
        {Kind, S, Line} when Kind =:= tcp; Kind =:= ssl ->
            case parse(Line) of
                {ok, Message} ->
                    Owner ! {local, self(), Message},
                    %% The owner rearms this socket after processing the command.
                    terminal_loop(Owner, Socket);
                _ -> ok
            end;
        {Kind, S} when Kind =:= tcp_closed; Kind =:= ssl_closed -> ok;
        {Kind, S, _} when Kind =:= tcp_error; Kind =:= ssl_error -> ok;
        {'DOWN', _, process, Owner, _} -> ok;
        stop -> ok
    end.

event(Acceptor, Up) ->
    receive
        {attach, Worker, Pid, Echo, Label} ->
            monitor(process, Pid),
            Worker ! accepted,
            {attached, Pid, Echo, Label};
        {'DOWN', _, process, Acceptor, _} -> stopped;
        {'DOWN', _, process, Pid, _} -> {detached, Pid};
        {local, _, _} = Event -> Event;
        {replayed, _} = Event -> Event;
        {confirmed, _, _} = Event -> Event;
        session_tick ->
            erlang:send_after(1000, self(), session_tick),
            tick;
        {Kind, S, Line} when Kind =:= tcp; Kind =:= ssl ->
            case Up of
                {some, {_, S}} ->
                    case parse(Line) of
                        {ok, Message} -> {incoming, Message};
                        _ -> closed
                    end;
                _ -> event(Acceptor, Up)
            end;
        {Kind, S} when Kind =:= tcp_closed; Kind =:= ssl_closed ->
            closed(S, Acceptor, Up);
        {Kind, S, _} when Kind =:= tcp_error; Kind =:= ssl_error ->
            closed(S, Acceptor, Up)
    end.

closed(S, _, {some, {_, S}}) -> closed;
closed(_, A, U) -> event(A, U).

parse(Line) ->
    case unicode:characters_to_binary(Line) of
        Line -> gleam_irc:parse(Line);
        _ -> {error, invalid_utf8}
    end.
