package device

import (
	"strings"
	"testing"
)

func TestParse(t *testing.T) {
	for _, id := range []string{"a", "Phone_1-A", strings.Repeat("x", 32)} {
		if got, err := Parse(Prefix + id); err != nil || got != id {
			t.Fatal(id, got, err)
		}
	}
	for _, id := range []string{"", "Ã", "a/b", "a b", "a\n", strings.Repeat("x", 33)} {
		if _, err := Parse(Prefix + id); err == nil {
			t.Fatal("bad device", id)
		}
	}
	if id, err := Parse("legacy"); id != "" || err != nil {
		t.Fatal("unmarked username")
	}
}
