package server_test

import (
	"context"
	"io"
	"net"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/natalie-o-perret/libs/go/protocols/sftp/client"
	"github.com/natalie-o-perret/libs/go/protocols/sftp/server"
	"github.com/natalie-o-perret/libs/go/protocols/sftp/server/backend/osfs"
	"github.com/natalie-o-perret/libs/go/protocols/sftp/sftp"
)

func serve(t *testing.T, root string) net.Conn {
	t.Helper()
	local, remote := net.Pipe()
	if err := local.SetDeadline(time.Now().Add(5 * time.Second)); err != nil {
		t.Fatal(err)
	}
	done := make(chan error, 1)
	go func() {
		done <- server.New(osfs.New(root)).Serve(remote)
		_ = remote.Close()
	}()
	t.Cleanup(func() {
		_ = local.Close()
		select {
		case err := <-done:
			if err != nil {
				t.Errorf("server: %v", err)
			}
		case <-time.After(5 * time.Second):
			t.Error("server did not stop")
		}
	})
	return local
}

func TestRealpathAndDirectory(t *testing.T) {
	root := t.TempDir()
	if err := os.WriteFile(filepath.Join(root, "one.txt"), []byte("hello"), 0o600); err != nil {
		t.Fatal(err)
	}
	stream := serve(t, root)
	exchange := func(typ sftp.Type, body []byte, want sftp.Type) []byte {
		t.Helper()
		if err := sftp.WritePacket(stream, typ, body); err != nil {
			t.Fatal(err)
		}
		reply, err := sftp.ReadPacket(stream)
		if err != nil || reply.Type != want {
			t.Fatalf("reply=%+v err=%v", reply, err)
		}
		return reply.Payload
	}
	exchange(sftp.TypeInit, sftp.AppendUint32(nil, 3), sftp.TypeVersion)
	path := sftp.AppendString(sftp.AppendUint32(nil, 1), ".")
	reply := exchange(sftp.TypeRealpath, path, sftp.TypeName)
	name, end, err := sftp.ReadString(reply, 8)
	if err != nil || name != "/" || end != 13 {
		t.Fatalf("REALPATH %q: %v", name, err)
	}
	handle := exchange(sftp.TypeOpendir, path, sftp.TypeHandle)
	names := exchange(sftp.TypeReaddir, handle, sftp.TypeName)
	count, off, err := sftp.ReadUint32(names, 4)
	if err != nil || count != 1 {
		t.Fatalf("count=%d err=%v", count, err)
	}
	for range 2 {
		name, off, err = sftp.ReadString(names, off)
		if err != nil || name != "one.txt" {
			t.Fatalf("name=%q err=%v", name, err)
		}
	}
	attr, off, err := sftp.DecodeAttrs(names, off)
	if err != nil || off != len(names) || attr.Mtime.IsZero() || !attr.Atime.Equal(attr.Mtime) || attr.Size != 5 {
		t.Fatalf("ATTRS: %+v end=%d err=%v", attr, off, err)
	}
	endReply := exchange(sftp.TypeReaddir, handle, sftp.TypeStatus)
	_, code, _, err := sftp.DecodeStatus(endReply)
	if err != nil || code != sftp.StatusEOF {
		t.Fatalf("EOF status=%d err=%v", code, err)
	}
}

func TestFileOperations(t *testing.T) {
	ctx := context.Background()
	c, err := client.New(serve(t, t.TempDir()))
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = c.Close() }()
	if files, err := c.ReadDir(ctx, "/"); err != nil || len(files) != 0 {
		t.Fatalf("empty dir=%v err=%v", files, err)
	}
	if err = c.Mkdir(ctx, "/d", sftp.FileAttr{}); err != nil {
		t.Fatal(err)
	}
	f, err := c.Create(ctx, "/d/one")
	if err != nil {
		t.Fatal(err)
	}
	if _, err = f.Write([]byte("sample")); err != nil {
		t.Fatal(err)
	}
	if err = f.Close(); err != nil {
		t.Fatal(err)
	}
	if err = c.Rename(ctx, "/d/one", "/d/two"); err != nil {
		t.Fatal(err)
	}
	if _, err = c.Stat(ctx, "/d/one"); err == nil {
		t.Fatal("old path still present")
	}
	if attr, err := c.Lstat(ctx, "/d/two"); err != nil || attr.Size != 6 {
		t.Fatalf("stat=%v err=%v", attr, err)
	}
	f, err = c.Open(ctx, "/d/two")
	if err != nil {
		t.Fatal(err)
	}
	data, err := io.ReadAll(f)
	if err != nil || string(data) != "sample" {
		t.Fatalf("read=%q err=%v", data, err)
	}
	if err = f.Close(); err != nil {
		t.Fatal(err)
	}
	if err = c.Rmdir(ctx, "/d"); err == nil {
		t.Fatal("removed non-empty directory")
	}
	if err = c.Remove(ctx, "/d/two"); err != nil {
		t.Fatal(err)
	}
	if err = c.Rmdir(ctx, "/d"); err != nil {
		t.Fatal(err)
	}
}
