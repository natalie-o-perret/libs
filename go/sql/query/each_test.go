package query_test

import (
	"context"
	"errors"
	"slices"
	"strings"
	"testing"

	"github.com/natalie-o-perret/go-libs/functionalish/result"
	"github.com/natalie-o-perret/go-libs/sql/query"
)

func TestQueryEach(t *testing.T) {
	db := newDB(t)
	seed(t, db)
	var ids []int64
	collect := func(p product) error {
		ids = append(ids, p.ID)
		return nil
	}
	const statement = "SELECT id FROM products WHERE id > ? ORDER BY id"
	got := query.QueryEach(t.Context(), db, productMapper, collect, statement, 1)
	if got.UnwrapOr(-1) != 2 || !slices.Equal(ids, []int64{2, 3}) {
		t.Fatalf("got %v, visits %v", got, ids)
	}
	got = query.QueryEach(t.Context(), db, productMapper, collect, statement, 3)
	if got.UnwrapOr(-1) != 0 || len(ids) != 2 {
		t.Fatalf("empty query returned %v, visits %v", got, ids)
	}
	if got = query.QueryEach(t.Context(), db, productMapper, nil, statement, 0); got.IsOk() {
		t.Fatal("expected a nil visitor to fail")
	}
	assertCursorReleased(t, db)
}

func TestQueryEachLateErrors(t *testing.T) {
	for _, tc := range []struct {
		name      string
		statement string
		wantError string
	}{
		{"scan", "SELECT 1 AS id UNION ALL SELECT 'bad' UNION ALL SELECT 3", "scan:"},
		{"iteration", "SELECT 1 AS id UNION ALL SELECT abs(-9223372036854775808)", "query: rows:"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			db := newDB(t)
			var ids []int64
			got := query.QueryEach(t.Context(), db, productMapper, func(p product) error {
				ids = append(ids, p.ID)
				return nil
			}, tc.statement)
			if got.IsOk() || !strings.Contains(got.UnwrapErr().Error(), tc.wantError) {
				t.Fatalf("expected %q, got %v", tc.wantError, got)
			}
			if !slices.Equal(ids, []int64{1}) {
				t.Fatalf("expected only the first row, got %v", ids)
			}
			assertCursorReleased(t, db)
			if all := query.QueryAll(t.Context(), db, productMapper, tc.statement); all.IsOk() {
				t.Fatal("QueryAll accepted an incomplete result")
			}
		})
	}
}

func TestQueryEachStopsOnVisitorError(t *testing.T) {
	db := newDB(t)
	stop := errors.New("stop")
	visited := 0
	got := query.QueryEach(t.Context(), db, productMapper, func(_ product) error {
		visited++
		return stop
	}, "SELECT 1 AS id UNION ALL SELECT 'bad'")
	if visited != 1 || got.IsOk() || !errors.Is(got.UnwrapErr(), stop) {
		t.Fatalf("got %v, visits %d", got, visited)
	}
	assertCursorReleased(t, db)
}

func TestQueryEachCancelled(t *testing.T) {
	db := newDB(t)
	ctx, cancel := context.WithCancel(t.Context())
	defer cancel()
	visited := 0
	got := query.QueryEach(ctx, db, productMapper, func(_ product) error {
		visited++
		cancel()
		return nil
	}, "SELECT 1 AS id UNION ALL SELECT 2")
	if visited != 1 || got.IsOk() || !errors.Is(got.UnwrapErr(), context.Canceled) {
		t.Fatalf("got %v, visits %d", got, visited)
	}
	assertCursorReleased(t, db)
}

func TestQueryEachPanicClosesCursor(t *testing.T) {
	db := newDB(t)
	defer func() {
		if got := recover(); got != "visitor" {
			t.Fatalf("unexpected panic value %v", got)
		}
		assertCursorReleased(t, db)
	}()
	query.QueryEach(t.Context(), db, productMapper, func(_ product) error {
		panic("visitor")
	}, "SELECT 1 AS id")
}

func TestQueryEachRollback(t *testing.T) {
	db := newDB(t)
	ctx := t.Context()
	stop := errors.New("abort")
	got := query.WithTx(ctx, db, func(tx *query.Tx) result.Result[int, error] {
		if err := query.Exec(ctx, tx, "INSERT INTO products(id) VALUES (42)"); err.IsErr() {
			return result.Err[int, error](err.UnwrapErr())
		}
		return query.QueryEach(ctx, tx, productMapper, func(_ product) error { return stop }, "SELECT id FROM products")
	})
	if got.IsOk() || !errors.Is(got.UnwrapErr(), stop) {
		t.Fatalf("unexpected transaction result %v", got)
	}
	var count int
	if err := db.QueryRowContext(ctx, "SELECT COUNT(*) FROM products").Scan(&count); err != nil || count != 0 {
		t.Fatalf("expected rollback, got count %d and error %v", count, err)
	}
}

func assertCursorReleased(t *testing.T, db *query.DB) {
	t.Helper()
	if got := db.Raw().Stats().InUse; got != 0 {
		t.Fatalf("cursor retained %d connection(s)", got)
	}
}
