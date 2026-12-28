package history

import (
	"database/sql"
	"encoding/json"
	"errors"
	"strings"
)

// Session contains only confirmed IRC state, never credentials or channel keys.
// Empty Nick means use the configured nick.
type Session struct {
	Nick     string
	Channels []string
}

func (s Session) validate() error {
	if len(s.Nick) > 128 || strings.ContainsAny(s.Nick, " ,:!@\t\r\n\x00") {
		return errors.New("invalid saved nickname")
	}
	for _, ch := range s.Channels {
		if len(ch) < 2 || len(ch) > 200 || (ch[0] != '#' && ch[0] != '&') || strings.ContainsAny(ch, " ,\x07\t\r\n\x00") {
			return errors.New("invalid saved channel")
		}
	}
	return nil
}

// SaveSession replaces the nickname and memberships together. Changing the
// configured server or initial nickname starts a fresh session.
func (s *SQLiteStore) SaveSession(network, server, initialNick string, session Session) error {
	if err := session.validate(); err != nil {
		return err
	}
	channels, err := json.Marshal(session.Channels)
	if err != nil {
		return err
	}
	_, err = s.db.Exec(`INSERT OR REPLACE INTO irc_session
        (network,server,initial_nick,nick,channels) VALUES (?,?,?,?,?)`,
		network, server, initialNick, session.Nick, string(channels))
	return err
}

// LoadSession does not infer memberships from history. A channel can have
// history long after the user parted it or was kicked.
func (s *SQLiteStore) LoadSession(network, server, initialNick string) (Session, error) {
	var state Session
	var channels string
	err := s.db.QueryRow(`SELECT nick,channels FROM irc_session
        WHERE network=? AND server=? AND initial_nick=?`, network, server, initialNick).Scan(&state.Nick, &channels)
	if errors.Is(err, sql.ErrNoRows) {
		return Session{}, nil
	}
	if err != nil {
		return Session{}, err
	}
	if err := json.Unmarshal([]byte(channels), &state.Channels); err != nil {
		return Session{}, err
	}
	if err := state.validate(); err != nil {
		return Session{}, err
	}
	return state, nil
}
