package main

import (
	"bufio"
	"bytes"
	"crypto/tls"
	"crypto/x509"
	"io"
	"net"
	"net/http/httptest"
	"net/textproto"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/BurntSushi/toml"
	external "github.com/jlaffaye/ftp"
	"github.com/natalie-o-perret/libs/go/protocols/ftp/client"
	"github.com/natalie-o-perret/libs/go/protocols/ftp/client/ftps"
	"github.com/natalie-o-perret/libs/go/protocols/ftp/config"
	"github.com/natalie-o-perret/libs/go/protocols/ftp/ftp"
	"github.com/natalie-o-perret/libs/go/protocols/ftp/server"
	"github.com/natalie-o-perret/libs/go/protocols/ftp/server/auth"
	"github.com/natalie-o-perret/libs/go/protocols/ftp/server/fs"
)

func loopback() net.Listener { return must(net.Listen("tcp", "127.0.0.1:0")) }
func dial(addr string) net.Conn {
	c := must(net.DialTimeout("tcp", addr, 5*time.Second))
	check(c.SetDeadline(time.Now().Add(60 * time.Second)))
	return c
}

func ftpCases() {
	const line = "226 Closing data connection\r\n"
	compare("35", "Parse one FTP completion reply", "net/textproto", func() string {
		reply := must(ftp.NewReplyScanner(strings.NewReader(line)).Read())
		if reply.Code != 226 {
			panic(reply)
		}
		return reply.Lines[0]
	}, func() string {
		r := textproto.NewReader(bufio.NewReader(strings.NewReader(line)))
		_, msg, err := r.ReadResponse(226)
		check(err)
		return msg
	})
	if enabled("36") {
		ftpTransfer(false)
	}
	if enabled("37") {
		ftpTransfer(true)
	}
	if enabled("38") {
		ftpDispatch()
	}
	users := auth.NewStatic()
	users.Add("bench", "local")
	m := map[string]string{"bench": "local"}
	var mu sync.RWMutex
	compare("39", "Authenticate one mixed-case static username", "Go locked map", func() string {
		return must(users.Authenticate("Bench", "local")).Name
	}, func() string {
		mu.RLock()
		defer mu.RUnlock()
		user := strings.ToLower("Bench")
		if m[user] != "local" {
			panic("login failed")
		}
		return user
	})
	const cfg = "root='.'\n[server]\nlisten='127.0.0.1:2121'\n[[users]]\nname='bench'\npassword='local'\n"
	compare("40", "Decode ftpd TOML with one user and defaults", "BurntSushi/toml", func() *config.File {
		f := config.Default()
		check(config.Load(strings.NewReader(cfg), f))
		return f
	}, func() *config.File {
		f := config.Default()
		must(toml.NewDecoder(strings.NewReader(cfg)).Decode(f))
		return f
	})
}

func ftpTransfer(secure bool) {
	dir := must(os.MkdirTemp("", "ftp"))
	defer os.RemoveAll(dir)
	check(os.WriteFile(filepath.Join(dir, "blob"), bytes.Repeat([]byte{123}, 4096), 0600))
	listener := loopback()
	defer listener.Close()
	cfg := server.Config{Filesystem: fs.NewOS(dir)}
	var opts []external.DialOption
	addr := listener.Addr().String()
	cc := client.Config{Addr: addr, User: "anonymous", Password: "bench", ReadTimeout: time.Second * 5}
	if secure {
		cert := httptest.NewTLSServer(nil)
		defer cert.Close()
		roots := x509.NewCertPool()
		roots.AddCert(cert.Certificate())
		cfg.TLS = &tls.Config{Certificates: cert.TLS.Certificates, MinVersion: tls.VersionTLS12}
		listener = tls.NewListener(listener, cfg.TLS)
		cc.TLSConfig = &tls.Config{RootCAs: roots, ServerName: "127.0.0.1", MinVersion: tls.VersionTLS12}
		opts = append(opts, external.DialWithTLS(cc.TLSConfig))
	}
	srv := must(server.New(cfg))
	go func() { check(srv.Serve(listener)) }()
	var c *client.Client
	if secure {
		c = must(ftps.Connect(ftps.Config{Config: cc, ProtectDataChannel: true}))
	} else {
		c = must(client.New(cc))
		check(c.Login(cc.User, cc.Password, ""))
	}
	defer c.Close()
	check(c.Type("I"))
	other := must(external.Dial(addr, opts...))
	defer other.Quit()
	check(other.Login(cc.User, cc.Password))
	id, what := "36", "FTP RETR 4 KiB over loopback"
	if secure {
		id, what = "37", "Implicit FTPS RETR 4 KiB with PROT P"
	}
	compare(id, what, "jlaffaye/ftp", func() []byte {
		r, finish, err := c.Retr("blob")
		check(err)
		buf := must(io.ReadAll(r))
		check(r.Close())
		if reply := must(finish()); reply.Code != 226 {
			panic(reply)
		}
		return buf
	}, func() []byte {
		r := must(other.Retr("blob"))
		buf := must(io.ReadAll(r))
		check(r.Close())
		return buf
	})
}

// Compare the command dispatch of a running server against a dedicated
// textproto loop for this command. Both clients use the same TCP path.
func ftpDispatch() {
	listener := loopback()
	defer listener.Close()
	root := must(os.MkdirTemp("", "noop"))
	defer os.RemoveAll(root)
	srv := must(server.New(server.Config{Filesystem: fs.NewOS(root)}))
	go func() { check(srv.Serve(listener)) }()
	native := loopback()
	defer native.Close()
	go func() {
		c := textproto.NewConn(must(native.Accept()))
		defer c.Close()
		check(c.PrintfLine("220 Ready"))
		for {
			command, err := c.ReadLine()
			if err != nil {
				return
			}
			if !strings.EqualFold(command, "NOOP") {
				panic(command)
			}
			check(c.PrintfLine("200 NOOP ok"))
		}
	}()
	left := textproto.NewConn(dial(listener.Addr().String()))
	defer left.Close()
	right := textproto.NewConn(dial(native.Addr().String()))
	defer right.Close()
	roundTrip := func(c *textproto.Conn) func() string {
		_, _, err := c.ReadResponse(220)
		check(err)
		return func() string { check(c.PrintfLine("NOOP")); _, msg, err := c.ReadResponse(200); check(err); return msg }
	}
	compare("38", "Dispatch NOOP and read reply over loopback", "net/textproto NOOP loop", roundTrip(left), roundTrip(right))
}
