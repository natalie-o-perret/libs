-module(bench_sql).
-export([run/0]).
-import(bench_runner,[compare/5]).

run() ->
    Decoder = gleam_bench:row(),
    Input = #{<<"id">>=>17, <<"label">>=><<"pear">>, <<"stock">>=>50},
    compare(16, "Decode two named columns, ignore one", "Erlang map match + guards",
        fun() -> {ok,Pair} = gleam@dynamic@decode:run(Input,Decoder), Pair end,
        fun() -> typed_row(Input) end),
    {ok,Db} = gleam_sql:open(<<":memory:">>),
    {ok,Raw} = esqlite3:open(":memory:"),
    try
        Init = [<<"CREATE TABLE stock (id INTEGER PRIMARY KEY, label TEXT)">>,
                <<"WITH RECURSIVE n(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM n WHERE i<64) "
                  "INSERT INTO stock SELECT i,'pear' FROM n">>],
        lists:foreach(fun(Sql) ->
            {ok,_} = gleam_sql:execute(Db,Sql,[]),
            ok = esqlite3:exec(Raw,Sql)
        end, Init),
        Query = <<"SELECT id,label FROM stock WHERE id > ? ORDER BY id">>,
        compare(17, "SQLite bound SELECT of 16 rows", "esqlite3:q",
            fun() -> {ok,Rows} = gleam_sql:query_all(Db,Query,[{integer,48}],Decoder), Rows end,
            fun() -> [{Id,Label} || [Id,Label] <:- esqlite3:q(Raw,Query,[48])] end),
        compare(18, "SQLite read first of 64 rows then finalise", "esqlite3:step",
            fun() ->
                {ok,{some,Pair}} = gleam_sql:with_cursor(Db,Query,[{integer,0}],
                    fun(C) -> gleam_sql:next(C,Decoder) end),
                Pair
            end,
            fun() -> first(Raw,Query) end),
        Insert = <<"INSERT INTO stock VALUES (65,'lime')">>,
        Delete = <<"DELETE FROM stock WHERE id=65">>,
        compare(19, "SQLite transaction insert then delete and commit", "esqlite3:exec",
            fun() ->
                {ok,N} = gleam_sql:with_transaction(Db,fun(Tx) ->
                    {ok,{execution,1,_}} = gleam_sql:execute(Tx,Insert,[]),
                    {ok,{execution,M,_}} = gleam_sql:execute(Tx,Delete,[]),
                    {ok,M}
                end), N
            end,
            fun() ->
                ok = esqlite3:exec(Raw,<<"BEGIN">>),
                try
                    ok = esqlite3:exec(Raw,Insert),
                    1 = esqlite3:changes(Raw),
                    ok = esqlite3:exec(Raw,Delete),
                    N = esqlite3:changes(Raw),
                    ok = esqlite3:exec(Raw,<<"COMMIT">>), N
                catch Class:Reason:Stack ->
                    esqlite3:exec(Raw,<<"ROLLBACK">>),
                    erlang:raise(Class,Reason,Stack)
                end
            end)
    after
        ok = esqlite3:close(Raw),
        {ok,nil} = gleam_sql:close(Db)
    end.

typed_row(#{<<"id">> := Id, <<"label">> := Label}) when is_integer(Id), is_binary(Label) ->
    {Id,Label}.

first(Raw,Sql) ->
    {ok,{esqlite3_stmt,Ref}=Stmt} = esqlite3:prepare(Raw,Sql),
    try
        ok = esqlite3:bind(Stmt,[0]),
        [Id,Label] = esqlite3:step(Stmt),
        {Id,Label}
    after
        ok = esqlite3_nif:finalize_query_statement(Ref)
    end.
