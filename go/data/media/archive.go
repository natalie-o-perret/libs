package media

import (
	"context"
	"errors"
	"strconv"
	"strings"
	"unicode/utf8"
)

// Entry represents one regular archive member. Duplicate paths are allowed.
type Entry struct {
	Path string
	Size int
}

// Entries lists regular members in archive order, including empty files.
// A standalone compressed stream has one member named data.
func Entries(ctx context.Context, path string) ([]Entry, error) {
	file, err := localFile(path)
	if err != nil {
		return nil, err
	}
	listing, err := capture(ctx, mib, "libs-archive", "entries", file)
	if err != nil {
		return nil, err
	}
	var entries []Entry
	for line := range strings.Lines(string(listing)) {
		s, name, ok := strings.Cut(strings.TrimSuffix(line, "\n"), "\t")
		size, err := strconv.Atoi(s)
		if !ok || err != nil || size < 0 || size > 64*mib || name == "" ||
			!utf8.ValidString(name) || strings.ContainsAny(name, "\t\r\x00") {
			return nil, errors.New("invalid archive listing")
		}
		entries = append(entries, Entry{Path: name, Size: size})
	}
	return entries, nil
}

// Read returns one member by its zero-based index in Entries, in memory.
func Read(ctx context.Context, path string, index int) ([]byte, error) {
	if index < 0 || index >= 10000 {
		return nil, errors.New("invalid archive index")
	}
	file, err := localFile(path)
	if err != nil {
		return nil, err
	}
	return capture(ctx, 64*mib, "libs-archive", "read", file, strconv.Itoa(index))
}
