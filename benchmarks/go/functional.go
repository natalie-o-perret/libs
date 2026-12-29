package main

import (
	"context"
	"errors"
	"maps"
	"slices"

	"github.com/benbjohnson/immutable"
	mapset "github.com/deckarep/golang-set/v2"
	"github.com/natalie-o-perret/libs/go/functionalish/kv"
	"github.com/natalie-o-perret/libs/go/functionalish/list"
	"github.com/natalie-o-perret/libs/go/functionalish/option"
	"github.com/natalie-o-perret/libs/go/functionalish/pipe"
	"github.com/natalie-o-perret/libs/go/functionalish/pseq"
	"github.com/natalie-o-perret/libs/go/functionalish/result"
	"github.com/natalie-o-perret/libs/go/functionalish/seq"
	"github.com/natalie-o-perret/libs/go/functionalish/set"
	"github.com/natalie-o-perret/libs/go/functionalish/slice"
	"github.com/natalie-o-perret/libs/go/functionalish/taskseq"
	"github.com/natalie-o-perret/libs/go/functionalish/tuple"
	"github.com/natalie-o-perret/libs/go/functionalish/validation"
	"github.com/samber/lo"
	"github.com/samber/lo/it"
	"github.com/samber/lo/parallel"
	"github.com/samber/mo"
)

func functionalCases() {
	xs := make([]int, 1024)
	dict := make(map[int]int, len(xs))
	for i := range xs {
		xs[i] = i
		dict[i] = i + 1
	}
	even := func(i int) bool { return i%2 == 0 }
	square := func(i int) int { return i * i }
	compare("19", "Lazy filter and square 1024 ints to slice", "lo/it", func() []int {
		return seq.OfSlice(xs).Filter(even).Map(square).ToSlice()
	}, func() []int {
		return slices.Collect(it.Map(it.Filter(slices.Values(xs), even), square))
	})
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	task := func(ctx context.Context, n int) (int, error) { return square(n), ctx.Err() }
	compare("20", "Cancellable fallible map of 1024 ints, success", "Go context loop", func() []int {
		return must(taskseq.FromSeq(slices.Values(xs)).MapAsync(task).ToSlice(ctx))
	}, func() []int {
		var out []int
		for v := range slices.Values(xs) {
			out = append(out, must(task(ctx, v)))
		}
		return out
	})
	compare("21", "Ordered parallel square of 1024 ints", "lo/parallel", func() []int {
		return pseq.OfSlice(xs).Map(square).ToSlice()
	}, func() []int { return parallel.Map(xs, func(v, _ int) int { return square(v) }) })
	compare("22", "Eager square of 1024 ints", "lo", func() []int { return slice.FromSlice(xs).Map(square).ToSlice() }, func() []int {
		return lo.Map(xs, func(v, _ int) int { return square(v) })
	})
	l, r := list.FromSlice(xs), immutable.NewList(xs...)
	compare("23", "Immutable append to 1024 ints and read last", "immutable.List", func() int {
		return l.Append(42).At(len(xs)).Unwrap()
	}, func() int { return r.Append(42).Get(len(xs)) })
	a, b := set.FromSlice(xs[:768]), set.FromSlice(xs[256:])
	c, d := mapset.NewThreadUnsafeSet(xs[:768]...), mapset.NewThreadUnsafeSet(xs[256:]...)
	compareAs("24", "Intersect two sets of 768 ints into a slice", "golang-set unsynchronised", func() []int {
		return a.Intersect(b).ToSlice()
	}, func() []int { return c.Intersect(d).ToSlice() }, func(x []int) any { slices.Sort(x); return x })
	compare("25", "Square 1024 map values into a new map", "maps.All loop", func() map[int]int {
		return kv.Of(dict).MapValues(square).ToMapWithCapacity(len(dict))
	}, func() map[int]int {
		out := make(map[int]int, len(dict))
		for k, v := range maps.All(dict) {
			out[k] = square(v)
		}
		return out
	})
	compare("26", "Sum 1024 mapped options, half absent", "mo.Option", func() int {
		total := 0
		for _, x := range xs {
			v := option.None[int]()
			if even(x) {
				v = option.Some(x)
			}
			total += v.Map(square).UnwrapOr(-1)
		}
		return total
	}, func() int {
		total := 0
		for _, x := range xs {
			v := mo.None[int]()
			if even(x) {
				v = mo.Some(x)
			}
			total += v.MapValue(square).OrElse(-1)
		}
		return total
	})
	failure := errors.New("odd")
	compare("27", "Sum 1024 mapped results, half errors", "mo.Result", func() int {
		total := 0
		for _, x := range xs {
			v := result.Err[int](failure)
			if even(x) {
				v = result.Ok[int, error](x)
			}
			total += v.Map(square).UnwrapOr(-1)
		}
		return total
	}, func() int {
		total := 0
		for _, x := range xs {
			v := mo.Err[int](failure)
			if even(x) {
				v = mo.Ok(x)
			}
			total += v.MapValue(square).OrElse(-1)
		}
		return total
	})
	compare("28", "Validate 1024 ints and collect all 64 failures", "Go error slice", func() []int {
		return validation.CollectErrors(xs, func(x int) validation.Validation[int, int] {
			if x%16 == 0 {
				return validation.Failure[int](x)
			}
			return validation.Success[int](x)
		})
	}, func() []int {
		var failures []int
		for _, x := range xs {
			if x%16 == 0 {
				failures = append(failures, x)
			}
		}
		return failures
	})
	multiply := func(a, b int) int { return a * b }
	compare("29", "Sum products of 1024 pairs", "lo.T2", func() int {
		total := 0
		for i, x := range xs {
			total += tuple.Of(i, x).Apply(multiply)
		}
		return total
	}, func() int {
		total := 0
		for i, x := range xs {
			p := lo.T2(i, x)
			total += multiply(p.A, p.B)
		}
		return total
	})
	add := func(v int) int { return v + 3 }
	halve := func(v int) int { return v / 2 }
	compare("30", "Sum 1024 add, square and halve pipelines", "Go nested calls", func() int {
		total := 0
		for _, x := range xs {
			total += pipe.Pipe3(x, add, square, halve)
		}
		return total
	}, func() int {
		total := 0
		for _, x := range xs {
			total += halve(square(add(x)))
		}
		return total
	})
}
