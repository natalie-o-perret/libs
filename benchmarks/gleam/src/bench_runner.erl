%% Both implementations run on the BEAM. Keep setup and result comparison
%% outside the measured interval, and alternate the first runner each time.
-module(bench_runner).
-export([run/0, compare/5, selected/1, scratch/1, root_file/3]).
-include_lib("kernel/include/file.hrl").

run() ->
    logger:set_primary_config(level, error),
    try
        lists:foreach(fun({Mod, Cases}) ->
            case lists:any(fun selected/1, Cases) of
                true -> Mod:run();
                false -> ok
            end
        end, [{bench_data, lists:seq(1,9)}, {bench_sql, lists:seq(16,19)},
              {bench_ftp, lists:seq(20,25)}, {bench_irc, lists:seq(26,33)},
              {bench_sftp, lists:seq(34,38)}, {bench_torrent, lists:seq(39,44)}])
    catch Class:Reason:Stack ->
        io:format(standard_error, "~p: ~P~n~P~n", [Class,Reason,15,Stack,20]),
        halt(1)
    end.

selected(Id) ->
    case os:getenv("GLEAM_CASES") of
        false -> true;
        Names -> lists:member(Id, [list_to_integer(S) || S <- string:tokens(Names, ",")])
    end.

scratch(Name) -> filename:join(os:getenv("BENCH_SCRATCH"), Name).

%% The native FTP/SFTP baselines only need a single child under the root,
%% but they also lock the root and reject links along the complete path.
root_file(Root, <<"/",Name/binary>>, Use) ->
    global:trans({{?MODULE,Root}, self()}, fun() ->
        [Name] = filename:split(Name),
        false = lists:member(Name,[<<>>,<<".">>,<<"..">>]),
        lists:foldl(fun(Part,Base) ->
            Prefix = filename:join(Base,Part),
            {ok,#file_info{type=directory}} = file:read_link_info(Prefix,[{time,posix}]),
            Prefix
        end, <<>>, filename:split(Root)),
        File = filename:join(Root,Name),
        {ok,#file_info{type=regular, links=1}=Info} = file:read_link_info(File,[{time,posix}]),
        Use(File,Info)
    end, [node()], 3).

compare(Id, Workload, Name, Local, Alternative) ->
    case selected(Id) of
        false -> ok;
        true ->
            io:format(standard_error, "Gleam ~2..0B ~s~n", [Id, Workload]),
            Expected = Local(),
            case Alternative() of
                Expected -> ok;
                Actual -> error({mismatch, Id, Expected, Actual})
            end,
            A = calibrate(Local, Expected, 1),
            B = calibrate(Alternative, Expected, 1),
            Samples = [sample(I, A, B) || I <- lists:seq(1,8)],
            {L,R} = lists:unzip(Samples),
            io:format("~2..0B\t~s\t~s\t~s\t~s~n", [Id, Workload, Name, csv(L), csv(R)])
    end.

csv(Vs) -> lists:join($,, [integer_to_list(V) || V <- Vs]).

calibrate(F, Expected, N) ->
    Trial = {F, Expected, N},
    case time(Trial) of
        Ns when Ns*N < 5000000, N < 131072 -> calibrate(F, Expected, 2*N);
        _ -> Trial
    end.

sample(I, A, B) when I rem 2 =:= 0 -> {time(A), time(B)};
sample(_, A, B) -> Y = time(B), {time(A), Y}.

time({F, Expected, N}) ->
    erlang:garbage_collect(),
    Start = erlang:monotonic_time(),
    Value = repeat(F,N),
    Stop = erlang:monotonic_time(),
    Expected = Value,
    max(1, round(erlang:convert_time_unit(Stop-Start,native,nanosecond) / N)).

repeat(F, 1) -> F();
repeat(F, N) -> F(), repeat(F, N-1).
