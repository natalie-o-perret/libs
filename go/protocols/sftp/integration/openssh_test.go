package integration_test

import (
	"bytes"
	"context"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"testing"
	"time"

	sclient "github.com/natalie-o-perret/libs/go/protocols/sftp/client"
	"github.com/natalie-o-perret/libs/go/protocols/sftp/sftp"
)

func check(t *testing.T, err error) {
	t.Helper()
	if err != nil {
		t.Fatal(err)
	}
}

// Version 3, draft-ietf-secsh-filexfer-02, sections 3 and 5.
func TestSFTPV3(t *testing.T) {
	if sftp.TypeRename != 18 || sftp.TypeReadlink != 19 {
		t.Errorf("RENAME = %d, READLINK = %d, want 18 and 19", sftp.TypeRename, sftp.TypeReadlink)
	}
	wire := []byte{0, 0, 0, 8, 255, 255, 255, 255, 0, 0, 0, 0}
	times := sftp.FileAttr{Atime: time.Unix(4294967295, 0), Mtime: time.Unix(0, 0)}
	got, n, err := sftp.DecodeAttrs(wire, 0)
	check(t, err)
	if n != len(wire) || !got.Atime.Equal(times.Atime) || !got.Mtime.Equal(times.Mtime) {
		t.Errorf("consumed %d of %d bytes, atime %v, mtime %v", n, len(wire), got.Atime.UTC(), got.Mtime.UTC())
	}
	if encoded := times.Encode(); !bytes.Equal(encoded, wire) {
		t.Errorf("encoded %x, want %x", encoded, wire)
	}
}

type pipes struct {
	io.Reader
	io.WriteCloser
}

// Run the external OpenSSH subsystem directly in read-only mode over pipes.
func TestOpenSSH(t *testing.T) {
	bin := os.Getenv("SFTP_SERVER")
	if bin == "" {
		bin = "/usr/lib/openssh/sftp-server"
		if _, err := os.Stat(bin); os.IsNotExist(err) {
			t.Skip("set SFTP_SERVER to an installed OpenSSH sftp-server")
		}
	}
	dir := t.TempDir()
	file := filepath.Join(dir, "one.txt")
	check(t, os.WriteFile(file, []byte("hello"), 0o600))
	atime, mtime := time.Unix(1700000000, 0), time.Unix(1700000055, 0)
	check(t, os.Chtimes(file, atime, mtime))
	ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, bin, "-R", "-d", dir)
	cmd.Stderr = os.Stderr
	out, err := cmd.StdoutPipe()
	check(t, err)
	in, err := cmd.StdinPipe()
	check(t, err)
	check(t, cmd.Start())
	defer func() { _ = in.Close(); _ = cmd.Wait() }()
	c, err := sclient.New(pipes{out, in})
	check(t, err)
	defer func() { _ = c.Close() }()
	a, err := c.Stat(ctx, "one.txt")
	check(t, err)
	if a.Size != 5 || !a.Mtime.Equal(mtime) || !a.Atime.Equal(atime) {
		t.Errorf("stat size=%d atime=%v mtime=%v, want 5, %v and %v", a.Size, a.Atime.UTC(), a.Mtime.UTC(), atime.UTC(), mtime.UTC())
	}
	entries, err := c.ReadDir(ctx, ".")
	if err != nil {
		t.Fatalf("ReadDir failed with %v", err)
	}
	if len(entries) != 1 || entries[0].Name != "one.txt" {
		t.Errorf("expected only one.txt, got %v", entries)
	}
}
