-module(irc_transport_ffi).
-export([words/1, trim/1, strip_line_end/1, connect/3, connect_tls/3, send/2, receive_line/1, close/1, listen/1,
         listen_on/2, accept/1, accept_client/1, acceptors/2, setopts/2,
         handoff/2, close_listener/1, connect_data/2, listen_data/0, read_data/2]).

normal(ok) -> {ok, nil};
normal({error, Why}) -> {error, unicode:characters_to_binary(io_lib:format("~p", [Why]))};
normal(Other) -> Other.

options() -> [binary, {active, false}, {packet, line}, {packet_size, 4608},
              {send_timeout, 5000}, {send_timeout_close, true}].
family(IP) when is_tuple(IP), tuple_size(IP) =:= 8 -> [inet6];
family(_) -> [].

versions() -> {versions, ['tlsv1.3', 'tlsv1.2']}.

connect(Host, Port, false) when Port > 0, Port =< 65535 ->
    case gen_tcp:connect(binary_to_list(Host), Port, options(), 5000) of
        {ok, S} -> {ok, {tcp, S}};
        Error -> normal(Error)
    end;
connect(Host, Port, true) -> connect_tls(Host, Port, none);
connect(_, _, _) -> {error, <<"invalid port">>}.

connect_tls(Host, Port, CA) when Port > 0, Port =< 65535 ->
    try
        {ok, _} = application:ensure_all_started(ssl),
        Trust = case CA of
            none -> {cacerts, public_key:cacerts_get()};
            {some, Path} -> {cacertfile, binary_to_list(Path)}
        end,
        % For IP literals OTP verifies the iPAddress SAN without sending SNI.
        Name = binary_to_list(Host),
        Target = case inet:parse_strict_address(Name) of {ok, IP} -> IP; _ -> Name end,
        TLS = [versions(), {verify, verify_peer}, Trust, {log_level, error},
               {customize_hostname_check, [{match_fun, public_key:pkix_verify_hostname_match_fun(https)}]}],
        case ssl:connect(Target, Port, family(Target) ++ options() ++ TLS, 5000) of
            {ok, S} -> {ok, {tls, S}};
            _ -> {error, <<"TLS connection or certificate verification failed">>}
        end
    catch _:_ -> {error, <<"invalid TLS configuration">>} end;
connect_tls(_, _, _) -> {error, <<"invalid port">>}.

send({tcp, S}, Data) when is_binary(Data) -> normal(gen_tcp:send(S, Data));
send({tls, S}, Data) when is_binary(Data) -> normal(ssl:send(S, Data));
send(_, _) -> {error, <<"socket writes require whole bytes">>}.
receive_line({tcp, S}) -> valid(normal(gen_tcp:recv(S, 0, 5000)));
receive_line({tls, S}) -> valid(normal(ssl:recv(S, 0, 5000))).
valid({ok, Data}) -> case unicode:characters_to_binary(Data) of Data -> {ok, Data}; _ -> {error, <<"invalid UTF-8">>} end;
valid(Error) -> Error.
close({tcp, S}) -> gen_tcp:close(S), nil;
close({tls, S}) -> ssl:close(S, 1000), nil.

setopts({tcp, S}, Options) -> inet:setopts(S, Options);
setopts({tls, S}, Options) -> ssl:setopts(S, Options).

handoff({tcp, S}, Owner) -> gen_tcp:controlling_process(S, Owner);
handoff({tls, S}, Owner) -> ssl:controlling_process(S, Owner).

listen(Port) -> listen_on(Port, loopback).

listen_on(Port, loopback) when Port >= 0, Port =< 65535 ->
    case gen_tcp:listen(Port, [{ip, {127,0,0,1}}, {reuseaddr, true}, {backlog, 64} | options()]) of
        {ok, L} -> {ok, {_, P}} = inet:sockname(L), {ok, {{tcp, L}, P}};
        Error -> normal(Error)
    end;
listen_on(Port, {encrypted, Address, Cert, Key}) when Port >= 0, Port =< 65535 ->
    try
        {ok, IP} = inet:parse_strict_address(binary_to_list(Address)),
        {ok, _} = application:ensure_all_started(ssl),
        {ok, CertPEM} = file:read_file(Cert),
        {ok, KeyPEM} = file:read_file(Key),
        [_ | _] = Chain = [DER || {'Certificate', DER, _} <- public_key:pem_decode(CertPEM)],
        [{Type, DER, not_encrypted}] = public_key:pem_decode(KeyPEM),
        TLS = [versions(), {ip, IP}, {reuseaddr, true}, {backlog, 64}, {log_level, error},
               {cert, Chain}, {key, {Type, DER}}],
        {ok, L} = ssl:listen(Port, family(IP) ++ TLS ++ options()),
        {ok, {_, Bound}} = ssl:sockname(L),
        {ok, {{tls, L}, Bound}}
    catch _:_ -> {error, <<"cannot bind TLS listener or load certificate and key">>} end;
listen_on(_, _) -> {error, <<"invalid port">>}.

accept(L) ->
    case accept(L, 5000) of
        {error, handshake} -> {error, <<"TLS handshake failed">>};
        Result -> Result
    end.
accept({tcp, L}, Timeout) ->
    case gen_tcp:accept(L, Timeout) of
        {ok, S} -> {ok, {tcp, S}};
        Error -> normal(Error)
    end;
accept({tls, L}, Timeout) ->
    case ssl:transport_accept(L, Timeout) of
        {ok, S} ->
            case ssl:handshake(S, 5000) of
                {ok, Ready} -> {ok, {tls, Ready}};
                _ -> ssl:close(S), {error, handshake}
            end;
        Error -> normal(Error)
    end.

%% Limit concurrent handshakes. A stalled login does not block the dispatcher
%% or take the entire listener out of service.
acceptors(Listener, Serve) ->
    spawn_monitor(fun() ->
        Start = fun() -> Serve(Listener), exit(listener_stopped) end,
        [spawn_link(Start) || _ <- lists:seq(1, 3)],
        Start()
    end).

accept_client(Listener) ->
    case accept(Listener, infinity) of
        {error, handshake} -> accept_client(Listener);
        Result -> Result
    end.

close_listener(L) -> close(L).

connect_data(Address, Port) when Address >= 0, Address =< 4294967295, Port > 0, Port =< 65535 ->
    <<A,B,C,D>> = <<Address:32>>,
    case gen_tcp:connect({A,B,C,D}, Port, [binary,{active,false},{packet,raw},{send_timeout,5000},{send_timeout_close,true}],5000) of
        {ok,S} -> {ok,{tcp,S}};
        Error -> normal(Error)
    end;
connect_data(_, _) -> {error, <<"invalid DCC address or port">>}.
listen_data() ->
    case gen_tcp:listen(0,[binary,{active,false},{packet,raw},{ip,{127,0,0,1}},{send_timeout,5000},{send_timeout_close,true}]) of
        {ok,L} -> {ok,{_,P}} = inet:sockname(L), {ok,{{tcp,L},P}};
        Error -> normal(Error)
    end.
read_data({tcp,S}, Length) when Length > 0, Length =< 16384 -> normal(gen_tcp:recv(S,Length,5000));
read_data(_, _) -> {error, <<"invalid DCC read length">>}.

strip_line_end(<<>>) -> <<>>;
strip_line_end(Line) ->
    case binary:last(Line) of
        10 ->
            N = byte_size(Line) - 1,
            case N > 0 andalso binary:at(Line, N - 1) =:= 13 of
                true -> binary:part(Line, 0, N - 1);
                false -> binary:part(Line, 0, N)
            end;
        _ -> Line
    end.

%% Avoid a pair of full grapheme traversals for plain ASCII fields.
%% Delegate whitespace and grapheme handling for any other text to OTP.
trim(Input) ->
    case simple_ascii(Input) of
        true -> trim_plain(Input);
        false -> string:trim(Input)
    end.
simple_ascii(<<C, Tail/binary>>) when C >= 32, C < 127 -> simple_ascii(Tail);
simple_ascii(<<>>) -> true;
simple_ascii(_) -> false.

trim_plain(<<32, Rest/binary>>) -> trim_plain(Rest);
trim_plain(Other) -> trim_tail(Other, byte_size(Other)).
trim_tail(Text, 0) -> Text;
trim_tail(Text, N) ->
    case binary:at(Text, N - 1) of
        32 -> trim_tail(Text, N - 1);
        _ -> binary:part(Text, 0, N)
    end.

%% DCC separates arguments with one or more literal spaces.
words(Text) -> binary:split(Text, <<" ">>, [global, trim_all]).
