package pretty

import (
	"strings"
	"testing"
)

func TestPlainTableMatchesStyledTable(t *testing.T) {
	values := [][]any{
		{"1", "12345", "123", "1.45", "-12", "011", "0", "9999"},
		{"abc", " leading", "trailing ", "", "1", "1234", "1.45", strings.Repeat("x", maxCellWidth)},
		{1, -10, 0, int64(-10000000), uint64(1234567890123456789), 2, 3, 4},
	}
	for _, a := range values {
		for _, b := range values {
			var rows []map[string]any
			for i := range a {
				rows = append(rows, map[string]any{"one": a[i], "secondKey": b[i]})
				for _, columns := range [][]string{{"one"}, {"one", "secondKey"}} {
					got, ok := plainTable(rows, columns)
					var want strings.Builder
					if err := styledTable(&want, "", rows, columns, nil, nil); err != nil {
						t.Fatal(err)
					}
					if !ok || got != want.String() {
						t.Fatalf("rows %v, columns %v:\n%q\n%q", rows, columns, got, want.String())
					}
				}
			}
		}
	}
}

func TestNonPlainCellsUseStyledTable(t *testing.T) {
	for _, v := range []any{"日本語", "line\nbreak", strings.Repeat("a", maxCellWidth+1), true, 1, nil} {
		if _, ok := plainTable([]map[string]any{{"a": "text"}, {"a": v}}, []string{"a"}); ok {
			t.Errorf("accepted %v", v)
		}
	}
}
