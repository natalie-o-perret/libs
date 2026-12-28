# go-sql

[![CI](https://github.com/natalie-o-perret/libs/actions/workflows/go-ci.yml/badge.svg)](https://github.com/natalie-o-perret/libs/actions/workflows/go-ci.yml)
[![Go Reference](https://pkg.go.dev/badge/github.com/natalie-o-perret/libs/go/sql.svg)](https://pkg.go.dev/github.com/natalie-o-perret/libs/go/sql)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Contributing](https://img.shields.io/badge/contributing-guide-blue)](CONTRIBUTING.md)
A zero-reflection, generics-native SQL library for Go 1.27+.
No reflection. No struct tags. No code generation. Explicit column bindings and railway-oriented error handling.

Use the latest patched stable Go release.
> [!NOTE]
> Companion library to [go-functionalish](https://github.com/natalie-o-perret/libs/tree/main/go/functionalish).
>
> Query helpers return `result.Result`. Use `QueryEach` to stream rows with error reporting.

[Ecosystem comparison](../../docs/ecosystem/go.md#sql)

## Packages

| Package | Description                                                                                            |
|---------|--------------------------------------------------------------------------------------------------------|
| `scan`  | `Mapper[T]` -- explicit, zero-reflection column -> field bindings                                      |
| `query` | `Query[T]`, `QueryEach[T]`, `QueryAll[T]`, `QueryOne[T]`, `Exec`, `WithTx[T]` -- typed query execution |

## Quick start

```go
import (
    "github.com/natalie-o-perret/libs/go/sql/scan"
    "github.com/natalie-o-perret/libs/go/sql/query"
)
```

### scan: explicit column bindings

Define a mapper once, reuse it everywhere. No reflection, no struct tags, no magic.

```go
type User struct {
    ID   int64
    Name string
    Age  int
}
// Explicit getter func -- the compiler verifies the field type.
var UserMapper = scan.NewMapper[User](
    scan.Column("id",   func(u *User) *int64  { return &u.ID }),
    scan.Column("name", func(u *User) *string { return &u.Name }),
    scan.Column("age",  func(u *User) *int    { return &u.Age }),
)
```

Unknown columns returned by the query are silently discarded -- the mapper only
reads what it knows about. Extra fields in the struct that have no matching
column binding are left at their zero value.

### query: typed execution

All functions accept a `Querier` -- satisfied by both `*query.DB` and `*query.Tx` --
so the exact same call works inside or outside a transaction.

#### QueryAll -- fully materialised

```go
db := query.New(sqlDB)
res := query.QueryAll(ctx, db, UserMapper,
    "SELECT id, name, age FROM users WHERE age > $1", 18)
// result.Result[[]User, error]
users := res.UnwrapOr(nil)
```

#### QueryEach streams rows and reports errors

```go
res := query.QueryEach(ctx, db, UserMapper, func(u User) error {
    _, err := fmt.Fprintln(w, u.Name)
    return err
}, "SELECT id, name, age FROM users WHERE age >= $1 ORDER BY id", 18)
if res.IsErr() {
    return res.UnwrapErr()
}
fmt.Println("Rows written", res.Unwrap())
```

The callback runs synchronously and returns an error to stop. On success
you get the number of rows visited. The cursor closes before return, even
on early exit. Use `errors.Is` to recognise a callback or database error.
Rows already sent to a writer stay written if a later row fails.

#### Query returns a lazy cursor-backed Seq[T]

Consume this sequence once. Leaving it unstarted holds the cursor open.
A scan or driver error during iteration silently truncates the results.

```go
res := query.Query(ctx, db, UserMapper, "SELECT id, name, age FROM users ORDER BY id")
// result.Result[seq.Seq[User], error]
// Rows are closed when the Seq is fully consumed or the consumer breaks early.
names := res.Unwrap().
    Filter(func(u User) bool { return u.Age >= 18 }).
    Map(func(u User) string { return u.Name }).
    ToSlice()
```

#### QueryOne -- first row as Option[T]

```go
res := query.QueryOne(ctx, db, UserMapper,
    "SELECT id, name, age FROM users WHERE id = $1", userID)
// result.Result[option.Option[User], error]
// Ok(None) when the row does not exist -- no sql.ErrNoRows to check.
switch {
case res.IsErr():
    return res.UnwrapErr()
case res.Unwrap().IsNone():
    // not found
default:
    u := res.Unwrap().Unwrap()
    fmt.Println(u.Name)
}
```

#### Exec -- INSERT / UPDATE / DELETE / DDL

```go
r := query.Exec(ctx, db, "INSERT INTO users VALUES ($1, $2, $3)", 1, "Alice", 30)
// result.Result[sql.Result, error]
```

### WithTx: railway-oriented transactions

`WithTx` is a single function that handles the entire transaction lifecycle:
commit on `Ok`, rollback on `Err`. The fn's result is returned unchanged.

```go
r := query.WithTx(ctx, db, func(tx *query.Tx) result.Result[int64, error] {
    // tx satisfies Querier -- pass it to any query function directly
    er := query.Exec(ctx, tx,
        `INSERT INTO orders (user_id, total) VALUES ($1, $2)`, userID, total)
    if er.IsErr() {
        return result.Err[int64, error](er.UnwrapErr()) // triggers rollback
    }
    id, _ := er.Unwrap().LastInsertId()
    return result.Ok[int64, error](id) // triggers commit
})
```

### Railway pipeline

Because every function returns a `result.Result`, you can compose them with
`result.Bind` from [go-functionalish](https://github.com/natalie-o-perret/libs/tree/main/go/functionalish/result):

```go
r := result.Bind(
    query.QueryOne(ctx, db, UserMapper, "SELECT ... WHERE id = $1", id),
    func(opt option.Option[User]) result.Result[Profile, error] {
        u, ok := opt.ValueOk()
        if !ok {
            return result.Err[Profile, error](ErrNotFound)
        }
        return query.QueryOne(ctx, db, ProfileMapper,
            "SELECT ... WHERE user_id = $1", u.ID).
            Map(func(o option.Option[Profile]) Profile { return o.Unwrap() })
    },
)
```

## Design notes

### Why explicit getter functions instead of struct tags?

```go
// struct-tag approach (GORM, sqlx)
type User struct {
    ID   int64  `db:"id"`
    Name string `db:"name"`
}
// go-sql approach
scan.Column("id", func(u *User) *int64 { return &u.ID })
```

Struct tags are strings -- invisible to the compiler, invisible to `go vet`,
invisible to your IDE's rename refactoring. If you rename `User.ID` to `User.UserID`,
the tag silently becomes wrong and you find out at runtime.
With getter functions, the compiler catches the mismatch immediately. The function
body is just `return &u.ID` -- one pointer dereference, zero allocations,
identical to what you'd write by hand.

### Why no code generation?

Code generation (sqlc, Ent, jet) is a valid approach but adds a workflow step
(`go generate` in CI, regenerate after every schema change) and produces files
you didn't write. `go-sql` fits the niche between "full codegen" and "pure
reflection": explicit, compile-time-safe, nothing generated.

### Choosing a query helper

| Helper | Success value | Late row errors | Cursor closes |
| --- | --- | --- | --- |
| `QueryEach[T]` | `int` count | Returned as `Err` | Before return |
| `QueryAll[T]` | `[]T` | Returned as `Err` | Before return |
| `Query[T]` | `seq.Seq[T]` | End the sequence silently | When iteration finishes or breaks |

Use `QueryEach` for large results where a partial read must be detectable.
Use `QueryAll` to collect the full slice before acting on any row.

## Dependency graph

```text
scan   =>  (none)
query  =>  scan, go-functionalish/option, go-functionalish/result, go-functionalish/seq
```
