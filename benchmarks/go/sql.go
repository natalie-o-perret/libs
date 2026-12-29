package main

import (
	"context"
	"database/sql"

	"github.com/jmoiron/sqlx"
	"github.com/natalie-o-perret/libs/go/functionalish/result"
	"github.com/natalie-o-perret/libs/go/sql/query"
	"github.com/natalie-o-perret/libs/go/sql/scan"
	_ "modernc.org/sqlite"
)

type task struct {
	ID   int
	Name string
}

func sqlCases() {
	ctx := context.Background()
	db := must(sql.Open("sqlite", ":memory:"))
	defer db.Close()
	db.SetMaxOpenConns(1)
	must(db.Exec("CREATE TABLE task (id INTEGER PRIMARY KEY, name TEXT)"))
	for i := range 32 {
		must(db.Exec("INSERT INTO task VALUES (?, ?)", i, "item"))
	}
	dbx := sqlx.NewDb(db, "sqlite")
	q := query.New(db)
	mapper := scan.NewMapper(
		scan.Column("id", func(x *task) *int { return &x.ID }),
		scan.Column("name", func(x *task) *string { return &x.Name }),
	)
	const first = "SELECT name,id FROM task WHERE id=7"
	const all = "SELECT name,id FROM task ORDER BY id"
	compare("31", "Map reordered columns of one SQLite row", "sqlx.StructScan", func() task {
		rows := must(db.QueryContext(ctx, first))
		defer rows.Close()
		cols := must(rows.Columns())
		if !rows.Next() {
			panic("no row")
		}
		var x task
		check(mapper.Scan(cols, rows.Scan, &x))
		check(rows.Err())
		return x
	}, func() task {
		rows := must(dbx.QueryxContext(ctx, first))
		defer rows.Close()
		if !rows.Next() {
			panic("no row")
		}
		var x task
		check(rows.StructScan(&x))
		check(rows.Err())
		return x
	})
	compare("32", "Select 32 SQLite rows to typed slice", "sqlx.SelectContext", func() []task {
		return query.QueryAll(ctx, q, mapper, all).Unwrap()
	}, func() []task {
		var rows []task
		check(dbx.SelectContext(ctx, &rows, all))
		return rows
	})
	compare("33", "Stream 32 SQLite rows and sum IDs", "database/sql", func() int {
		sum := 0
		query.QueryEach(ctx, q, mapper, func(x task) error { sum += x.ID; return nil }, all).Unwrap()
		return sum
	}, func() int {
		rows := must(db.QueryContext(ctx, all))
		defer rows.Close()
		sum := 0
		for rows.Next() {
			var x task
			check(rows.Scan(&x.Name, &x.ID))
			sum += x.ID
		}
		check(rows.Err())
		return sum
	})
	const update = "UPDATE task SET name=? WHERE id=?"
	compare("34", "Commit one SQLite update and count affected rows", "database/sql", func() int64 {
		affected := query.WithTx(ctx, q, func(tx *query.Tx) result.Result[sql.Result, error] {
			return query.Exec(ctx, tx, update, "item", 5)
		}).Unwrap()
		return must(affected.RowsAffected())
	}, func() int64 {
		tx := must(db.BeginTx(ctx, nil))
		defer tx.Rollback()
		affected := must(tx.ExecContext(ctx, update, "item", 5))
		check(tx.Commit())
		return must(affected.RowsAffected())
	})
}
