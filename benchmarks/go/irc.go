package main

import (
	"bufio"
	"fmt"
	"io"
	"net"
	"net/textproto"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/BurntSushi/toml"
	external "github.com/emersion/go-sasl"
	"github.com/ergochat/irc-go/ircmsg"
	"github.com/natalie-o-perret/libs/go/protocols/irc/bouncer/history"
	"github.com/natalie-o-perret/libs/go/protocols/irc/client"
	"github.com/natalie-o-perret/libs/go/protocols/irc/client/dcc"
	"github.com/natalie-o-perret/libs/go/protocols/irc/client/sasl"
	"github.com/natalie-o-perret/libs/go/protocols/irc/client/xdcc"
	"github.com/natalie-o-perret/libs/go/protocols/irc/config"
	"github.com/natalie-o-perret/libs/go/protocols/irc/irc"
	"github.com/natalie-o-perret/libs/go/protocols/irc/server/mode"
)

func ircCases() {
	const line = "@account=alice;label=task42 :alice!user@host PRIVMSG #chat :hello world"
	type parsed struct {
		source, command, account, label string
		args                            []string
	}
	compare("41", "Parse a tagged PRIVMSG with prefix", "ergochat/ircmsg", func() parsed {
		m := must(irc.Parse(line))
		account, _ := m.Tags.Get("account")
		label, _ := m.Tags.Get("label")
		return parsed{m.Prefix.String(), m.Command, account, label, m.Params}
	}, func() parsed {
		m := must(ircmsg.ParseLine(line))
		_, account := m.GetTag("account")
		_, label := m.GetTag("label")
		return parsed{m.Source, m.Command, account, label, m.Params}
	})
	if enabled("42") {
		ircClient()
	}
	compare("43", "Construct one SASL PLAIN response", "go-sasl", func() []byte {
		data, done, err := (&sasl.Plain{Username: "nick", Password: "local"}).Next(nil)
		check(err)
		if !done {
			panic("not complete")
		}
		return data
	}, func() []byte {
		mechanism, data, err := external.NewPlainClient("", "nick", "local").Start()
		check(err)
		if mechanism != "PLAIN" {
			panic(mechanism)
		}
		return data
	})
	const request = "archive.tar 127.0.0.1 0 12345 123"
	compare("44", "Parse passive DCC SEND with IPv4 and token", "strings.Fields + strconv", func() *dcc.SendRequest {
		return must(dcc.ParseSendRequest(request))
	}, func() *dcc.SendRequest {
		fields := strings.Fields(request)
		return &dcc.SendRequest{Filename: fields[0], IP: net.ParseIP(fields[1]), Port: uint16(must(strconv.ParseUint(fields[2], 10, 16))), Size: must(strconv.ParseInt(fields[3], 10, 64)), Token: uint32(must(strconv.ParseUint(fields[4], 10, 32))), Passive: len(fields) == 5}
	})
	const notice = "#37  12x  [12.5M]  archive.tar"
	compare("45", "Parse one iroffer XDCC pack notice in MiB", "strings.Fields + strconv", func() *xdcc.Pack {
		return xdcc.ParseListNotice(notice)
	}, func() *xdcc.Pack {
		fields := strings.Fields(notice)
		return &xdcc.Pack{Number: must(strconv.Atoi(strings.TrimPrefix(fields[0], "#"))), Gets: must(strconv.Atoi(strings.TrimSuffix(fields[1], "x"))), Size: int64(must(strconv.ParseFloat(strings.Trim(fields[2], "[]M"), 64)) * (1 << 20)), Filename: strings.Join(fields[3:], " ")}
	})
	const flags = "+imnt-m"
	compare("46", "Apply channel mode flags and return active set", "Go rune map", func() map[rune]bool {
		state := mode.New()
		state.Apply(irc.ParseModeString(flags, nil), mode.ChannelValidator{})
		out := map[rune]bool{}
		for _, k := range "imnt" {
			if state.Has(k) {
				out[k] = true
			}
		}
		return out
	}, func() map[rune]bool {
		state := map[rune]bool{}
		adding := true
		for _, k := range flags {
			switch k {
			case '+':
				adding = true
			case '-':
				adding = false
			default:
				if adding {
					state[k] = true
				} else {
					delete(state, k)
				}
			}
		}
		return state
	})
	if enabled("47") {
		forwarding()
	}
	if enabled("48") {
		replay()
	}
	if enabled("49") {
		dir := must(os.MkdirTemp("", "irc"))
		defer os.RemoveAll(dir)
		path := filepath.Join(dir, "ircd.toml")
		check(os.WriteFile(path, []byte("[server]\nname='irc.local'\nnetwork='local'\nlisten='127.0.0.1:0'\nping_interval='90s'\nping_timeout='30s'\n"), 0600))
		compare("49", "Read ircd TOML file with explicit server values", "BurntSushi/toml", func() *config.Config {
			return must(config.Load(path))
		}, func() *config.Config {
			var cfg config.Config
			must(toml.Decode(string(must(os.ReadFile(path))), &cfg))
			return &cfg
		})
	}
}

func replay() {
	const target = "#chat"
	d := history.Device{Network: "local", Account: "bench", ID: "laptop"}
	db := history.NewMemoryStore(500)
	defer db.Close()
	check(db.Register(d))
	entries := make([]*history.Entry, 500)
	for i := range entries {
		msg := irc.MustParse("PRIVMSG #chat :line " + strconv.Itoa(i))
		stamp := time.Unix(int64(i), 0)
		entries[i] = &history.Entry{Time: stamp, Msg: msg}
		check(db.Append(d.Network, target, stamp, msg))
	}
	check(db.Advance(d, target, 492))
	type snapshot struct {
		entries []*history.Entry
		last    int64
	}
	var mu sync.Mutex
	cursors := map[history.Device]map[string]int64{d: {target: 492}}
	compare("48", "Read 8 unread messages from 500 for one device", "Go locked slice + cursor", func() snapshot {
		pending, id, err := db.Unread(d, target, 50)
		check(err)
		return snapshot{pending, id}
	}, func() snapshot {
		mu.Lock()
		defer mu.Unlock()
		last := int64(len(entries))
		start := max(last-50, cursors[d][target])
		return snapshot{slices.Clone(entries[start:]), last}
	})
}

// Use bounded local TCP connections. Complete the IRC capability exchange
// before measuring a steady stream of messages.
func welcome(ln net.Listener) *textproto.Conn {
	tcp := ln.(*net.TCPListener)
	check(tcp.SetDeadline(time.Now().Add(10 * time.Second)))
	conn := must(ln.Accept())
	check(conn.SetDeadline(time.Now().Add(60 * time.Second)))
	peer := textproto.NewConn(conn)
	for {
		line := must(peer.ReadLine())
		if strings.HasPrefix(line, "CAP LS") {
			check(peer.PrintfLine(":local CAP * LS :"))
		}
		if line == "CAP END" {
			break
		}
	}
	check(peer.PrintfLine(":local 001 bench :welcome"))
	return peer
}

func ircClient() {
	listener := loopback()
	defer listener.Close()
	c := client.New(client.Config{Addr: listener.Addr().String(), Nick: "bench"})
	ready := make(chan struct{})
	c.On("001", func(_ *client.Client, _ *irc.Message) { close(ready) })
	go func() { _ = c.Connect() }()
	peer := welcome(listener)
	defer peer.Close()
	select {
	case <-ready:
	case <-time.After(5 * time.Second):
		panic("no IRC welcome")
	}
	native := textproto.NewConn(dial(listener.Addr().String()))
	defer native.Close()
	remote := textproto.NewConn(must(listener.Accept()))
	defer remote.Close()
	compare("42", "Send and read a PRIVMSG over loopback", "net/textproto", func() string {
		check(c.Sendf("PRIVMSG", "#chat", "hello world"))
		return must(peer.ReadLine())
	}, func() string {
		check(native.PrintfLine("PRIVMSG %s :%s", "#chat", "hello world"))
		return must(remote.ReadLine())
	})
}

// Both daemons announce their ephemeral listener on stderr.
func serve(cmd *exec.Cmd, pattern string) (string, func()) {
	stderr := must(cmd.StderrPipe())
	check(cmd.Start())
	stop := func() { _ = cmd.Process.Kill(); _ = cmd.Wait() }
	ready := make(chan string, 1)
	re := regexp.MustCompile(pattern)
	go func() {
		defer close(ready)
		scanner := bufio.NewScanner(stderr)
		for scanner.Scan() {
			if m := re.FindStringSubmatch(scanner.Text()); len(m) == 2 {
				ready <- m[1]
				_, _ = io.Copy(io.Discard, stderr)
				return
			}
		}
	}()
	select {
	case addr := <-ready:
		if addr != "" {
			return addr, stop
		}
	case <-time.After(12 * time.Second):
	}
	stop()
	panic(cmd.Path + " failed to start")
}

func forwarding() {
	upstream := loopback()
	defer upstream.Close()
	dir := must(os.MkdirTemp("", "ircb"))
	defer os.RemoveAll(dir)
	path := filepath.Join(dir, "ircb.toml")
	cfg := fmt.Sprintf(`[bouncer]
listen = "127.0.0.1:0"
[[bouncer.user]]
name = "bench"
password = "local"
[[bouncer.network]]
name = "test"
server = "%s"
nick = "bench"
`, upstream.Addr())
	check(os.WriteFile(path, []byte(cfg), 0600))
	addr, stop := serve(exec.Command(tool("ircb"), "-config", path), `addr=(127\.0\.0\.1:[0-9]+)`)
	defer stop()
	down := textproto.NewConn(dial(addr))
	defer down.Close()
	check(down.PrintfLine("PASS bench/test:local"))
	check(down.PrintfLine("NICK bench"))
	check(down.PrintfLine("USER bench 0 * :bench"))
	peer := welcome(upstream)
	defer peer.Close()
	for {
		line := must(down.ReadLine())
		if strings.Contains(line, " 001 ") {
			break
		}
	}
	// The reference forwards the same untagged traffic over two loopback
	// connections. It implements no history, accounts or IRC state.
	relay := loopback()
	defer relay.Close()
	from := textproto.NewConn(dial(relay.Addr().String()))
	defer from.Close()
	in := must(relay.Accept())
	defer in.Close()
	out := dial(upstream.Addr().String())
	defer out.Close()
	to := textproto.NewConn(must(upstream.Accept()))
	defer to.Close()
	go func() { _, _ = io.Copy(out, in) }()
	send := func(sender, receiver *textproto.Conn) func() string {
		return func() string {
			check(sender.PrintfLine("PRIVMSG #chat :hello world"))
			return must(receiver.ReadLine())
		}
	}
	compare("47", "Forward one untagged PRIVMSG over two TCP hops", "Go io.Copy relay", send(down, peer), send(from, to))
}
