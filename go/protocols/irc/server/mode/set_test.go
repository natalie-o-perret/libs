package mode_test

import (
	"testing"

	"github.com/natalie-o-perret/libs/go/protocols/irc/irc"
	"github.com/natalie-o-perret/libs/go/protocols/irc/server/mode"
)

func TestSetApplyFlags(t *testing.T) {
	s := mode.New()
	v := mode.ChannelValidator{}
	changes := irc.ParseModeString("+imn", nil)
	applied := s.Apply(changes, v)
	if len(applied) != 3 {
		t.Fatalf("expected 3 applied changes, got %d", len(applied))
	}
	if !s.Has('i') || !s.Has('m') || !s.Has('n') {
		t.Error("flags not set")
	}

	// Idempotent
	applied2 := s.Apply(changes, v)
	if len(applied2) != 0 {
		t.Errorf("expected 0 on re-apply of same flags, got %d", len(applied2))
	}

	// Unset
	un := irc.ParseModeString("-m", nil)
	s.Apply(un, v)
	if s.Has('m') {
		t.Error("+m should have been removed")
	}
}

func TestSetApplyList(t *testing.T) {
	s := mode.New()
	v := mode.ChannelValidator{}
	changes := irc.ParseModeString("+b", []string{"*!*@evil.host"})
	s.Apply(changes, v)

	list := s.List('b')
	if len(list) != 1 || list[0] != "*!*@evil.host" {
		t.Errorf("ban list: got %v", list)
	}

	// Remove
	rem := irc.ParseModeString("-b", []string{"*!*@evil.host"})
	s.Apply(rem, v)
	if len(s.List('b')) != 0 {
		t.Error("ban should have been removed")
	}
}

func TestFormatModeChanges(t *testing.T) {
	changes := []irc.ModeChange{
		{Add: true, Mode: 'o', Arg: "nick"},
		{Add: true, Mode: 'v', Arg: "other"},
		{Add: false, Mode: 'm'},
	}
	modeStr, args := irc.FormatModeChanges(changes)
	if modeStr == "" {
		t.Error("expected non-empty mode string")
	}
	if len(args) != 2 {
		t.Errorf("expected 2 args, got %d: %v", len(args), args)
	}
}

func TestManyModesAndNoChanges(t *testing.T) {
	s := mode.New()
	validator := mode.ChannelValidator{}
	const flags = "imnsptrzcCSGNu fjQKLP"
	changes := irc.ParseModeString("+"+flags, nil)
	if got := s.Apply(changes, validator); len(got) != len(flags)-1 {
		t.Fatalf("applied %v", got)
	}
	if s.Apply(changes, validator) != nil || irc.ParseModeString("+-", nil) != nil {
		t.Fatal("expected nil changes")
	}
}

type anyFlags struct{ mode.ChannelValidator }

func (anyFlags) Type(rune) mode.ModeType { return mode.TypeFlag }

func TestCloneFlagsAndLazyStorage(t *testing.T) {
	var original mode.Set
	original.Apply(irc.ParseModeString("+mø", nil), anyFlags{})
	clone := original.Clone()
	clone.Apply(irc.ParseModeString("-mø", nil), anyFlags{})
	clone.Apply(irc.ParseModeString("+kb", []string{"secret", "nick!*@*"}), mode.ChannelValidator{})
	for _, flag := range "mø" {
		if !original.Has(flag) || clone.Has(flag) {
			t.Fatal("shared flags")
		}
	}
	if key, ok := clone.Arg('k'); !ok || key != "secret" {
		t.Fatal("missing key")
	}
	if len(clone.List('b')) != 1 || len(original.List('b')) != 0 {
		t.Fatal("ban list")
	}
}

func TestFlagChangesAndCloneAcrossRanges(t *testing.T) {
	s := mode.New()
	applied := s.Apply(irc.ParseModeString("+AAz1ø-z1+A", nil), anyFlags{})
	if len(applied) != 6 || !s.Has('A') || !s.Has('ø') || s.Has('z') || s.Has('1') {
		t.Fatalf("changes %v, state %s", applied, s)
	}
	clone := s.Clone()
	clone.Apply(irc.ParseModeString("-Aø+z1", nil), anyFlags{})
	if s.String() != "+Aø" || clone.String() != "+z1" {
		t.Fatalf("sets %s and %s", s, clone)
	}
}
