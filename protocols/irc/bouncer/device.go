package bouncer

import (
	"log/slog"
	"strings"

	"github.com/natalie-o-perret/go-libs/protocols/irc/bouncer/history"
	"github.com/natalie-o-perret/go-libs/protocols/irc/internal/device"
	"github.com/natalie-o-perret/go-libs/protocols/irc/irc"
)

// Called after PASS validation with the delivery lock held. Resolve the
// canonical account even if the client changed spelling or its nickname.
func (ds *DownstreamSession) identify(n *Network, username, user string) bool {
	id, err := device.Parse(user)
	if err != nil {
		return false
	}
	if id == "" {
		return true
	}
	for _, cfg := range ds.bouncer.cfg.Users {
		if strings.EqualFold(username, cfg.Name) {
			ds.device = history.Device{Network: n.cfg.Name, Account: cfg.Name, ID: id}
			return n.history.Register(ds.device) == nil
		}
	}
	return false
}

func (ds *DownstreamSession) automaticReplay() bool {
	ds.wmu.Lock()
	defer ds.wmu.Unlock()
	return ds.device.ID != "" || !ds.caps[irc.CapChatHistory]
}

// The network delivery lock orders live writes with replay. A failed
// bufio.Writer keeps its first error. Never advance past such a write.
func (ds *DownstreamSession) delivered(target string, id int64) {
	if ds.device.ID == "" || id == 0 {
		return
	}
	ds.wmu.Lock()
	err := ds.writer.Flush()
	ds.wmu.Unlock()
	if err != nil {
		return
	}
	if err := ds.network.history.Advance(ds.device, target, id); err != nil {
		slog.Error("save bouncer device position", "network", ds.device.Network, "err", err)
		_ = ds.conn.Close()
	}
}

func (ds *DownstreamSession) backlog(n *Network, target string) ([]*history.Entry, int64, error) {
	if ds.device.ID != "" {
		return n.history.Unread(ds.device, target, chatHistoryLimit)
	}
	entries, err := n.history.Query(n.cfg.Name, target, history.Query{Limit: chatHistoryLimit})
	return entries, 0, err
}
