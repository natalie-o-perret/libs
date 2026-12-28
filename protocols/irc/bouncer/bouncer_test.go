package bouncer

import (
	"bytes"
	"net"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/natalie-o-perret/go-libs/protocols/irc/bouncer/history"
	"github.com/natalie-o-perret/go-libs/protocols/irc/irc"
	"golang.org/x/crypto/bcrypt"
)

type recordingConn struct{ bytes.Buffer }

func (*recordingConn) Close() error                     { return nil }
func (*recordingConn) LocalAddr() net.Addr              { return &net.TCPAddr{} }
func (*recordingConn) RemoteAddr() net.Addr             { return &net.TCPAddr{} }
func (*recordingConn) SetDeadline(time.Time) error      { return nil }
func (*recordingConn) SetReadDeadline(time.Time) error  { return nil }
func (*recordingConn) SetWriteDeadline(time.Time) error { return nil }

func TestChatHistoryLatest(t *testing.T) {
	store := history.NewMemoryStore(10)
	network := newNetwork(NetworkConfig{Name: "net"}, store)
	network.state.Channels["#chan"] = &ChannelState{Members: make(map[string]string)}
	for _, id := range []string{"one", "two", "three"} {
		msg := &irc.Message{
			Tags:    irc.Tags{"msgid": id},
			Prefix:  &irc.Prefix{Nick: "nick", User: "user", Host: "host"},
			Command: irc.PRIVMSG,
			Params:  []string{"#chan", id},
		}
		if err := store.Append("net", "#chan", time.Now(), msg); err != nil {
			t.Fatal(err)
		}
	}

	conn := &recordingConn{}
	ds := newDownstreamSession(conn, &Bouncer{})
	ds.nick = "reader"
	ds.network = network
	ds.caps = map[string]bool{
		irc.CapBatch:       true,
		irc.CapChatHistory: true,
		irc.CapMessageTags: true,
		irc.CapServerTime:  true,
	}
	ds.handleChatHistory(irc.MustParse("CHATHISTORY LATEST #chan * 2"))

	lines := strings.Split(strings.TrimSpace(conn.String()), "\r\n")
	if len(lines) != 4 {
		t.Fatalf("history lines: %q", lines)
	}
	start := irc.MustParse(lines[0])
	batchID := strings.TrimPrefix(start.Param(0), "+")
	for i, line := range lines[1:3] {
		msg := irc.MustParse(line)
		if msg.Tags["msgid"] != []string{"two", "three"}[i] || msg.Tags["batch"] != batchID {
			t.Errorf("history[%d]: %v", i, msg.Tags)
		}
	}
	if end := irc.MustParse(lines[3]); end.Param(0) != "-"+batchID {
		t.Fatalf("batch end: %q", lines[3])
	}
}

func TestCapabilityFiltering(t *testing.T) {
	conn := &recordingConn{}
	ds := newDownstreamSession(conn, &Bouncer{})
	ds.nick = "me"
	ds.network = newNetwork(NetworkConfig{}, history.NewMemoryStore(1))
	ds.network.state.Nick = "upstream-me"
	ds.caps = map[string]bool{irc.CapMessageTags: true}

	ds.send(irc.MustParse("@account=alice;label=req :alice!u@h PRIVMSG #test :hi"))
	ds.send(irc.MustParse(":alice!u@h AWAY :gone"))
	ds.send(irc.MustParse(":alice!u@h JOIN #test alice :Alice"))
	ds.send(irc.MustParse(":alice!u@h INVITE other #test"))
	ds.send(irc.MustParse(":alice!u@h INVITE upstream-me #test"))

	got := conn.String()
	if strings.Contains(got, "account=") || strings.Contains(got, "label=") || strings.Contains(got, " AWAY ") || strings.Contains(got, "INVITE other") {
		t.Fatalf("leaked capability-owned data: %q", got)
	}
	if !strings.Contains(got, " JOIN #test\r\n") || !strings.Contains(got, " INVITE upstream-me #test\r\n") {
		t.Fatalf("missing transformed messages: %q", got)
	}
}

func TestChannelStateAfterPartAndKick(t *testing.T) {
	n := newNetwork(NetworkConfig{Name: "test"}, history.NewMemoryStore(10))
	n.state.Nick = "me"
	for _, line := range []string{":me JOIN #a", ":me JOIN #b", ":srv 353 me = #a :me @friend", ":srv 353 me = #b :me @friend", ":srv 332 me #b :first topic", ":friend PART #a"} {
		n.handleUpstream(irc.MustParse(line))
	}
	if _, ok := n.state.Channels["#a"].Members["friend"]; ok {
		t.Fatal("departed member remains")
	}
	if cs := n.state.Channels["#b"]; cs.Members["friend"] != "@" || cs.Topic != "first topic" {
		t.Fatalf("unrelated state lost: %+v", cs)
	}
	n.handleUpstream(irc.MustParse(":op KICK #a me :bye"))
	n.handleUpstream(irc.MustParse(":me PART #b"))
	if len(n.state.Channels) != 0 {
		t.Fatal("stale memberships")
	}
}

func TestPasswordAndBackend(t *testing.T) {
	hash, err := bcrypt.GenerateFromPassword([]byte("secret"), bcrypt.MinCost)
	if err != nil {
		t.Fatal(err)
	}
	b := New(Config{Users: []UserConfig{{Name: "alice", Password: string(hash)}}})
	if !b.authenticate("alice", "secret") || b.authenticate("alice", string(hash)) || b.authenticate("bob", "secret") {
		t.Fatal("bcrypt authentication")
	}
	for _, backend := range []string{"sqlite", "typo"} {
		if New(Config{History: HistoryConfig{Backend: backend}}).initErr == nil {
			t.Fatal("invalid backend accepted", backend)
		}
	}
	user, netName, pass := parseBouncerPass("alice:secret/with:punctuation")
	if user != "alice" || netName != "" || pass != "secret/with:punctuation" {
		t.Fatal("credentials split incorrectly")
	}
}

func TestResumeConfirmedSession(t *testing.T) {
	config := Config{History: HistoryConfig{Backend: "sqlite", DSN: filepath.Join(t.TempDir(), "history.db")},
		Networks: []NetworkConfig{{Name: "net", Server: "localhost:6697", Nick: "me"}}}
	open := func() *Network {
		b := New(config)
		if b.initErr != nil {
			t.Fatal(b.initErr)
		}
		return b.networks["net"]
	}
	n := open()
	n.state.Nick = "me"
	for _, line := range []string{
		":other JOIN #unrelated", ":me JOIN #A", ":me JOIN #b", ":me JOIN #c",
		":other PART #a", ":op KICK #b me :bye", ":me PART #c", ":me NICK :again",
	} {
		n.handleUpstream(irc.MustParse(line))
	}
	if err := n.history.Close(); err != nil {
		t.Fatal(err)
	}
	n = open()
	if n.resume.Nick != "again" || !slices.Equal(n.resume.Channels, []string{"#a"}) || len(n.state.Channels) != 0 {
		t.Errorf("wrong restored session: %+v, live: %+v", n.resume, n.state)
	}
	if err := n.history.Close(); err != nil {
		t.Fatal(err)
	}
	config.Networks[0].Server = "elsewhere:6697"
	n = open()
	defer func() { _ = n.history.Close() }()
	if n.resume.Nick != "" || len(n.resume.Channels) != 0 {
		t.Fatal("restored a session for a different endpoint")
	}
}
