package client

import (
	"context"
	"crypto/tls"
	"errors"
	"fmt"
	"io"
	"net"
	"strconv"

	"github.com/natalie-o-perret/go-libs/protocols/ftp/ftp"
)

// DataChannel describes a passive-mode data channel returned by the
// server. The caller dials addr and performs the transfer; once the
// transfer is complete the caller must invoke the returned Done
// function so the server's final 226 reply is consumed on the
// control channel.
type DataChannel struct {
	Addr string
	Done func() (ftp.Reply, error)
}

// openDataPassive negotiates a port on the control connection peer.
func (c *Client) openDataPassive() (*DataChannel, error) {
	port, err := c.Epsv()
	if err != nil {
		return nil, err
	}
	host, _, err := net.SplitHostPort(c.ctrl.RemoteAddr().String())
	if err != nil {
		return nil, err
	}
	addr := net.JoinHostPort(host, strconv.Itoa(port))
	dc := &DataChannel{Addr: addr}
	dc.Done = func() (ftp.Reply, error) {
		reply, err := c.readReply()
		if err != nil {
			return ftp.Reply{}, err
		}
		if !reply.Positive() {
			return reply, reply
		}
		return reply, nil
	}
	return dc, nil
}

// A passive server may wait for accept before sending its preliminary reply.
// Connect first, then request the transfer. TLS starts after the reply.
func (c *Client) transfer(cmd, path string) (net.Conn, func() (ftp.Reply, error), error) {
	dc, err := c.openDataPassive()
	if err != nil {
		return nil, nil, err
	}
	conn, err := net.DialTimeout("tcp", dc.Addr, c.cfg.DialTimeout)
	if err != nil {
		return nil, nil, fmt.Errorf("ftp: dial data: %w", err)
	}
	reply, err := c.Do(cmd, path)
	if err == nil && reply.Code != 125 && reply.Code != ftp.CodeDataOpen {
		err = reply
	}
	if err != nil {
		_ = conn.Close()
		return nil, nil, err
	}
	if c.dataTLS {
		secure := tls.Client(conn, c.cfg.TLSConfig)
		ctx, cancel := context.WithTimeout(context.Background(), c.cfg.DialTimeout)
		defer cancel()
		if err := secure.HandshakeContext(ctx); err != nil {
			_ = conn.Close()
			// The pending completion reply makes this control session unusable.
			_ = c.Close()
			return nil, nil, fmt.Errorf("ftp: data TLS: %w", err)
		}
		conn = secure
	}
	return conn, dc.Done, nil
}

// Retr issues RETR for path, opens a data channel, and returns a
// Reader that reads the file's bytes followed by EOF when the
// transfer is complete. The caller must close the underlying data
// connection and then call Done to drain the final 226.
func (c *Client) Retr(path string) (rc io.ReadCloser, done func() (ftp.Reply, error), err error) {
	return c.transfer(ftp.CmdRETR, path)
}

// Stor issues STOR for path, opens a data channel, and returns a
// Writer that the caller can push file bytes to. After the caller
// closes the writer, Done must be invoked to drain the final 226.
func (c *Client) Stor(path string) (wc io.WriteCloser, done func() (ftp.Reply, error), err error) {
	return c.transfer(ftp.CmdSTOR, path)
}

// List issues LIST for path (or the current directory if path is
// empty) and returns the raw directory listing bytes. Use
// ParseList from a separate sub-package to interpret the result.
func (c *Client) List(path string) ([]byte, error) {
	conn, done, err := c.transfer(ftp.CmdLIST, path)
	if err != nil {
		return nil, err
	}
	buf, readErr := io.ReadAll(conn)
	closeErr := conn.Close()
	_, finishErr := done()
	if err := errors.Join(readErr, closeErr, finishErr); err != nil {
		return nil, err
	}
	return buf, nil
}
