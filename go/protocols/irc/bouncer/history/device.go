package history

import (
	"errors"
	"time"

	"github.com/natalie-o-perret/libs/go/protocols/irc/irc"
)

// Device identifies a replay position owner. Account must come from the
// authenticated configuration, not the IRC username or current nickname.
type Device struct {
	Network, Account, ID string
}

// DeviceStore extends Store without changing the existing query API. Delivery
// positions are ordered by arrival, even when timestamps or messages repeat.
type DeviceStore interface {
	Store
	Register(Device) error
	AppendIndexed(network, target string, t time.Time, msg *irc.Message) (int64, error)
	Unread(Device, string, int) ([]*Entry, int64, error)
	Advance(Device, string, int64) error
}

const deviceLimit = 64

var (
	errDeviceLimit   = errors.New("device limit reached")
	errDeviceMissing = errors.New("device not registered")
)

func (m *MemoryStore) Register(d Device) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if _, ok := m.devices[d]; ok {
		return nil
	}
	count := 0
	for other := range m.devices {
		if other.Network == d.Network && other.Account == d.Account {
			count++
		}
	}
	if count >= deviceLimit {
		return errDeviceLimit
	}
	m.devices[d] = make(map[string]int64)
	return nil
}

func (m *MemoryStore) Unread(d Device, target string, limit int) ([]*Entry, int64, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	cursors, ok := m.devices[d]
	if !ok {
		return nil, 0, errDeviceMissing
	}
	k := m.key(d.Network, target)
	last := m.latest[k]
	cursor := cursors[target]
	if last <= cursor || limit <= 0 {
		return nil, 0, nil
	}
	// The ring handles retention and wraparound. Copy only the suffix
	// requested by this device, even when the backlog is much longer.
	n := min(int64(limit), last-cursor)
	return m.buffers[k].Last(int(n)), last, nil
}

func (m *MemoryStore) Advance(d Device, target string, id int64) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.devices[d] == nil {
		return errDeviceMissing
	}
	m.devices[d][target] = max(m.devices[d][target], id)
	return nil
}

// Register atomically caps persistent device slots per account and network.
// A previously registered device can always reconnect at the limit.
func (s *SQLiteStore) Register(d Device) error {
	result, err := s.db.Exec(`INSERT INTO irc_devices(network,account,device)
        SELECT ?,?,? WHERE EXISTS (
            SELECT 1 FROM irc_devices WHERE network=? AND account=? AND device=?
        ) OR (SELECT COUNT(*) FROM irc_devices WHERE network=? AND account=?) < ?
        ON CONFLICT(network,account,device) DO UPDATE SET device=excluded.device`,
		d.Network, d.Account, d.ID, d.Network, d.Account, d.ID, d.Network, d.Account, deviceLimit)
	if err != nil {
		return err
	}
	n, err := result.RowsAffected()
	if err == nil && n == 0 {
		return errDeviceLimit
	}
	return err
}

func (s *SQLiteStore) Unread(d Device, target string, limit int) ([]*Entry, int64, error) {
	var after int64
	err := s.db.QueryRow(`SELECT COALESCE(c.position,0) FROM irc_devices d
        LEFT JOIN irc_cursors c ON c.owner=d.id AND c.target=?
        WHERE d.network=? AND d.account=? AND d.device=?`, target, d.Network, d.Account, d.ID).Scan(&after)
	if err != nil {
		return nil, 0, err
	}
	return s.load(d.Network, target, after, max(0, min(s.limit, limit)))
}

func (s *SQLiteStore) Advance(d Device, target string, id int64) error {
	res, err := s.db.Exec(`INSERT INTO irc_cursors(owner,target,position)
        SELECT id,?,? FROM irc_devices WHERE network=? AND account=? AND device=?
        ON CONFLICT(owner,target) DO UPDATE SET position=MAX(position,excluded.position)`,
		target, id, d.Network, d.Account, d.ID)
	if err != nil {
		return err
	}
	n, err := res.RowsAffected()
	if err == nil && n == 0 {
		return errDeviceMissing
	}
	return err
}
