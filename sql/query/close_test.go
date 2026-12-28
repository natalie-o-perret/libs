package query_test

import (
	"context"
	"database/sql"
	"database/sql/driver"
	"errors"
	"io"
	"testing"

	"github.com/natalie-o-perret/go-libs/sql/query"
)

// SQLite does not provide a reliable way to fail Rows.Close on demand.
// Use an isolated connector so the test never registers a global SQL driver.
type closeConnector struct{ failure error }

func (c closeConnector) Driver() driver.Driver { return c }
func (c closeConnector) Open(_ string) (driver.Conn, error) {
	return closeConn{failure: c.failure}, nil
}
func (c closeConnector) Connect(_ context.Context) (driver.Conn, error) { return c.Open("") }

type closeConn struct{ failure error }

func (closeConn) Prepare(_ string) (driver.Stmt, error) { return nil, driver.ErrSkip }
func (closeConn) Begin() (driver.Tx, error)             { return nil, driver.ErrSkip }
func (closeConn) Close() error                          { return nil }
func (c closeConn) QueryContext(_ context.Context, _ string, _ []driver.NamedValue) (driver.Rows, error) {
	return &closeRows{failure: c.failure}, nil
}

type closeRows struct {
	failure error
	read    bool
}

func (r *closeRows) Columns() []string { return []string{"id"} }
func (r *closeRows) Close() error      { return r.failure }
func (r *closeRows) Next(dest []driver.Value) error {
	if r.read {
		return io.EOF
	}
	r.read = true
	dest[0] = int64(1)
	return nil
}

func TestQueryEachCloseError(t *testing.T) {
	closeErr := errors.New("close failure")
	db := sql.OpenDB(closeConnector{failure: closeErr})
	t.Cleanup(func() { _ = db.Close() })

	got := query.QueryEach(t.Context(), db, productMapper, func(_ product) error { return nil }, "SELECT id")
	if got.IsOk() || !errors.Is(got.UnwrapErr(), closeErr) {
		t.Fatalf("missing close error after exhaustion: %v", got)
	}
	visitErr := errors.New("visitor failed")
	got = query.QueryEach(t.Context(), db, productMapper, func(_ product) error { return visitErr }, "SELECT id")
	if got.IsOk() || !errors.Is(got.UnwrapErr(), visitErr) || !errors.Is(got.UnwrapErr(), closeErr) {
		t.Fatalf("expected both visitor and close errors, got %v", got)
	}
}

type closedQuerier struct{ *query.DB }

func (q closedQuerier) QueryContext(ctx context.Context, stmt string, args ...any) (*sql.Rows, error) {
	rows, err := q.DB.QueryContext(ctx, stmt, args...)
	if err != nil {
		return nil, err
	}
	return rows, rows.Close()
}

func TestQueryEachClosedBeforeColumns(t *testing.T) {
	db := newDB(t)
	got := query.QueryEach(t.Context(), closedQuerier{db}, productMapper, func(_ product) error {
		t.Fatal("visitor called on closed rows")
		return nil
	}, "SELECT 1 AS id")
	if got.IsOk() {
		t.Fatal("expected a column lookup error")
	}
	assertCursorReleased(t, db)
}
