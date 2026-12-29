package data_test

import (
	"errors"
	"github.com/natalie-o-perret/libs/go/data"
	"testing"
)

func TestCycleAcrossDepths(t *testing.T) {
	chain := make([][]any, 20)
	for i := range chain {
		chain[i] = []any{nil}
		if i > 0 {
			chain[i-1][0] = chain[i]
		}
	}
	for _, depth := range []int{0, 7, 8, 15, 19, -1} {
		var want error
		if depth >= 0 {
			chain[19][0] = chain[depth]
			want = data.ErrRecursive
		} else {
			chain[19][0] = nil
		}
		root := []any{chain[0], chain[0]}
		walked := data.Walk(root, func(data.Path, any) error { return nil })
		_, transformed := data.Transform(root, func(_ data.Path, v any) (any, error) { return v, nil })
		if !errors.Is(walked, want) || !errors.Is(transformed, want) {
			t.Errorf("cycle to %d: walk %v, transform %v", depth, walked, transformed)
		}
	}
}
