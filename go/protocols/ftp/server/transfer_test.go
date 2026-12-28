package server_test

import (
	"context"
	"crypto/tls"
	"crypto/x509"
	"io"
	"net"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/natalie-o-perret/libs/go/protocols/ftp/client"
	"github.com/natalie-o-perret/libs/go/protocols/ftp/client/ftps"
	"github.com/natalie-o-perret/libs/go/protocols/ftp/server"
	"github.com/natalie-o-perret/libs/go/protocols/ftp/server/auth"
	"github.com/natalie-o-perret/libs/go/protocols/ftp/server/fs"
)

func check(t *testing.T, err error) {
	t.Helper()
	if err != nil {
		t.Fatal(err)
	}
}

// Exercise the public client, with a fresh control session per operation.
func TestFTP(t *testing.T) {
	for _, mode := range []string{"plain", "implicit", "explicit"} {
		t.Run(mode, func(t *testing.T) { exerciseTransfers(t, mode) })
	}
}

func exerciseTransfers(t *testing.T, mode string) {
	secure := mode != "plain"
	for _, op := range []string{"RETR", "STOR", "LIST", "empty file", "empty directory"} {
		t.Run(op, func(t *testing.T) {
			dir := t.TempDir()
			const content = "hello"
			check(t, os.WriteFile(filepath.Join(dir, "one.txt"), []byte(content), 0o600))
			users := auth.NewStatic()
			users.Add("local", "probe")
			ln, err := net.Listen("tcp", "127.0.0.1:0")
			check(t, err)
			defer func() { _ = ln.Close() }()
			var serverTLS, clientTLS *tls.Config
			if secure {
				fixture := httptest.NewTLSServer(nil)
				defer fixture.Close()
				roots := x509.NewCertPool()
				roots.AddCert(fixture.Certificate())
				clientTLS = &tls.Config{RootCAs: roots, MinVersion: tls.VersionTLS12}
				serverTLS = &tls.Config{Certificates: fixture.TLS.Certificates, MinVersion: tls.VersionTLS12}
				if mode == "implicit" {
					ln = tls.NewListener(ln, serverTLS)
				}
			}
			srv, err := server.New(server.Config{TLS: serverTLS, ExplicitTLS: mode == "explicit", Authenticator: users, Filesystem: fs.NewOS(dir), Listen: ln.Addr().String(), ReadTimeout: 4 * time.Second})
			check(t, err)
			stopped := make(chan error, 1)
			go func() { stopped <- srv.Serve(ln) }()
			defer func() {
				ctx, cancel := context.WithTimeout(context.Background(), time.Second)
				defer cancel()
				_ = ln.Close()
				check(t, <-stopped)
				check(t, srv.Shutdown(ctx))
			}()
			cfg := client.Config{Addr: ln.Addr().String(), ReadTimeout: 4 * time.Second, TLSConfig: clientTLS, DisableEPSV: op == "STOR"}
			var c *client.Client
			if secure {
				c, err = ftps.Connect(ftps.Config{Config: cfg, Explicit: mode == "explicit", ProtectDataChannel: true})
			} else {
				c, err = client.New(cfg)
			}
			check(t, err)
			defer func() { _ = c.Close() }()
			if !secure && c.Prot("P") == nil {
				t.Fatal("PROT P allowed without TLS")
			}
			check(t, c.Login("local", "probe", ""))
			check(t, c.Type("I"))
			switch op {
			case "RETR":
				r, finish, err := c.Retr("one.txt")
				check(t, err)
				if _, isTLS := r.(*tls.Conn); isTLS != secure {
					t.Fatalf("unexpected data transport %T", r)
				}
				got, readErr := io.ReadAll(r)
				check(t, r.Close())
				check(t, readErr)
				reply, err := finish()
				check(t, err)
				if string(got) != content || reply.Code != 226 {
					t.Errorf("got %q and reply %d", got, reply.Code)
				}
			case "STOR":
				w, finish, err := c.Stor("new.txt")
				check(t, err)
				_, writeErr := io.WriteString(w, content)
				check(t, w.Close())
				check(t, writeErr)
				reply, err := finish()
				check(t, err)
				got, err := os.ReadFile(filepath.Join(dir, "new.txt"))
				check(t, err)
				if string(got) != content || reply.Code != 226 {
					t.Errorf("got %q and reply %d", got, reply.Code)
				}
			case "empty file":
				check(t, os.WriteFile(filepath.Join(dir, "empty"), nil, 0o600))
				r, finish, err := c.Retr("empty")
				check(t, err)
				got, err := io.ReadAll(r)
				check(t, err)
				check(t, r.Close())
				_, err = finish()
				check(t, err)
				if len(got) != 0 {
					t.Errorf("unexpected bytes: %q", got)
				}
			case "empty directory":
				check(t, os.Remove(filepath.Join(dir, "one.txt")))
				got, err := c.List("")
				check(t, err)
				if len(got) != 0 {
					t.Errorf("unexpected listing: %q", got)
				}
			case "LIST":
				lst, err := c.List("")
				check(t, err)
				if !strings.Contains(string(lst), "one.txt") {
					t.Errorf("listing omits one.txt, got %q", lst)
				}
			}
		})
	}
}
