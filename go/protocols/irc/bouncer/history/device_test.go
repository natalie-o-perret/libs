package history_test

import (
	"fmt"
	"path/filepath"
	"testing"
	"time"

	"github.com/natalie-o-perret/libs/go/protocols/irc/bouncer/history"
)

func TestDevicePositions(t *testing.T) {
	for _, backend := range []string{"memory", "sqlite"} {
		t.Run(backend, func(t *testing.T) {
			path := filepath.Join(t.TempDir(), "history.db")
			open := func() history.DeviceStore {
				if backend == "memory" {
					return history.NewMemoryStore(3)
				}
				s, err := history.NewSQLiteStore(path, 3)
				if err != nil {
					t.Fatal(err)
				}
				return s
			}
			s := open()
			t.Cleanup(func() { _ = s.Close() })
			phone := history.Device{Network: "chat", Account: "user", ID: "phone"}
			laptop, other, remote := phone, phone, phone
			laptop.ID, other.Account, remote.Network = "laptop", "admin", "other"
			for _, key := range []history.Device{phone, laptop, other, remote} {
				if err := s.Register(key); err != nil {
					t.Fatal(err)
				}
			}
			add := func(network, target, text string) int64 {
				// All messages share a timestamp and lack server-assigned IDs.
				id, err := s.AppendIndexed(network, target, time.Unix(1, 0), makeMsg(text))
				if err != nil {
					t.Fatal(err)
				}
				return id
			}
			pending := func(d history.Device, target string, limit int, want string) int64 {
				entries, id, err := s.Unread(d, target, limit)
				if err != nil {
					t.Fatal(err)
				}
				got := ""
				for _, entry := range entries {
					got += entry.Msg.Param(1)
				}
				if got != want {
					t.Fatalf("%v %q: got %q, want %q", d, target, got, want)
				}
				return id
			}
			first := add("chat", "#a", "a")
			last := add("chat", "#a", "b")
			add("other", "#a", "z")
			add("chat", "bob", "p")
			if err := s.Advance(phone, "#a", last); err != nil {
				t.Fatal(err)
			}
			if err := s.Advance(phone, "#a", first); err != nil {
				t.Fatal(err)
			}
			if backend == "sqlite" {
				if err := s.Close(); err != nil {
					t.Fatal(err)
				}
				s = open()
			}
			pending(phone, "#a", 50, "")
			pending(laptop, "#a", 50, "ab")
			pending(other, "#a", 50, "ab")
			pending(remote, "#a", 50, "z")
			pending(phone, "bob", 50, "p")
			add("chat", "#a", "c")
			pending(phone, "#a", 50, "c")
			add("chat", "#a", "d")
			add("chat", "#a", "e")
			pending(laptop, "#a", 50, "cde")
			pending(laptop, "#a", 2, "de")
			for i := 2; i < 64; i++ {
				d := phone
				d.ID = fmt.Sprintf("d%d", i)
				if err := s.Register(d); err != nil {
					t.Fatal(err)
				}
			}
			if err := s.Register(phone); err != nil {
				t.Fatal(err)
			}
			overflow := phone
			overflow.ID = "extra"
			if s.Register(overflow) == nil {
				t.Fatal("device limit ignored")
			}
			if _, _, err := s.Unread(overflow, "#a", 50); err == nil {
				t.Fatal("unknown device")
			}
			if s.Advance(overflow, "#a", last) == nil {
				t.Fatal("unknown device")
			}
		})
	}
}

func TestUnreadWrappedSuffix(t *testing.T) {
	store := history.NewMemoryStore(4)
	d := history.Device{Network: "chat", Account: "user", ID: "tablet"}
	if err := store.Register(d); err != nil {
		t.Fatal(err)
	}
	for i := range 7 {
		if err := store.Append("chat", "#a", time.Unix(1, 0), makeMsg(fmt.Sprint(i))); err != nil {
			t.Fatal(err)
		}
	}
	if err := store.Advance(d, "#a", 5); err != nil {
		t.Fatal(err)
	}
	entries, last, err := store.Unread(d, "#a", 50)
	if err != nil || last != 7 || len(entries) != 2 || entries[0].Msg.Param(1) != "5" || entries[1].Msg.Param(1) != "6" {
		t.Fatalf("unread suffix %v position %d error %v", entries, last, err)
	}
	entries[1] = nil
	again, _, err := store.Unread(d, "#a", 1)
	if err != nil || len(again) != 1 || again[0] == nil || again[0].Msg.Param(1) != "6" {
		t.Fatalf("unread suffix shares storage: %v, %v", again, err)
	}
}
