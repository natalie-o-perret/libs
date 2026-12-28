// Package transport supplies the IRC commands with consistent TLS defaults.
package transport

import (
	"crypto/tls"
	"crypto/x509"
	"errors"
	"fmt"
	"net"
	"os"
)

// ClientTLS uses the system trust store unless a private CA bundle is supplied.
// tls.DialWithDialer derives the expected DNS name or IP from the dial address.
func ClientTLS(enabled bool, caFile string) (*tls.Config, error) {
	if !enabled {
		if caFile != "" {
			return nil, errors.New("a CA file requires TLS")
		}
		return nil, nil
	}
	cfg := &tls.Config{MinVersion: tls.VersionTLS12}
	if caFile != "" {
		pem, err := os.ReadFile(caFile)
		if err != nil {
			return nil, fmt.Errorf("read CA bundle: %w", err)
		}
		cfg.RootCAs = x509.NewCertPool()
		if !cfg.RootCAs.AppendCertsFromPEM(pem) {
			return nil, errors.New("no certificates in CA bundle")
		}
	}
	return cfg, nil
}

// Listener pairs each socket with the transport announced to IRC sessions.
type Listener struct {
	net.Listener
	Secure bool
}

// Listen binds every configured address before accepting connections.
// An omitted plaintext address never creates an extra socket.
func Listen(plain, secure string, cfg *tls.Config) ([]Listener, error) {
	if plain == "" && secure == "" {
		return nil, errors.New("no listener configured")
	}
	var listeners []Listener
	if secure != "" {
		if cfg == nil {
			return nil, errors.New("TLS listener requires TLS configuration")
		}
		ln, err := tls.Listen("tcp", secure, cfg)
		if err != nil {
			return nil, fmt.Errorf("TLS listen %s: %w", secure, err)
		}
		listeners = append(listeners, Listener{ln, true})
	}
	if plain != "" {
		ln, err := net.Listen("tcp", plain)
		if err != nil {
			for _, l := range listeners {
				_ = l.Close()
			}
			return nil, fmt.Errorf("listen %s: %w", plain, err)
		}
		listeners = append(listeners, Listener{ln, false})
	}
	return listeners, nil
}
