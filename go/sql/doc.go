// Package gosql is a zero-reflection, generics-native SQL library for Go 1.27+.
//
// No reflection. No struct tags. No code generation. Pure generics, explicit
// column bindings, and railway-oriented error handling via Result[T,E].
//
// It provides two packages:
//
//   - [github.com/natalie-o-perret/libs/go/sql/scan]: Mapper[T] for explicit column bindings
//   - [github.com/natalie-o-perret/libs/go/sql/query]: Query[T], QueryEach[T], QueryOne[T], QueryAll[T], Exec, WithTx[T]
//
// The query helpers return result.Result from
// [github.com/natalie-o-perret/libs/go/functionalish].
package gosql
