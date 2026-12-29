package list_test

import (
	"slices"
	"testing"

	"github.com/natalie-o-perret/libs/go/functionalish/list"
)

func TestPersistentAppendAcrossBoundaries(t *testing.T) {
	var values list.List[int]
	var expected []int
	for i := range 73 {
		original := values
		batch := []int{i}
		values = values.Append(batch...)
		batch[0] = -1
		other := original.Append(-2)
		if !slices.Equal(original.ToSlice(), expected) || other.At(i).Unwrap() != -2 {
			t.Fatalf("changed another list at %d", i)
		}
		expected = append(expected, i)
		if !slices.Equal(values.ToSlice(), expected) || values.At(i).Unwrap() != i {
			t.Fatalf("wrong append at %d", i)
		}
	}
	for i := 0; i <= len(expected); i++ {
		if !slices.Equal(values.Truncate(i).Concat(values.Skip(i)).ToSlice(), expected) {
			t.Fatalf("split at %d", i)
		}
		if !slices.Equal(values.InsertAt(i, -1).RemoveAt(i).ToSlice(), expected) {
			t.Fatalf("insert at %d", i)
		}
	}
	if !slices.Equal(slices.Collect(values.All()), expected) {
		t.Fatal("iteration")
	}
	if !slices.Equal(values.Map(func(x int) int { return x }).Rev().Rev().ToSlice(), expected) {
		t.Fatal("map or reverse")
	}
	if sum, ok := values.Reduce(func(a, b int) int { return a + b }); !ok || sum != 72*73/2 {
		t.Fatalf("sum %d", sum)
	}
	if !slices.Equal(values.SkipWhile(func(x int) bool { return x < 70 }).ToSlice(), expected[70:]) {
		t.Fatal("skip")
	}
}
