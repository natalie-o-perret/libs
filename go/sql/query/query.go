// Package query provides zero-reflection, generics-native SQL query execution
// over database/sql. It pairs naturally with the scan package for column
// mapping and with go-functionalish for railway-oriented result handling.
//
// Both *sql.DB and the [Tx] type returned by [WithTx] satisfy [Querier].
// The same queries can run inside or outside a transaction.
//
// # Return types
//
//   - [Query] returns result.Result[seq.Seq[T], error]: a lazy cursor-backed Seq.
//   - [QueryEach] visits one row at a time and returns the count or an error.
//   - [QueryAll] returns result.Result[[]T, error]: fully-materialised with full error propagation.
//   - [QueryOne] returns result.Result[option.Option[T], error]: first row or None.
//   - [Exec] returns result.Result[sql.Result, error]: for INSERT / UPDATE / DELETE / DDL.
//
// # Example
//
// db := query.New(sqlDB)
// res := query.QueryAll(ctx, db, UserMapper, "SELECT id, name, age FROM users WHERE age > $1", 18)
// users := res.UnwrapOr(nil)
package query

import (
	"context"
	"database/sql"
	"errors"
	"fmt"

	"github.com/natalie-o-perret/libs/go/functionalish/option"
	"github.com/natalie-o-perret/libs/go/functionalish/result"
	"github.com/natalie-o-perret/libs/go/functionalish/seq"
	"github.com/natalie-o-perret/libs/go/sql/scan"
)

// Querier is the minimal interface satisfied by both *sql.DB and [Tx].
// It enables query functions to be called inside or outside a transaction
// without any API change.
type Querier interface {
	QueryContext(ctx context.Context, query string, args ...any) (*sql.Rows, error)
	QueryRowContext(ctx context.Context, query string, args ...any) *sql.Row
	ExecContext(ctx context.Context, query string, args ...any) (sql.Result, error)
}

// DB wraps *sql.DB and implements [Querier].
// Obtain one via [New].
type DB struct {
	db *sql.DB
}

// New wraps a *sql.DB.
func New(db *sql.DB) *DB { return &DB{db: db} }

// Raw returns the underlying *sql.DB for escape-hatch access (e.g. BeginTx options).
func (d *DB) Raw() *sql.DB { return d.db }

// QueryContext implements [Querier].
func (d *DB) QueryContext(ctx context.Context, query string, args ...any) (*sql.Rows, error) {
	return d.db.QueryContext(ctx, query, args...)
}

// QueryRowContext implements [Querier].
func (d *DB) QueryRowContext(ctx context.Context, query string, args ...any) *sql.Row {
	return d.db.QueryRowContext(ctx, query, args...)
}

// ExecContext implements [Querier].
func (d *DB) ExecContext(ctx context.Context, query string, args ...any) (sql.Result, error) {
	return d.db.ExecContext(ctx, query, args...)
}

// ---------------------------------------------------------------------------
// Query — lazy cursor
// ---------------------------------------------------------------------------
// Query executes a SELECT and returns a lazy [seq.Seq[T]] backed by the live
// *sql.Rows cursor. Rows are closed when the Seq is fully iterated or when the
// consumer breaks early. A Seq that is never started leaves the cursor open.
// Scan and iteration errors silently end the Seq. Use [QueryEach] for scoped
// streaming with error reporting or [QueryAll] to collect the entire result.
func Query[T any](
	ctx context.Context,
	q Querier,
	m scan.Mapper[T],
	query string,
	args ...any,
) result.Result[seq.Seq[T], error] {
	rows, err := q.QueryContext(ctx, query, args...)
	if err != nil {
		return result.Err[seq.Seq[T], error](fmt.Errorf("query: %w", err))
	}
	cols, err := rows.Columns()
	if err != nil {
		_ = rows.Close()
		return result.Err[seq.Seq[T], error](fmt.Errorf("query: columns: %w", err))
	}
	s := seq.Seq[T](func(yield func(T) bool) {
		defer rows.Close() //nolint:errcheck // deferred Close returns an error we cannot act on after the query has completed
		for rows.Next() {
			var t T
			if err := m.Scan(cols, rows.Scan, &t); err != nil {
				return
			}
			if !yield(t) {
				return
			}
		}
	})
	return result.Ok[seq.Seq[T], error](s)
}

// QueryEach runs a SELECT and calls visit synchronously for each mapped row.
// It closes the cursor before returning, even if visit stops early or panics.
// A non-nil visitor error stops iteration. Query, scan, iteration, visitor
// and close errors are returned as Err and can be inspected with errors.Is.
// Success returns the number of rows visited, including zero for an empty set.
// Earlier callback side effects are not undone if a later row fails.
func QueryEach[T any](
	ctx context.Context,
	q Querier,
	m scan.Mapper[T],
	visit func(T) error,
	query string,
	args ...any,
) (res result.Result[int, error]) {
	if visit == nil {
		return result.Err[int, error](errors.New("query: nil visitor"))
	}
	rows, err := q.QueryContext(ctx, query, args...)
	if err != nil {
		return result.Err[int, error](fmt.Errorf("query: %w", err))
	}
	defer func() {
		if closeErr := rows.Close(); closeErr != nil {
			err := fmt.Errorf("query: close: %w", closeErr)
			if res.IsErr() {
				err = errors.Join(res.UnwrapErr(), err)
			}
			res = result.Err[int, error](err)
		}
	}()

	cols, err := rows.Columns()
	if err != nil {
		return result.Err[int, error](fmt.Errorf("query: columns: %w", err))
	}
	count := 0
	for rows.Next() {
		var row T
		if err := m.Scan(cols, rows.Scan, &row); err != nil {
			return result.Err[int, error](err)
		}
		if err := visit(row); err != nil {
			return result.Err[int, error](err)
		}
		// database/sql closes cancelled rows asynchronously. A buffered
		// driver could otherwise return another row before that happens.
		if err := ctx.Err(); err != nil {
			return result.Err[int, error](fmt.Errorf("query: rows: %w", err))
		}
		count++
	}
	if err := rows.Err(); err != nil {
		return result.Err[int, error](fmt.Errorf("query: rows: %w", err))
	}
	return result.Ok[int, error](count)
}

// QueryAll executes a SELECT and materialises all rows into a []T.
// It reports the same database and mapping errors as [QueryEach].
func QueryAll[T any](
	ctx context.Context,
	q Querier,
	m scan.Mapper[T],
	query string,
	args ...any,
) result.Result[[]T, error] {
	var out []T
	res := QueryEach(ctx, q, m, func(row T) error {
		out = append(out, row)
		return nil
	}, query, args...)
	return res.Map(func(_ int) []T { return out })
}

// ---------------------------------------------------------------------------
// QueryOne — single row as Option
// ---------------------------------------------------------------------------
// QueryOne executes a SELECT and returns the first row wrapped in
// [option.Option[T]]. If no row is returned the result is Ok(None).
// If more than one row is present only the first is consumed.
func QueryOne[T any](
	ctx context.Context,
	q Querier,
	m scan.Mapper[T],
	query string,
	args ...any,
) result.Result[option.Option[T], error] {
	rows, err := q.QueryContext(ctx, query, args...)
	if err != nil {
		return result.Err[option.Option[T], error](fmt.Errorf("query one: %w", err))
	}
	defer rows.Close() //nolint:errcheck // deferred Close returns an error we cannot act on after the query has completed
	cols, err := rows.Columns()
	if err != nil {
		return result.Err[option.Option[T], error](fmt.Errorf("query one: columns: %w", err))
	}
	if !rows.Next() {
		if err := rows.Err(); err != nil {
			return result.Err[option.Option[T], error](fmt.Errorf("query one: rows: %w", err))
		}
		return result.Ok[option.Option[T], error](option.None[T]())
	}
	var t T
	if err := m.Scan(cols, rows.Scan, &t); err != nil {
		return result.Err[option.Option[T], error](err)
	}
	return result.Ok[option.Option[T], error](option.Some(t))
}

// ---------------------------------------------------------------------------
// Exec — no result rows
// ---------------------------------------------------------------------------
// Exec executes a statement that returns no rows (INSERT, UPDATE, DELETE, DDL)
// and returns the [sql.Result] wrapped in a [result.Result].
func Exec(
	ctx context.Context,
	q Querier,
	query string,
	args ...any,
) result.Result[sql.Result, error] {
	r, err := q.ExecContext(ctx, query, args...)
	if err != nil {
		return result.Err[sql.Result, error](fmt.Errorf("exec: %w", err))
	}
	return result.Ok[sql.Result, error](r)
}
