package main

import (
	"strings"
	"testing"
)

func TestInput(t *testing.T) {
	target := ""
	for _, step := range [][3]string{
		{"/join #go", "JOIN #go", "#go"},
		{"hello world", "PRIVMSG #go :hello world", "#go"},
		{"/msg someone hello there", "PRIVMSG someone :hello there", "#go"},
		{"/nick other", "NICK other", "#go"},
		{"/part", "PART #go", ""},
		{"/target someone", "", "someone"},
		{"hello", "PRIVMSG someone hello", "someone"},
		{"/quit bye", "QUIT bye", "someone"},
	} {
		m, dest, err := command(step[0], target)
		if err != nil {
			t.Fatal(err)
		}
		line := ""
		if m != nil {
			line = m.String()
		}
		if line != step[1] || dest != step[2] {
			t.Fatalf("%q: got %q -> %q", step[0], line, dest)
		}
		target = dest
	}
	for _, line := range []string{"/join", "/msg missing", "/part #a #b", "/join #a\rQUIT", "/nick bad nick", strings.Repeat("x", 520)} {
		if _, _, err := command(line, "#go"); err == nil {
			t.Fatalf("accepted %q", line)
		}
	}
	if printable("\x1b[2J\ahello") != "[2Jhello" {
		t.Fatal("unsafe terminal output")
	}
}
