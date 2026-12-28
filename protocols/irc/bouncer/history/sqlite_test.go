package history_test

import (
	"path/filepath"
	"testing"
	"time"

	"github.com/natalie-o-perret/go-libs/protocols/irc/bouncer/history"
	"github.com/natalie-o-perret/go-libs/protocols/irc/irc"
)

func TestSQLiteReopen(t *testing.T) {
	path := filepath.Join(t.TempDir(), "history.db")
	open := func() *history.SQLiteStore {
		store, err := history.NewSQLiteStore(path, 2)
		if err != nil {
			t.Fatal(err)
		}
		return store
	}
	store := open()
	now := time.Now().UTC()
	for _, key := range [][2]string{{"net", "#one"}, {"elsewhere", "#one"}, {"net", "#two"}} {
		for i, id := range []string{"a", "b", "c"} {
			msg := makeMsg(key[0] + key[1] + id)
			msg.Tags = irc.Tags{"msgid": id}
			if err := store.Append(key[0], key[1], now.Add(time.Duration(i)*time.Second), msg); err != nil {
				t.Fatal(err)
			}
		}
	}
	if err := store.Close(); err != nil {
		t.Fatal(err)
	}
	store = open()
	defer func() { _ = store.Close() }()
	for _, test := range []struct {
		q    history.Query
		want string
	}{
		{history.Query{}, "bc"}, {history.Query{AfterMsgID: "b"}, "c"}, {history.Query{Limit: 1}, "c"}, {history.Query{Before: &now}, ""}, {history.Query{AfterMsgID: "a"}, ""},
	} {
		rows, err := store.Query("net", "#one", test.q)
		if err != nil {
			t.Fatal(err)
		}
		got := ""
		for _, row := range rows {
			id := row.Msg.Tags["msgid"]
			if row.Msg.Param(1) != "net#one"+id || !row.Time.After(now) {
				t.Fatal(row)
			}
			got += id
		}
		if got != test.want {
			t.Errorf("%v: got %q want %q", test.q, got, test.want)
		}
	}
}

func TestInvalidSession(t *testing.T) {
	store, err := history.NewSQLiteStore(":memory:", 2)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = store.Close() }()
	for _, bad := range []history.Session{
		{Nick: "bad\r\nNICK x"}, {Channels: []string{"#x key"}}, {Channels: []string{"#x,#y"}},
		{Channels: []string{"not-an-irc-channel"}}, {Channels: []string{"#x\x00"}},
	} {
		if store.SaveSession("net", "localhost", "one", bad) == nil {
			t.Errorf("accepted %+v", bad)
		}
	}
}
