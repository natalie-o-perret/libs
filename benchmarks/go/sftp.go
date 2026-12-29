package main

import (
	"bytes"
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"crypto/subtle"
	"encoding/binary"
	"encoding/pem"
	"errors"
	"fmt"
	"io"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"time"

	"github.com/natalie-o-perret/libs/go/protocols/sftp/client"
	"github.com/natalie-o-perret/libs/go/protocols/sftp/server"
	"github.com/natalie-o-perret/libs/go/protocols/sftp/server/backend/osfs"
	"github.com/natalie-o-perret/libs/go/protocols/sftp/sftp"
	external "github.com/pkg/sftp"
	"golang.org/x/crypto/ssh"
)

func sftpCases() {
	a := sftp.FileAttr{Size: 4096, UID: 1000, GID: 1000, Mode: 0100644, Atime: time.Unix(1710000010, 0), Mtime: time.Unix(1700000055, 0)}
	compare("50", "Encode a full SFTP v3 ATTRS reply", "encoding/binary", func() []byte {
		var b bytes.Buffer
		payload := append(sftp.AppendUint32(nil, 7), a.Encode()...)
		check(sftp.WritePacket(&b, sftp.TypeAttrs, payload))
		return b.Bytes()
	}, func() []byte {
		var b bytes.Buffer
		check(binary.Write(&b, binary.BigEndian, struct {
			Length                       uint32
			Type                         byte
			ID, Flags                    uint32
			Size                         uint64
			UID, GID, Mode, Atime, Mtime uint32
		}{37, 105, 7, 15, a.Size, a.UID, a.GID, a.Mode, uint32(a.Atime.Unix()), uint32(a.Mtime.Unix())}))
		return b.Bytes()
	})
	dir := must(os.MkdirTemp("", "sftp"))
	defer os.RemoveAll(dir)
	root := filepath.Join(dir, "root")
	check(os.Mkdir(root, 0700))
	check(os.WriteFile(filepath.Join(root, "blob"), bytes.Repeat([]byte{74}, 4096), 0600))
	endpoint := func(libs bool) net.Conn {
		a, b := net.Pipe()
		check(a.SetDeadline(time.Now().Add(60 * time.Second)))
		go func() {
			defer b.Close()
			if libs {
				_ = server.New(osfs.New(root)).Serve(b)
			} else {
				referenceSFTP(root, b)
			}
		}()
		return a
	}
	if enabled("51") {
		c := must(client.New(endpoint(false)))
		defer c.Close()
		pipe := endpoint(false)
		ref := must(external.NewClientPipe(pipe, pipe))
		defer ref.Close()
		compare("51", "Client STAT over net.Pipe to pkg/sftp", "pkg/sftp client", func() uint64 {
			return must(c.Stat(context.Background(), "blob")).Size
		}, func() uint64 { return uint64(must(ref.Stat("blob")).Size()) })
	}
	if enabled("52") {
		left, right := endpoint(true), endpoint(false)
		c := must(external.NewClientPipe(left, left))
		defer c.Close()
		ref := must(external.NewClientPipe(right, right))
		defer ref.Close()
		compare("52", "Server STAT of a local file over net.Pipe", "pkg/sftp server", func() int64 {
			return must(c.Stat("blob")).Size()
		}, func() int64 { return must(ref.Stat("blob")).Size() })
	}
	if enabled("53") {
		daemon(dir, root)
	}
}

func referenceSFTP(root string, c io.ReadWriteCloser) {
	srv := must(external.NewServer(c, external.WithServerWorkingDirectory(root), external.ReadOnly()))
	defer srv.Close()
	_ = srv.Serve()
}

// The reference accepts one authenticated SSH connection on loopback and
// serves pkg/sftp in read-only mode. Both servers use an ephemeral host key.
func referenceSSH(root, key string) {
	password := os.Getenv("SFTP_PASSWORD")
	if password == "" {
		panic("missing benchmark password")
	}
	signer := must(ssh.ParsePrivateKey(must(os.ReadFile(key))))
	listener := loopback()
	defer listener.Close()
	fmt.Fprintln(os.Stderr, "listening on", listener.Addr())
	cfg := &ssh.ServerConfig{PasswordCallback: func(conn ssh.ConnMetadata, p []byte) (*ssh.Permissions, error) {
		if conn.User() != "bench" || subtle.ConstantTimeCompare(p, []byte(password)) != 1 {
			return nil, errors.New("bad login")
		}
		return nil, nil
	}}
	cfg.AddHostKey(signer)
	conn := must(listener.Accept())
	defer conn.Close()
	sess, chans, requests, err := ssh.NewServerConn(conn, cfg)
	check(err)
	defer sess.Close()
	go ssh.DiscardRequests(requests)
	for offer := range chans {
		if offer.ChannelType() != "session" {
			check(offer.Reject(ssh.UnknownChannelType, "session only"))
			continue
		}
		ch, reqs, err := offer.Accept()
		check(err)
		for r := range reqs {
			var subsystem struct{ Name string }
			if r.Type == "subsystem" && ssh.Unmarshal(r.Payload, &subsystem) == nil && subsystem.Name == "sftp" {
				check(r.Reply(true, nil))
				referenceSFTP(root, ch)
				return
			}
			check(r.Reply(false, nil))
		}
	}
}

func daemon(dir, root string) {
	_, key, err := ed25519.GenerateKey(rand.Reader)
	check(err)
	signer := must(ssh.NewSignerFromKey(key))
	path := filepath.Join(dir, "host")
	check(os.WriteFile(path, pem.EncodeToMemory(must(ssh.MarshalPrivateKey(key, "bench"))), 0600))
	password := rand.Text()
	cmd := exec.Command(tool("sftpd"), "-addr", "127.0.0.1:0", "-hostkey", path, "-root", root)
	cmd.Env = append(os.Environ(), "SFTP_USER=bench", "SFTP_PASSWORD="+password)
	addr, stop := serve(cmd, `listening on (127\.0\.0\.1:[0-9]+)`)
	defer stop()
	other := exec.Command(must(os.Executable()), "sftp-peer", root, path)
	other.Env = cmd.Env
	otherAddr, stopOther := serve(other, `listening on (127\.0\.0\.1:[0-9]+)`)
	defer stopOther()
	cfg := &ssh.ClientConfig{User: "bench", Auth: []ssh.AuthMethod{ssh.Password(password)}, HostKeyCallback: ssh.FixedHostKey(signer.PublicKey()), Timeout: 5 * time.Second}
	left := must(ssh.Dial("tcp", addr, cfg))
	defer left.Close()
	right := must(ssh.Dial("tcp", otherAddr, cfg))
	defer right.Close()
	a := must(external.NewClient(left))
	defer a.Close()
	b := must(external.NewClient(right))
	defer b.Close()
	read := func(c *external.Client) func() []byte {
		return func() []byte {
			f := must(c.Open("blob"))
			data := make([]byte, 4096)
			must(io.ReadFull(f, data))
			check(f.Close())
			return data
		}
	}
	compare("53", "Open, read and close 4 KiB via SSH on loopback", "x/crypto/ssh + pkg/sftp", read(a), read(b))
}
