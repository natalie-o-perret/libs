// Command ircb is an IRC bouncer.
//
// Usage:
//
//	ircb [-config path/to/config.toml]
package main

import (
	"crypto/tls"
	"flag"
	"fmt"
	"log/slog"
	"os"

	bouncerpkg "github.com/natalie-o-perret/go-libs/protocols/irc/bouncer"
	"github.com/natalie-o-perret/go-libs/protocols/irc/config"
)

// Build-time variables injected by goreleaser / go build -ldflags.
var (
	version = "dev"
	commit  = "none"
	date    = "unknown"
)

func main() {
	cfgPath := flag.String("config", "ircb.toml", "Path to TOML config file")
	showVer := flag.Bool("version", false, "Print version and exit")
	flag.Parse()

	if *showVer {
		fmt.Printf("ircb %s (%s) built %s\n", version, commit, date)
		return
	}

	cfg, err := config.Load(*cfgPath)
	if err != nil {
		fmt.Fprintf(os.Stderr, "ircb: %v\n", err)
		os.Exit(1)
	}
	if cfg.Bouncer == nil {
		fmt.Fprintln(os.Stderr, "ircb: [bouncer] section missing from config")
		os.Exit(1)
	}

	bc := cfg.Bouncer

	users := make([]bouncerpkg.UserConfig, len(bc.Users))
	for i, u := range bc.Users {
		users[i] = bouncerpkg.UserConfig{Name: u.Name, Password: u.Password}
	}

	networks := make([]bouncerpkg.NetworkConfig, len(bc.Networks))
	for i, n := range bc.Networks {
		networks[i] = bouncerpkg.NetworkConfig{
			Name:        n.Name,
			Server:      n.Server,
			TLS:         n.TLS,
			TLSCAFile:   n.TLSCAFile,
			Nick:        n.Nick,
			User:        n.User,
			RealName:    n.RealName,
			Password:    n.Password,
			SASLUser:    n.SASLUser,
			SASLPass:    n.SASLPass,
			Channels:    n.Channels,
			AutoConnect: n.AutoConnect,
		}
	}

	var tlsConfig *tls.Config
	if bc.TLSListen != "" {
		cert, err := tls.LoadX509KeyPair(bc.TLSCert, bc.TLSKey)
		if err != nil {
			fmt.Fprintln(os.Stderr, "ircb: TLS certificate:", err)
			os.Exit(1)
		}
		tlsConfig = &tls.Config{Certificates: []tls.Certificate{cert}, MinVersion: tls.VersionTLS12}
	}
	b := bouncerpkg.New(bouncerpkg.Config{
		Listen: bc.Listen, TLSListen: bc.TLSListen, TLSConfig: tlsConfig,
		Users:    users,
		Networks: networks,
		History: bouncerpkg.HistoryConfig{
			Backend: bc.History.Backend,
			Limit:   bc.History.Limit, DSN: bc.History.DSN,
		},
	})

	slog.Info("starting ircb bouncer", "version", version, "listen", bc.Listen)
	if err := b.ListenAndServe(); err != nil {
		fmt.Fprintf(os.Stderr, "ircb: %v\n", err)
		os.Exit(1)
	}
}
