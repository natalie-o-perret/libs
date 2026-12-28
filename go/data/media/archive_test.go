package media

import (
	"slices"
	"testing"
)

func TestArchive(t *testing.T) {
	file := mockTools(t, map[string]string{"libs-archive": `
case "$1:$3" in
  entries:) printf "2\tété.txt\n0\tété.txt\n" ;;
  read:0) printf 'ab' ;;
  read:1) exit 0 ;;
  *) exit 1 ;;
esac`})
	ctx := t.Context()
	list, err := Entries(ctx, file)
	if err != nil || !slices.Equal(list, []Entry{{"été.txt", 2}, {"été.txt", 0}}) {
		t.Fatalf("%v %v", list, err)
	}
	for i, want := range []string{"ab", ""} {
		if b, err := Read(ctx, file, i); err != nil || string(b) != want {
			t.Fatalf("member %d: %v %v", i, b, err)
		}
	}
	for _, i := range []int{-1, 2, 10000} {
		if _, err := Read(ctx, file, i); err == nil {
			t.Errorf("accepted index %d", i)
		}
	}
}

func TestInvalidListing(t *testing.T) {
	for _, cmd := range []string{"echo junk", "exit 1", `printf '67108865\tlarge\n'`} {
		path := mockTools(t, map[string]string{"libs-archive": cmd})
		if _, err := Entries(t.Context(), path); err == nil {
			t.Errorf("accepted invalid listing from %q", cmd)
		}
	}
}
