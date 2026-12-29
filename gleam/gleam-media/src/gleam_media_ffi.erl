-module(gleam_media_ffi).
-include_lib("kernel/include/file.hrl").
-export([local_file/1, run/3, args/0, write/1, fail/1, preview_enabled/0]).

preview_enabled() -> os:getenv("LIBS_PREVIEW") =:= "1".

local_file(Path) ->
    try
        nomatch = binary:match(Path, <<0>>),
        Abs = filename:absname(Path),
        {ok, #file_info{type = regular}} = file:read_file_info(Abs, [raw]),
        {ok, Abs}
    catch _:_ -> {error, not_file}
    end.

%% Keep exit signals and late port messages out of the caller's mailbox.
%% The only captured stream is stdout. stderr must never enter decoded bytes.
run(Program, Args, Limit) ->
    case os:find_executable(binary_to_list(Program)) of
        false -> {error, {missing_tool, Program}};
        Exe ->
            {Pid, Ref} = spawn_monitor(fun() ->
                process_flag(trap_exit, true),
                Result = execute(Exe, Args, Limit, Program),
                exit({complete, Result})
            end),
            receive
                {'DOWN', Ref, process, Pid, {complete, Result}} -> Result;
                {'DOWN', Ref, process, Pid, _} -> {error, {tool_failed, Program}}
            end
    end.

execute(Exe, Args, Limit, Program) ->
    End = erlang:monotonic_time(millisecond) + 30000,
    Port = open_port({spawn_executable, Exe},
        [binary, exit_status, hide, use_stdio, {args, Args}]),
    try collect(Port, End, Limit, [], Program)
    after try port_close(Port) catch error:badarg -> ok end
    end.

collect(Port, End, Left, Acc, Program) ->
    case End - erlang:monotonic_time(millisecond) of
        Time when Time =< 0 -> {error, timed_out};
        Time ->
            receive
                {Port, {data, Chunk}} when byte_size(Chunk) =< Left ->
                    collect(Port, End, Left - byte_size(Chunk), [Chunk | Acc], Program);
                {Port, {data, _}} -> {error, too_large};
                {Port, {exit_status, 0}} -> {ok, iolist_to_binary(lists:reverse(Acc))};
                {Port, {exit_status, _}} -> {error, {tool_failed, Program}};
                {'EXIT', Port, _} -> {error, {tool_failed, Program}}
            after Time -> {error, timed_out}
            end
    end.

args() -> [unicode:characters_to_binary(Arg) || Arg <- init:get_plain_arguments()].

%% Only the CLI changes its own IO mode. Write arbitrary bytes without UTF-8 conversion.
write(Bytes) ->
    ok = io:setopts(standard_io, [binary, {encoding, latin1}]),
    ok = file:write(standard_io, Bytes),
    nil.

fail(Reason) ->
    io:format(standard_error, "gleam-media: ~tp~n", [Reason]),
    halt(1).
