// Package bouncer implements a multi-upstream, multi-downstream IRC bouncer
// (similar in spirit to soju / ZNC).
//
// Architecture overview:
//
//   - A Bouncer listens for downstream IRC connections.
//   - Each downstream authenticates with "PASS user/network:password" or
//     "PASS user:password".
//   - Each Network maintains one persistent UpstreamConn (a *client.Client)
//     and fans incoming messages out to all attached DownstreamSessions.
//   - Messages from downstream are forwarded upstream after stripping
//     bouncer-specific tags.
//   - History is stored per-network per-target and replayed to newly
//     attaching downstreams.
package bouncer

import (
	"bufio"
	"crypto/rand"
	"crypto/subtle"
	"crypto/tls"
	"fmt"
	"log/slog"
	"maps"
	"net"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/natalie-o-perret/libs/go/protocols/irc/bouncer/history"
	goclient "github.com/natalie-o-perret/libs/go/protocols/irc/client"
	"github.com/natalie-o-perret/libs/go/protocols/irc/client/sasl"
	"github.com/natalie-o-perret/libs/go/protocols/irc/internal/transport"
	"github.com/natalie-o-perret/libs/go/protocols/irc/irc"
	"golang.org/x/crypto/bcrypt"
)

// ---------------------------------------------------------------------------
// Config
// ---------------------------------------------------------------------------

// UserConfig describes a bouncer user account.
type UserConfig struct {
	Name     string
	Password string // plain-text or bcrypt hash (prefix with "$2a$")
}

// NetworkConfig describes an upstream IRC network.
type NetworkConfig struct {
	Name        string
	Server      string
	TLS         bool
	TLSCAFile   string // Optional private trust bundle for upstream TLS.
	Nick        string
	User        string
	RealName    string
	Password    string
	SASLUser    string
	SASLPass    string
	Channels    []string
	AutoConnect bool
}

// HistoryConfig controls message history storage.
type HistoryConfig struct {
	// Backend: "memory" or "sqlite"
	Backend string
	DSN     string
	// Limit is the max messages per target.
	Limit int
}

const chatHistoryLimit = 50

// Config is the top-level bouncer configuration.
type Config struct {
	// Listen address for downstream clients.
	Listen string
	// TLSListen is the optional TLS listen address.
	TLSListen string
	// TLSConfig is required if TLSListen is set.
	TLSConfig *tls.Config
	// Users is the list of authenticated bouncer users.
	Users []UserConfig
	// Networks is the list of upstream networks.
	Networks []NetworkConfig
	// History controls message history.
	History HistoryConfig
}

// ---------------------------------------------------------------------------

// ChannelState tracks live channel state for replay.
type ChannelState struct {
	Topic   string
	TopicBy string
	TopicAt time.Time
	Members map[string]string // nick -> prefix
}

// NetworkState tracks the upstream session state.
type NetworkState struct {
	Nick     string
	Channels map[string]*ChannelState
	Queries  map[string]bool
}

// Network manages one upstream IRC connection.
type Network struct {
	cfg         NetworkConfig
	history     history.DeviceStore
	client      *goclient.Client
	upstreamTLS *tls.Config
	resume      history.Session // Updated by the serial upstream reader, independent of live members.
	start       sync.Once
	ready       chan struct{}
	online      bool
	state       *NetworkState

	delivery    sync.Mutex // serialises the initial replay with upstream events
	mu          sync.RWMutex
	downstreams []*DownstreamSession
}

func newNetwork(cfg NetworkConfig, hist history.DeviceStore) *Network {
	return &Network{
		cfg:     cfg,
		ready:   make(chan struct{}),
		history: hist,
		state:   &NetworkState{Channels: make(map[string]*ChannelState), Queries: make(map[string]bool)},
	}
}

// attach registers a downstream for fan-out.
func (n *Network) attach(ds *DownstreamSession) bool {
	n.mu.Lock()
	defer n.mu.Unlock()
	if ds.device.ID != "" {
		for _, other := range n.downstreams {
			if ds.device == other.device {
				return false
			}
		}
	}
	n.downstreams = append(n.downstreams, ds)
	return true
}

// detach removes a downstream.
func (n *Network) detach(ds *DownstreamSession) {
	n.mu.Lock()
	defer n.mu.Unlock()
	for i, d := range n.downstreams {
		if d == ds {
			n.downstreams = append(n.downstreams[:i], n.downstreams[i+1:]...)
			return
		}
	}
}

// fanOut sends msg to all attached downstreams.
func (n *Network) fanOut(msg *irc.Message, target string, position int64) {
	n.mu.RLock()
	dss := append([]*DownstreamSession(nil), n.downstreams...)
	n.mu.RUnlock()
	for _, ds := range dss {
		ds.send(msg)
		ds.delivered(target, position)
	}
}

// connect dials the upstream server and starts the feed loop.
func (n *Network) connect() { n.start.Do(n.startUpstream) }

func (n *Network) startUpstream() {
	nick := n.cfg.Nick
	if n.resume.Nick != "" {
		nick = n.resume.Nick
	}
	cfg := goclient.Config{
		Addr:               n.cfg.Server,
		Nick:               nick,
		User:               n.cfg.User,
		RealName:           n.cfg.RealName,
		Password:           n.cfg.Password,
		TLS:                n.upstreamTLS,
		AutoReconnect:      true,
		ReconnectDelay:     15 * time.Second,
		DisableDefaultCaps: true,
		RequestedCaps: []string{
			irc.CapServerTime, irc.CapMessageTags, irc.CapBatch, irc.CapChatHistory,
			irc.CapMultiPrefix, irc.CapAwayNotify, irc.CapExtendedJoin,
			irc.CapSetname, irc.CapInviteNotify,
		},
	}
	if n.cfg.SASLUser != "" {
		cfg.SASL = &sasl.Plain{Username: n.cfg.SASLUser, Password: n.cfg.SASLPass}
	}

	n.client = goclient.New(cfg)

	// Track upstream state and fan out to downstreams
	n.client.On("*", func(c *goclient.Client, msg *irc.Message) {
		n.handleUpstream(msg)
	})

	// Auto-join configured channels after 001
	n.client.On("001", func(c *goclient.Client, msg *irc.Message) {
		n.mu.Lock()
		if len(msg.Params) > 0 {
			n.state.Nick = msg.Params[0]
		}
		// Restore channels joined interactively as well as configured auto-joins.
		channels := slices.Clone(n.cfg.Channels)
		for _, name := range n.resume.Channels {
			if !slices.ContainsFunc(channels, func(ch string) bool { return strings.EqualFold(name, ch) }) {
				channels = append(channels, name)
			}
		}
		clear(n.state.Channels)
		if !n.online {
			n.online = true
			close(n.ready)
		}
		n.mu.Unlock()
		for _, ch := range channels {
			_ = c.Sendf(irc.JOIN, ch)
		}
	})

	go func() {
		for {
			if err := n.client.Connect(); err != nil {
				slog.Error("bouncer upstream disconnected", "network", n.cfg.Name, "err", err)
			}
			n.mu.Lock()
			if n.online {
				n.ready = make(chan struct{})
				n.online = false
			}
			n.mu.Unlock()
			time.Sleep(cfg.ReconnectDelay)
		}
	}()
}

func (n *Network) handleUpstream(msg *irc.Message) {
	n.delivery.Lock()
	defer n.delivery.Unlock()
	// Upstream capability state belongs to the bouncer connection. Downstream
	// clients negotiate independently with the bouncer.
	switch msg.Command {
	case irc.CAP, irc.PING, irc.PONG, irc.AUTHENTICATE, "001", "002", "003", "004", "375", "376", "422":
		return
	}
	// Only persist self events acknowledged by the upstream. A request to
	// JOIN does not grant access to either the channel or its history.
	changed := false
	switch msg.Command {
	case irc.JOIN:
		if len(msg.Params) > 0 && msg.Prefix != nil {
			ch := strings.ToLower(msg.Params[0])
			n.mu.Lock()
			if strings.EqualFold(msg.Prefix.Nick, n.state.Nick) {
				if !slices.Contains(n.resume.Channels, ch) {
					n.resume.Channels = append(n.resume.Channels, ch)
					changed = true
				}
			} else if n.state.Channels[ch] == nil {
				n.mu.Unlock()
				return
			}
			if _, ok := n.state.Channels[ch]; !ok {
				n.state.Channels[ch] = &ChannelState{Members: make(map[string]string)}
			}
			n.state.Channels[ch].Members[msg.Prefix.Nick] = ""
			n.mu.Unlock()
		}
	case irc.PART, irc.KICK:
		if msg.Prefix != nil && len(msg.Params) > 0 {
			nick := msg.Prefix.Nick
			if msg.Command == irc.KICK {
				nick = msg.Param(1)
			}
			channel := strings.ToLower(msg.Params[0])
			n.mu.Lock()
			if strings.EqualFold(nick, n.state.Nick) {
				delete(n.state.Channels, channel)
				if i := slices.Index(n.resume.Channels, channel); i >= 0 {
					n.resume.Channels = slices.Delete(n.resume.Channels, i, i+1)
					changed = true
				}
			} else if cs := n.state.Channels[channel]; cs != nil {
				delete(cs.Members, nick)
			}
			n.mu.Unlock()
		}
	case "353":
		if len(msg.Params) >= 4 {
			n.mu.Lock()
			if cs := n.state.Channels[strings.ToLower(msg.Params[2])]; cs != nil {
				for _, member := range strings.Fields(msg.Params[3]) {
					nick := strings.TrimLeft(member, "~&@%+")
					if nick != "" {
						cs.Members[nick] = strings.TrimSuffix(member, nick)
					}
				}
			}
			n.mu.Unlock()
		}
	case "332", irc.TOPIC:
		i := 0
		if msg.Command == "332" {
			i = 1
		}
		if len(msg.Params) > i+1 {
			n.mu.Lock()
			if cs := n.state.Channels[strings.ToLower(msg.Params[i])]; cs != nil {
				cs.Topic = msg.Params[i+1]
			}
			n.mu.Unlock()
		}
	case irc.QUIT:
		if msg.Prefix != nil {
			n.mu.Lock()
			for _, cs := range n.state.Channels {
				delete(cs.Members, msg.Prefix.Nick)
			}
			n.mu.Unlock()
		}
	case irc.NICK:
		if msg.Prefix != nil && len(msg.Params) > 0 {
			newNick := msg.Params[0]
			n.mu.Lock()
			for _, cs := range n.state.Channels {
				if prefix, ok := cs.Members[msg.Prefix.Nick]; ok {
					delete(cs.Members, msg.Prefix.Nick)
					cs.Members[newNick] = prefix
				}
			}
			if strings.EqualFold(n.state.Nick, msg.Prefix.Nick) {
				n.state.Nick = newNick
				n.resume.Nick = newNick
				changed = true
			}
			n.mu.Unlock()
		}
	}

	if store, ok := n.history.(*history.SQLiteStore); ok && changed {
		if err := store.SaveSession(n.cfg.Name, n.cfg.Server, n.cfg.Nick, n.resume); err != nil {
			slog.Error("save bouncer session", "network", n.cfg.Name, "err", err)
		}
	}

	// Store channel and private-message history.
	var recorded string
	var position int64
	if msg.Command == irc.PRIVMSG || msg.Command == irc.NOTICE {
		if len(msg.Params) >= 2 {
			target := strings.ToLower(msg.Params[0])
			store := strings.HasPrefix(target, "#") || strings.HasPrefix(target, "&")
			if !store && msg.Prefix != nil {
				n.mu.Lock()
				if strings.EqualFold(target, n.state.Nick) {
					target = strings.ToLower(msg.Prefix.Nick)
				} else if strings.EqualFold(msg.Prefix.Nick, n.state.Nick) {
					store = true
				}
				if target != "" {
					n.state.Queries[target] = true
					store = true
				}
				n.mu.Unlock()
			}
			if store {
				t := time.Now()
				if ts, ok := msg.Tags.Get("time"); ok {
					if pt, err := time.Parse(time.RFC3339, ts); err == nil {
						t = pt
					}
				}
				id, err := n.history.AppendIndexed(n.cfg.Name, target, t, msg)
				if err == nil {
					recorded, position = target, id
				} else {
					slog.Error("store history", "network", n.cfg.Name, "err", err)
				}
			}
		}
	}

	// Fan out to all downstreams -- add server-time if not present
	out := msg.Clone()
	if out.Tags == nil {
		out.Tags = make(irc.Tags)
	}
	if _, ok := out.Tags.Get("time"); !ok {
		out.Tags["time"] = time.Now().UTC().Format("2006-01-02T15:04:05.000Z")
	}
	n.fanOut(out, recorded, position)
	// An attach may precede the auto-JOIN replies. Replay a channel only once
	// the upstream has confirmed membership for the current identity.
	if msg.Command == irc.JOIN && msg.Prefix != nil && msg.Param(0) != "" {
		n.mu.RLock()
		self := strings.EqualFold(msg.Prefix.Nick, n.state.Nick)
		sessions := slices.Clone(n.downstreams)
		n.mu.RUnlock()
		if self {
			for _, ds := range sessions {
				if ds.automaticReplay() {
					ds.replayTarget(n, strings.ToLower(msg.Params[0]))
				}
			}
		}
	}
}

// ---------------------------------------------------------------------------
// DownstreamSession
// ---------------------------------------------------------------------------

// DownstreamSession is a client connected to the bouncer.
type DownstreamSession struct {
	conn       net.Conn
	writer     *bufio.Writer
	wmu        sync.Mutex
	bouncer    *Bouncer
	network    *Network
	nick       string
	user       string
	caps       map[string]bool
	capVersion int
	device     history.Device
}

func newDownstreamSession(conn net.Conn, b *Bouncer) *DownstreamSession {
	return &DownstreamSession{
		conn:    conn,
		writer:  bufio.NewWriterSize(conn, 4096),
		bouncer: b,
		caps:    make(map[string]bool),
	}
}

func (ds *DownstreamSession) send(msg *irc.Message) {
	ds.wmu.Lock()
	defer ds.wmu.Unlock()
	if msg.Command == irc.TAGMSG && !ds.caps[irc.CapMessageTags] {
		return
	}
	requiredCap := ""
	switch msg.Command {
	case irc.ACCOUNT:
		requiredCap = irc.CapAccountNotify
	case irc.AWAY:
		requiredCap = irc.CapAwayNotify
	case irc.BATCH:
		requiredCap = irc.CapBatch
	case irc.CHGHOST:
		requiredCap = irc.CapChghost
	case irc.SETNAME:
		requiredCap = irc.CapSetname
	}
	if requiredCap != "" && !ds.caps[requiredCap] {
		return
	}
	if msg.Command == irc.INVITE && len(msg.Params) > 0 && !ds.caps[irc.CapInviteNotify] {
		nick := ds.nick
		if ds.network != nil {
			ds.network.mu.RLock()
			if ds.network.state.Nick != "" {
				nick = ds.network.state.Nick
			}
			ds.network.mu.RUnlock()
		}
		if !strings.EqualFold(msg.Params[0], nick) {
			return
		}
	}
	out := msg
	if len(msg.Tags) > 0 {
		out = msg.Clone()
		for tag := range out.Tags {
			cap := irc.CapMessageTags
			switch tag {
			case "time":
				cap = irc.CapServerTime
			case "batch":
				cap = irc.CapBatch
			case "account":
				cap = irc.CapAccountTag
			case "label":
				cap = irc.CapLabeledResponse
			case "draft/chathistory-end":
				cap = irc.CapChatHistory
			}
			if !ds.caps[cap] {
				delete(out.Tags, tag)
			}
		}
	}
	if out.Command == irc.JOIN && len(out.Params) > 1 && !ds.caps[irc.CapExtendedJoin] {
		out = out.Clone()
		out.Params = out.Params[:1]
	}
	line := out.String() + "\r\n"
	_ = ds.conn.SetWriteDeadline(time.Now().Add(10 * time.Second))
	if _, err := ds.writer.WriteString(line); err != nil || ds.writer.Flush() != nil {
		_ = ds.conn.Close()
	}
}

func (ds *DownstreamSession) sendNumeric(n irc.Numeric, params ...string) {
	nick := ds.nick
	if nick == "" {
		nick = "*"
	}
	ds.send(&irc.Message{
		Prefix:  &irc.Prefix{Nick: "bouncer"},
		Command: n.String(),
		Params:  append([]string{nick}, params...),
	})
}

func (ds *DownstreamSession) run() {
	defer func() {
		if ds.network != nil {
			ds.network.detach(ds)
		}
		_ = ds.conn.Close()
	}()

	_ = ds.conn.SetReadDeadline(time.Now().Add(45 * time.Second))
	scanner := bufio.NewScanner(ds.conn)
	scanner.Buffer(make([]byte, 16384), 16384)

	// Registration phase
	var passUser, passNetwork, passPass string
	var nick, user string
	var registered bool
	caps := make(map[string]bool)
	capDone := true

	for scanner.Scan() {
		line := scanner.Text()
		if irc.InputTooLong(line) {
			ds.sendNumeric(irc.ERR_INPUTTOOLONG, "Input line was too long")
			continue
		}
		msg, err := irc.Parse(line)
		if err != nil {
			continue
		}

		switch msg.Command {
		case irc.CAP:
			ds.handleCAP(msg, caps, &capDone)
		case irc.PASS:
			if len(msg.Params) > 0 {
				// Format: user/network:password or user:password
				passUser, passNetwork, passPass = parseBouncerPass(msg.Params[0])
			}
		case irc.NICK:
			if len(msg.Params) > 0 {
				nick = msg.Params[0]
			}
		case irc.USER:
			if len(msg.Params) >= 4 {
				user = msg.Params[0]
			}
		}

		if !registered && nick != "" && user != "" && capDone {
			// Authenticate
			if !ds.bouncer.authenticate(passUser, passPass) {
				ds.send(&irc.Message{
					Command: irc.ERROR,
					Params:  []string{"Access denied: invalid credentials"},
				})
				return
			}

			// Find network
			netName := passNetwork
			n, ok := ds.bouncer.getNetwork(passUser, netName)
			if !ok {
				ds.send(&irc.Message{
					Command: irc.ERROR,
					Params:  []string{"No such network: " + netName},
				})
				return
			}

			n.connect()
			n.mu.RLock()
			ready := n.ready
			n.mu.RUnlock()
			select {
			case <-ready:
			case <-time.After(30 * time.Second):
				ds.send(&irc.Message{Command: irc.ERROR, Params: []string{"Upstream unavailable"}})
				return
			}
			n.delivery.Lock()
			n.mu.RLock()
			nick = n.state.Nick
			n.mu.RUnlock()
			netName = n.cfg.Name
			ds.nick = nick
			ds.user = user
			ds.caps = caps
			if !ds.identify(n, passUser, user) || !n.attach(ds) {
				n.delivery.Unlock()
				ds.send(&irc.Message{Command: irc.ERROR, Params: []string{"Invalid, active or unavailable device"}})
				return
			}
			ds.network = n

			registered = true

			// Send welcome
			serverName := "bouncer." + netName + ".local"
			ds.send(&irc.Message{
				Prefix:  &irc.Prefix{Nick: serverName},
				Command: "001",
				Params:  []string{nick, "Welcome to the bouncer, " + nick + "!"},
			})
			ds.send(&irc.Message{
				Prefix:  &irc.Prefix{Nick: serverName},
				Command: "002",
				Params:  []string{nick, "Your host is go-irc bouncer"},
			})
			ds.sendNumeric(irc.RPL_ISUPPORT, "CHATHISTORY=50", "MSGREFTYPES=timestamp,msgid", "are supported by this server")
			ds.send(&irc.Message{
				Prefix:  &irc.Prefix{Nick: serverName},
				Command: "376",
				Params:  []string{nick, "End of /MOTD command."},
			})

			// Replay channel state + recent history
			ds.replayState(n)
			n.delivery.Unlock()

			break
		}
		if registered {
			break
		}
	}

	if !registered {
		return
	}

	_ = ds.conn.SetReadDeadline(time.Time{})
	// Proxy loop: forward downstream messages to upstream

	for scanner.Scan() {
		line := scanner.Text()
		if irc.InputTooLong(line) {
			ds.sendNumeric(irc.ERR_INPUTTOOLONG, "Input line was too long")
			continue
		}
		msg, err := irc.Parse(line)
		if err != nil {
			continue
		}
		if msg.Command == irc.CAP {
			done := true
			updated := maps.Clone(ds.caps)
			ds.handleCAP(msg, updated, &done)
			ds.wmu.Lock()
			ds.caps = updated
			ds.wmu.Unlock()
			continue
		}
		switch msg.Command {
		case irc.QUIT, "DETACH":
			// Detach only this device. The upstream session must survive.
			return
		case irc.PING:
			ds.send(&irc.Message{Command: irc.PONG, Params: msg.Params})
			continue
		case irc.PONG, irc.USER, irc.PASS, irc.AUTHENTICATE:
			continue
		}
		if msg.Command == irc.CHATHISTORY {
			ds.handleChatHistory(msg)
			continue
		}
		if ds.network != nil && ds.network.client != nil {
			ds.network.mu.RLock()
			online := ds.network.online
			ds.network.mu.RUnlock()
			if !online {
				ds.send(&irc.Message{Command: irc.NOTICE, Params: []string{ds.nick, "Upstream offline, message not sent"}})
				continue
			}
			// Parse returned a private message. Sanitise it in place before
			// passing ownership to the upstream client.
			msg.Prefix = nil
			if !ds.caps[irc.CapMessageTags] {
				msg.Tags = nil
			} else {
				for tag := range msg.Tags {
					if !strings.HasPrefix(tag, "+") {
						delete(msg.Tags, tag)
					}
				}
			}
			if err := ds.network.client.Send(msg); err != nil {
				ds.send(&irc.Message{Command: irc.NOTICE, Params: []string{ds.nick, "Upstream write failed"}})
			}
		}
	}
}

func (ds *DownstreamSession) handleCAP(msg *irc.Message, caps map[string]bool, done *bool) {
	if len(msg.Params) < 1 {
		ds.sendNumeric(irc.ERR_INVALIDCAPCMD, "*", "Invalid CAP command")
		return
	}
	subCmd := strings.ToUpper(msg.Params[0])
	arg := ""
	if len(msg.Params) >= 2 {
		arg = msg.Params[1]
	}

	supportedCaps := []string{
		irc.CapServerTime, irc.CapMessageTags, irc.CapBatch, irc.CapChatHistory,
		irc.CapMultiPrefix, irc.CapAwayNotify, irc.CapExtendedJoin,
		irc.CapSetname, irc.CapCapNotify, irc.CapInviteNotify,
	}

	nick := ds.nick
	if nick == "" {
		nick = "*"
	}

	switch subCmd {
	case irc.CapLS:
		*done = false
		if version, err := strconv.Atoi(arg); err == nil && version >= 302 {
			ds.capVersion = version
			caps[irc.CapCapNotify] = true
		}
		ds.send(&irc.Message{
			Prefix:  &irc.Prefix{Nick: "bouncer"},
			Command: irc.CAP,
			Params:  []string{nick, irc.CapLS, strings.Join(supportedCaps, " ")},
		})

	case irc.CapREQ:
		*done = false
		arg = strings.TrimPrefix(arg, ":")
		for _, requested := range strings.Fields(arg) {
			name := strings.TrimPrefix(requested, "-")
			if !slices.Contains(supportedCaps, name) {
				ds.send(&irc.Message{
					Prefix:  &irc.Prefix{Nick: "bouncer"},
					Command: irc.CAP,
					Params:  []string{nick, irc.CapNAK, arg},
				})
				return
			}
		}
		for _, requested := range strings.Fields(arg) {
			name := strings.TrimPrefix(requested, "-")
			if strings.HasPrefix(requested, "-") && (name != irc.CapCapNotify || ds.capVersion < 302) {
				delete(caps, name)
			} else if !strings.HasPrefix(requested, "-") {
				caps[name] = true
			}
		}
		ds.send(&irc.Message{
			Prefix:  &irc.Prefix{Nick: "bouncer"},
			Command: irc.CAP,
			Params:  []string{nick, irc.CapACK, arg},
		})

	case irc.CapLIST:
		var enabled []string
		for name := range caps {
			if caps[name] {
				enabled = append(enabled, name)
			}
		}
		slices.Sort(enabled)
		ds.send(&irc.Message{
			Prefix:  &irc.Prefix{Nick: "bouncer"},
			Command: irc.CAP,
			Params:  []string{nick, irc.CapLIST, strings.Join(enabled, " ")},
		})

	case irc.CapEND:
		*done = true

	default:
		ds.sendNumeric(irc.ERR_INVALIDCAPCMD, subCmd, "Invalid CAP command")
	}
}

func (ds *DownstreamSession) handleChatHistory(msg *irc.Message) {
	if !ds.caps[irc.CapChatHistory] {
		ds.sendNumeric(irc.ERR_UNKNOWNCOMMAND, irc.CHATHISTORY, "Unknown command")
		return
	}
	subcommand := strings.ToUpper(msg.Param(0))
	if subcommand == "TARGETS" {
		ds.handleChatHistoryTargets(msg)
		return
	}
	expected := 4
	if subcommand == "BETWEEN" {
		expected = 5
	}
	if len(msg.Params) != expected {
		ds.sendChatHistoryFail("INVALID_PARAMS", msg.Param(0), "Invalid parameters")
		return
	}

	target := strings.ToLower(msg.Params[1])
	limit, err := strconv.Atoi(msg.Params[len(msg.Params)-1])
	if err != nil || limit <= 0 {
		ds.sendChatHistoryFail("INVALID_PARAMS", msg.Params[0], "Invalid limit")
		return
	}
	if limit > chatHistoryLimit {
		limit = chatHistoryLimit
	}
	if ds.network == nil {
		ds.sendChatHistoryFail("INVALID_TARGET", msg.Params[0], "Messages could not be retrieved")
		return
	}
	ds.network.mu.RLock()
	_, channelOK := ds.network.state.Channels[target]
	queryOK := ds.network.state.Queries[target]
	ds.network.mu.RUnlock()
	if !channelOK && !queryOK {
		ds.sendChatHistoryFail("INVALID_TARGET", msg.Params[0], "Messages could not be retrieved")
		return
	}

	stored, err := ds.network.history.Query(ds.network.cfg.Name, target, history.Query{Limit: int(^uint(0) >> 1)})
	if err != nil {
		ds.sendChatHistoryFail("MESSAGE_ERROR", msg.Params[0], "Messages could not be retrieved")
		return
	}
	entries := make([]irc.ChatHistoryEntry, len(stored))
	for i, entry := range stored {
		entries[i] = irc.ChatHistoryEntry{Time: entry.Time, Msg: entry.Msg}
	}
	entries, complete, err := irc.SelectChatHistory(entries, subcommand, msg.Params[2:len(msg.Params)-1], limit)
	if err != nil {
		code := "INVALID_PARAMS"
		if strings.Contains(err.Error(), "unsupported") {
			code = "INVALID_MSGREFTYPE"
		}
		ds.sendChatHistoryFail(code, msg.Params[0], err.Error())
		return
	}
	ds.sendHistory(target, entries, complete)
}

func (ds *DownstreamSession) handleChatHistoryTargets(msg *irc.Message) {
	if len(msg.Params) != 4 || ds.network == nil {
		ds.sendChatHistoryFail("INVALID_PARAMS", msg.Param(0), "Invalid parameters")
		return
	}
	first, err := time.Parse(irc.ServerTimeLayout, strings.TrimPrefix(msg.Params[1], "timestamp="))
	if err != nil || !strings.HasPrefix(msg.Params[1], "timestamp=") {
		ds.sendChatHistoryFail("INVALID_PARAMS", msg.Params[0], "Invalid timestamp")
		return
	}
	second, err := time.Parse(irc.ServerTimeLayout, strings.TrimPrefix(msg.Params[2], "timestamp="))
	if err != nil || !strings.HasPrefix(msg.Params[2], "timestamp=") {
		ds.sendChatHistoryFail("INVALID_PARAMS", msg.Params[0], "Invalid timestamp")
		return
	}
	limit, err := strconv.Atoi(msg.Params[3])
	if err != nil || limit <= 0 {
		ds.sendChatHistoryFail("INVALID_PARAMS", msg.Params[0], "Invalid limit")
		return
	}
	if first.After(second) {
		first, second = second, first
	}
	ds.network.mu.RLock()
	var names []string
	for name := range ds.network.state.Channels {
		names = append(names, name)
	}
	for name := range ds.network.state.Queries {
		names = append(names, name)
	}
	ds.network.mu.RUnlock()
	var targets []irc.ChatHistoryEntry
	for _, name := range names {
		entries, err := ds.network.history.Query(ds.network.cfg.Name, name, history.Query{Limit: 1})
		if err != nil || len(entries) == 0 {
			continue
		}
		latest := entries[0]
		if latest.Time.After(first) && latest.Time.Before(second) {
			targets = append(targets, irc.ChatHistoryEntry{
				Time: latest.Time,
				Msg:  &irc.Message{Command: irc.CHATHISTORY, Params: []string{"TARGETS", name, latest.Time.UTC().Format(irc.ServerTimeLayout)}},
			})
		}
	}
	slices.SortFunc(targets, func(a, b irc.ChatHistoryEntry) int { return b.Time.Compare(a.Time) })
	complete := len(targets) <= limit
	if len(targets) > limit {
		targets = targets[:limit]
	}
	ds.sendHistoryBatch("draft/chathistory-targets", "", targets, complete)
}

func (ds *DownstreamSession) sendChatHistoryFail(code, context, text string) {
	ds.send(&irc.Message{
		Prefix:  &irc.Prefix{Nick: "bouncer"},
		Command: irc.FAIL,
		Params:  []string{irc.CHATHISTORY, code, context, text},
	})
}

func (ds *DownstreamSession) sendHistory(target string, entries []irc.ChatHistoryEntry, complete bool) {
	ds.sendHistoryBatch("chathistory", target, entries, complete)
}

func (ds *DownstreamSession) sendHistoryBatch(batchType, target string, entries []irc.ChatHistoryEntry, complete bool) {
	batchID := ""
	ds.wmu.Lock()
	batch := ds.caps[irc.CapBatch]
	ds.wmu.Unlock()
	if batch {
		batchID = rand.Text()
		tags := irc.Tags{}
		if complete {
			tags["draft/chathistory-end"] = ""
		}
		params := []string{"+" + batchID, batchType}
		if target != "" {
			params = append(params, target)
		}
		ds.send(&irc.Message{
			Tags:    tags,
			Prefix:  &irc.Prefix{Nick: "bouncer"},
			Command: irc.BATCH,
			Params:  params,
		})
	}
	for _, entry := range entries {
		msg := entry.Msg.Clone()
		if msg.Tags == nil {
			msg.Tags = make(irc.Tags)
		}
		msg.Tags["time"] = entry.Time.UTC().Format(irc.ServerTimeLayout)
		if batchID != "" {
			msg.Tags["batch"] = batchID
		}
		ds.send(msg)
	}
	if batchID != "" {
		ds.send(&irc.Message{
			Prefix:  &irc.Prefix{Nick: "bouncer"},
			Command: irc.BATCH,
			Params:  []string{"-" + batchID},
		})
	}
}

func (ds *DownstreamSession) replayState(n *Network) {
	n.mu.RLock()
	queries := slices.Sorted(maps.Keys(n.state.Queries))
	channels := make(map[string]*ChannelState, len(n.state.Channels))
	for k, v := range n.state.Channels {
		snapshot := *v
		snapshot.Members = maps.Clone(v.Members)
		channels[k] = &snapshot
	}
	n.mu.RUnlock()

	for chanName, cs := range channels {
		// Fake JOIN
		ds.send(&irc.Message{
			Prefix:  &irc.Prefix{Nick: ds.nick, User: ds.user, Host: "bouncer"},
			Command: irc.JOIN,
			Params:  []string{chanName},
		})

		// Topic
		if cs.Topic != "" {
			ds.sendNumeric(irc.RPL_TOPIC, chanName, cs.Topic)
		} else {
			ds.sendNumeric(irc.RPL_NOTOPIC, chanName, "No topic is set")
		}

		// Names
		var names []string
		for nick, prefix := range cs.Members {
			names = append(names, prefix+nick)
		}
		slices.Sort(names)
		if len(names) > 0 {
			ds.sendNumeric(irc.RPL_NAMREPLY, "=", chanName, strings.Join(names, " "))
		}
		ds.sendNumeric(irc.RPL_ENDOFNAMES, chanName, "End of /NAMES list")

		if ds.automaticReplay() {
			ds.replayTarget(n, chanName)
		}
	}
	if ds.automaticReplay() {
		for _, name := range queries {
			ds.replayTarget(n, name)
		}
	}
}

func (ds *DownstreamSession) replayTarget(n *Network, target string) {
	stored, position, err := ds.backlog(n, target)
	if err != nil {
		slog.Error("replay history", "network", n.cfg.Name, "err", err)
		if ds.device.ID != "" {
			_ = ds.conn.Close()
		}
		return
	}
	entries := make([]irc.ChatHistoryEntry, len(stored))
	for i, entry := range stored {
		entries[i] = irc.ChatHistoryEntry{Time: entry.Time, Msg: entry.Msg}
	}
	if len(entries) > 0 || ds.device.ID == "" {
		ds.sendHistory(target, entries, true)
		ds.delivered(target, position)
	}
}

// ---------------------------------------------------------------------------
// Bouncer
// ---------------------------------------------------------------------------

// Bouncer is the top-level IRC bouncer.
type Bouncer struct {
	cfg      Config
	networks map[string]*Network // name -> Network
	mu       sync.RWMutex
	log      *slog.Logger
	initErr  error
}

// New creates a new Bouncer.
func New(cfg Config) *Bouncer {
	b := &Bouncer{
		cfg:      cfg,
		networks: make(map[string]*Network),
		log:      slog.Default(),
	}

	var hist history.DeviceStore
	switch cfg.History.Backend {
	case "", "memory":
		hist = history.NewMemoryStore(cfg.History.Limit)
	case "sqlite":
		hist, b.initErr = history.NewSQLiteStore(cfg.History.DSN, cfg.History.Limit)
	default:
		b.initErr = fmt.Errorf("unknown history backend %q", cfg.History.Backend)
	}
	if b.initErr != nil {
		return b
	}

	for _, ncfg := range cfg.Networks {
		n := newNetwork(ncfg, hist)
		tlsCfg, err := transport.ClientTLS(ncfg.TLS, ncfg.TLSCAFile)
		if err != nil {
			_ = hist.Close()
			b.initErr = fmt.Errorf("upstream %s: %w", ncfg.Name, err)
			return b
		}
		n.upstreamTLS = tlsCfg
		if store, ok := hist.(*history.SQLiteStore); ok {
			n.resume, err = store.LoadSession(ncfg.Name, ncfg.Server, ncfg.Nick)
			if err != nil {
				b.initErr = fmt.Errorf("restore network %s: %w", ncfg.Name, err)
				_ = store.Close()
				return b
			}
			targets, err := store.PrivateTargets(ncfg.Name)
			if err != nil {
				b.initErr = err
				_ = store.Close()
				return b
			}
			for _, target := range targets {
				n.state.Queries[target] = true
			}
		}
		b.networks[strings.ToLower(ncfg.Name)] = n
	}
	for _, n := range b.networks {
		if n.cfg.AutoConnect {
			n.connect()
		}
	}
	return b
}

// ListenAndServe starts the bouncer listeners.
func (b *Bouncer) ListenAndServe() error {
	if b.initErr != nil {
		return b.initErr
	}
	if b.cfg.TLSListen != "" && b.cfg.TLSConfig == nil {
		return fmt.Errorf("TLS listener requires TLS configuration")
	}
	listeners, err := transport.Listen(b.cfg.Listen, b.cfg.TLSListen, b.cfg.TLSConfig)
	if err != nil {
		return err
	}
	errCh := make(chan error, len(listeners))
	for _, ln := range listeners {
		defer func() { _ = ln.Close() }()

		b.log.Info("listening", "addr", ln.Addr(), "tls", ln.Secure)
		go func() { errCh <- b.acceptLoop(ln.Listener) }()
	}
	return <-errCh
}

func (b *Bouncer) acceptLoop(ln net.Listener) error {
	defer func() { _ = ln.Close() }()
	for {
		conn, err := ln.Accept()
		if err != nil {
			return err
		}
		ds := newDownstreamSession(conn, b)
		go ds.run()
	}
}

// authenticate checks a user's password.
func (b *Bouncer) authenticate(username, password string) bool {
	for _, u := range b.cfg.Users {
		if !strings.EqualFold(u.Name, username) {
			continue
		}
		if username == "" || password == "" {
			return false
		}
		if strings.HasPrefix(u.Password, "$2") {
			return len(password) <= 72 && bcrypt.CompareHashAndPassword([]byte(u.Password), []byte(password)) == nil
		}
		return subtle.ConstantTimeCompare([]byte(u.Password), []byte(password)) == 1
	}
	return false
}

// getNetwork returns the network for a user (or default first network).
func (b *Bouncer) getNetwork(user, netName string) (*Network, bool) {
	b.mu.RLock()
	defer b.mu.RUnlock()
	if netName != "" {
		n, ok := b.networks[strings.ToLower(netName)]
		return n, ok
	}
	// return first network
	if len(b.cfg.Networks) > 0 {
		n, ok := b.networks[strings.ToLower(b.cfg.Networks[0].Name)]
		return n, ok
	}
	return nil, false
}

// parseBouncerPass parses "user/network:password" or "user:password".
func parseBouncerPass(pass string) (user, network, password string) {
	identity, password, _ := strings.Cut(pass, ":")
	user, network, _ = strings.Cut(identity, "/")
	return
}
