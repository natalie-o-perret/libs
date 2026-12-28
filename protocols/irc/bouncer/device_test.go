package bouncer

import (
	"errors"
	"strings"
	"testing"

	"github.com/natalie-o-perret/go-libs/protocols/irc/bouncer/history"
	"github.com/natalie-o-perret/go-libs/protocols/irc/irc"
)

type failedWriter struct{ recordingConn }

func (*failedWriter) Write([]byte) (int, error) { return 0, errors.New("connection lost") }

func TestIndependentReplay(t *testing.T) {
	b := New(Config{Users: []UserConfig{{Name: "Alice"}, {Name: "Bob"}}})
	n := newNetwork(NetworkConfig{Name: "work"}, history.NewMemoryStore(12))
	n.state.Nick = "me"
	n.handleUpstream(irc.MustParse(":me JOIN #room"))
	register := func(account, user string) (*DownstreamSession, *recordingConn) {
		conn := &recordingConn{}
		ds := newDownstreamSession(conn, b)
		ds.network, ds.nick = n, "me"
		ds.caps[irc.CapChatHistory] = true
		if !ds.identify(n, account, user) || !n.attach(ds) {
			return nil, conn
		}
		ds.replayState(n)
		return ds, conn
	}
	phone, _ := register("alice", "device-mobile")
	laptop, _ := register("Alice", "device-laptop")
	if phone == nil || laptop == nil {
		t.Fatal("registration failed")
	}
	for _, name := range []string{"device-mobile", "device-", "device-bad/name", "device-" + strings.Repeat("x", 33)} {
		if ds, _ := register("ALICE", name); ds != nil {
			t.Fatalf("invalid or duplicate device %q accepted", name)
		}
	}
	n.handleUpstream(irc.MustParse(":anna PRIVMSG #room :first"))
	n.detach(phone)
	n.handleUpstream(irc.MustParse(":anna PRIVMSG #room :second"))
	n.detach(laptop)
	broken := newDownstreamSession(&failedWriter{}, b)
	broken.network = n
	if !broken.identify(n, "alice", "device-mobile") {
		t.Fatal("invalid ID")
	}
	broken.replayState(n)
	_, p := register("ALICE", "device-mobile")
	laptop, l := register("Alice", "device-laptop")
	_, other := register("Bob", "device-mobile")
	if strings.Contains(p.String(), "first") || !strings.Contains(p.String(), "second") || strings.Contains(l.String(), "PRIVMSG") || strings.Count(other.String(), "PRIVMSG") != 2 {
		t.Fatal(p.String(), l.String(), other.String())
	}
	// A named cursor does not truncate explicit CHATHISTORY requests.
	l.Reset()
	laptop.handleChatHistory(irc.MustParse("CHATHISTORY LATEST #room * 50"))
	if !strings.Contains(l.String(), "second") {
		t.Fatal("missing explicit history")
	}
}
