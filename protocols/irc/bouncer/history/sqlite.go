package history

import (
	"database/sql"
	"errors"
	"slices"
	"time"

	"github.com/natalie-o-perret/go-libs/protocols/irc/irc"
	_ "modernc.org/sqlite"
)

// SQLiteStore keeps a bounded backlog per network and target across restarts.
type SQLiteStore struct {
	db    *sql.DB
	limit int
}

// NewSQLiteStore opens a local database in a directory controlled by the bouncer user.
func NewSQLiteStore(dsn string, limit int) (*SQLiteStore, error) {
	if dsn == "" {
		return nil, errors.New("sqlite history requires a dsn")
	}
	if limit <= 0 {
		limit = defaultLimit
	}
	db, err := sql.Open("sqlite", dsn)
	if err != nil {
		return nil, err
	}
	db.SetMaxOpenConns(1)
	_, err = db.Exec(`CREATE TABLE IF NOT EXISTS irc_history (
 id INTEGER PRIMARY KEY, network TEXT NOT NULL, target TEXT NOT NULL,
 received INTEGER NOT NULL, line TEXT NOT NULL);
 CREATE TABLE IF NOT EXISTS irc_session (
 network TEXT PRIMARY KEY, server TEXT NOT NULL, initial_nick TEXT NOT NULL,
 nick TEXT NOT NULL, channels TEXT NOT NULL);
 CREATE INDEX IF NOT EXISTS irc_target ON irc_history(network,target,id);`)
	if err != nil {
		_ = db.Close()
		return nil, err
	}
	return &SQLiteStore{db: db, limit: limit}, nil
}

// Append inserts and trims atomically, even for messages with equal timestamps.
func (s *SQLiteStore) Append(network, target string, t time.Time, msg *irc.Message) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()
	_, err = tx.Exec("INSERT INTO irc_history(network,target,received,line) VALUES(?,?,?,?)", network, target, t.UnixNano(), msg.String())
	if err != nil {
		return err
	}
	_, err = tx.Exec(`DELETE FROM irc_history WHERE network=? AND target=? AND id<=(
 SELECT id FROM irc_history WHERE network=? AND target=? ORDER BY id DESC LIMIT 1 OFFSET ?)`, network, target, network, target, s.limit)
	if err != nil {
		return err
	}
	return tx.Commit()
}

// Query uses the same filters and order as the in-memory ring.
func (s *SQLiteStore) Query(network, target string, q Query) ([]*Entry, error) {
	rows, err := s.db.Query("SELECT received,line FROM irc_history WHERE network=? AND target=? ORDER BY id DESC LIMIT ?", network, target, s.limit)
	if err != nil {
		return nil, err
	}
	defer func() { _ = rows.Close() }()
	var entries []*Entry
	for rows.Next() {
		var ns int64
		var line string
		if err := rows.Scan(&ns, &line); err != nil {
			return nil, err
		}
		msg, err := irc.Parse(line)
		if err != nil {
			return nil, err
		}
		entries = append(entries, &Entry{Time: time.Unix(0, ns).UTC(), Msg: msg})
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	slices.Reverse(entries)
	return filter(entries, q), nil
}

func (s *SQLiteStore) Close() error { return s.db.Close() }

// PrivateTargets restores query names without treating old channels as joined.
func (s *SQLiteStore) PrivateTargets(network string) ([]string, error) {
	rows, err := s.db.Query(`SELECT DISTINCT target FROM irc_history
 WHERE network=? AND substr(target,1,1) NOT IN ('#','&') ORDER BY target`, network)
	if err != nil {
		return nil, err
	}
	defer func() { _ = rows.Close() }()
	var names []string
	for rows.Next() {
		var name string
		if err := rows.Scan(&name); err != nil {
			return nil, err
		}
		names = append(names, name)
	}
	return names, rows.Err()
}
