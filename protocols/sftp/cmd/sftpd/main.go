// Command sftpd serves a single configured account on an SSH subsystem.
// Set SFTP_USER and SFTP_PASSWORD. The listener defaults to loopback.
// Supply a dedicated file root and a host private key outside that root.
package main

import (
	"crypto/sha256"
	"crypto/subtle"
	"errors"
	"flag"
	"io"
	"log"
	"net"
	"os"
	"strings"

	"github.com/natalie-o-perret/go-libs/protocols/sftp/server"
	"github.com/natalie-o-perret/go-libs/protocols/sftp/server/backend/osfs"
	"golang.org/x/crypto/ssh"
)

func serverConfig(user, password string) (*ssh.ServerConfig, error) {
	if strings.TrimSpace(user) == "" || password == "" {
		return nil, errors.New("set SFTP_USER and SFTP_PASSWORD")
	}
	expected := sha256.Sum256([]byte(password))
	return &ssh.ServerConfig{
		PasswordCallback: func(conn ssh.ConnMetadata, pass []byte) (*ssh.Permissions, error) {
			digest := sha256.Sum256(pass)
			if subtle.ConstantTimeCompare(digest[:], expected[:]) == 1 && conn.User() == user {
				return &ssh.Permissions{}, nil
			}
			return nil, errors.New("authentication failed")
		},
	}, nil
}

func main() {
	addr := flag.String("addr", "127.0.0.1:2022", "listen address")
	root := flag.String("root", "", "dedicated filesystem root (required)")
	hostKey := flag.String("hostkey", "", "path to host private key (required)")
	flag.Parse()

	srvCfg, err := serverConfig(os.Getenv("SFTP_USER"), os.Getenv("SFTP_PASSWORD"))
	if err != nil {
		log.Fatal(err)
	}
	if *root == "" {
		log.Fatal("-root is required")
	}
	info, err := os.Stat(*root)
	if err != nil || !info.IsDir() {
		log.Fatal("-root must be an existing directory")
	}
	if *hostKey == "" {
		log.Fatal("-hostkey is required")
	}
	keyBytes, err := os.ReadFile(*hostKey)
	if err != nil {
		log.Fatalf("read host key: %v", err)
	}
	signer, err := ssh.ParsePrivateKey(keyBytes)
	if err != nil {
		log.Fatalf("parse host key: %v", err)
	}

	srvCfg.AddHostKey(signer)

	listener, err := net.Listen("tcp", *addr)
	if err != nil {
		log.Fatalf("listen: %v", err)
	}
	log.Printf("sftpd listening on %s, root %s", listener.Addr(), *root)
	for {
		conn, err := listener.Accept()
		if err != nil {
			log.Printf("accept: %v", err)
			continue
		}
		go handle(conn, srvCfg, *root)
	}
}

func handle(conn net.Conn, cfg *ssh.ServerConfig, root string) {
	defer func() { _ = conn.Close() }()
	sconn, chans, reqs, err := ssh.NewServerConn(conn, cfg)
	if err != nil {
		log.Printf("handshake: %v", err)
		return
	}
	defer func() { _ = sconn.Close() }()
	go ssh.DiscardRequests(reqs)
	for ch := range chans {
		if ch.ChannelType() != "session" {
			_ = ch.Reject(ssh.UnknownChannelType, "unknown channel type")
			continue
		}
		ch, requests, err := ch.Accept()
		if err != nil {
			log.Printf("accept channel: %v", err)
			continue
		}
		go handleSession(ch, requests, root)
	}
}

func handleSession(ch ssh.Channel, requests <-chan *ssh.Request, root string) {
	defer func() { _ = ch.Close() }()
	for req := range requests {
		switch req.Type {
		case "subsystem":
			var payload struct {
				Name string
			}
			if err := ssh.Unmarshal(req.Payload, &payload); err != nil {
				_ = req.Reply(false, nil)
				continue
			}
			if payload.Name != "sftp" {
				_ = req.Reply(false, nil)
				continue
			}
			_ = req.Reply(true, nil)
			srv := server.New(osfs.New(root))
			if err := srv.Serve(ch); err != nil && !errors.Is(err, io.EOF) {
				log.Printf("sftp serve: %v", err)
			}
			return
		default:
			_ = req.Reply(false, nil)
		}
	}
}
