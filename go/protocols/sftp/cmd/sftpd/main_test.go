package main

import (
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"net"
	"strings"
	"testing"
	"time"

	"github.com/natalie-o-perret/libs/go/protocols/sftp/client"
	"golang.org/x/crypto/ssh"
)

type identity struct {
	ssh.ConnMetadata
	name string
}

func (id identity) User() string { return id.name }

func TestExplicitAccount(t *testing.T) {
	for _, tc := range []struct{ name, pass string }{{"", "value"}, {" ", "value"}, {"alice", ""}} {
		if _, err := serverConfig(tc.name, tc.pass); err == nil {
			t.Fatal("empty credential accepted")
		}
	}
	password := strings.Repeat("é", 36) // 72 bytes in UTF-8
	if cfg, err := serverConfig("alice", password+"x"); cfg != nil || err == nil || strings.Contains(err.Error(), password) {
		t.Fatal("expected a safe configuration error for a 73-byte password")
	}
	cfg, err := serverConfig("alice", password)
	if err != nil {
		t.Fatal(err)
	}
	if perms, err := cfg.PasswordCallback(identity{name: "alice"}, []byte(password)); err != nil || perms == nil {
		t.Fatal("login failed with a 72-byte password")
	}
	for _, tc := range []struct{ name, pass string }{
		{"alice", "demo"},
		{"bob", password},
		{"alice", password + "x"},
	} {
		perms, err := cfg.PasswordCallback(identity{name: tc.name}, []byte(tc.pass))
		if perms != nil || err == nil || err.Error() != "authentication failed" {
			t.Errorf("expected a generic login failure for %q", tc.name)
		}
	}
}

func TestSSHSubsystem(t *testing.T) {
	root := t.TempDir()
	cfg, err := serverConfig("alice", "local-test")
	if err != nil {
		t.Fatal(err)
	}
	_, priv, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	hostKey, err := ssh.NewSignerFromKey(priv)
	if err != nil {
		t.Fatal(err)
	}
	cfg.AddHostKey(hostKey)
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = ln.Close() }()
	done := make(chan struct{})
	go func() {
		defer close(done)
		conn, err := ln.Accept()
		if err == nil {
			_ = conn.SetDeadline(time.Now().Add(10 * time.Second))
			handle(conn, cfg, root)
		}
	}()
	conn, err := ssh.Dial("tcp", ln.Addr().String(), &ssh.ClientConfig{
		User:            "alice",
		Auth:            []ssh.AuthMethod{ssh.Password("local-test")},
		HostKeyCallback: ssh.FixedHostKey(hostKey.PublicKey()),
		Timeout:         5 * time.Second,
	})
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = conn.Close() }()
	ch, requests, err := conn.OpenChannel("session", nil)
	if err != nil {
		t.Fatal(err)
	}
	go ssh.DiscardRequests(requests)
	for _, name := range []string{"unknown", "sftp"} {
		ok, err := ch.SendRequest("subsystem", true, ssh.Marshal(struct{ Name string }{name}))
		if err != nil || ok != (name == "sftp") {
			t.Fatalf("subsystem %q: ok=%v err=%v", name, ok, err)
		}
	}
	c, err := client.New(ch)
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	f, err := c.Create(ctx, "/one.txt")
	if err != nil {
		t.Fatal(err)
	}
	if _, err = f.Write([]byte("hello")); err != nil {
		t.Fatal(err)
	}
	if err = f.Close(); err != nil {
		t.Fatal(err)
	}
	if err = c.Rename(ctx, "/one.txt", "/two.txt"); err != nil {
		t.Fatal(err)
	}
	entries, err := c.ReadDir(ctx, "/")
	if err != nil || len(entries) != 1 || entries[0].Name != "two.txt" || entries[0].Attr.Mtime.IsZero() {
		t.Fatalf("entries=%v err=%v", entries, err)
	}
	_ = c.Close()
	_ = conn.Close()
	select {
	case <-done:
	case <-ctx.Done():
		t.Fatal("server did not stop")
	}
}
