package osfs

import (
	"os"
	"path/filepath"
	"testing"

	"github.com/natalie-o-perret/go-libs/protocols/sftp/sftp"
)

func TestRootedOperations(t *testing.T) {
	dir := t.TempDir()
	fs := New(dir)
	if err := fs.Mkdir("/files"); err != nil {
		t.Fatal(err)
	}
	h, err := fs.Open("/files/test", sftp.OpenRead|sftp.OpenWrite|sftp.OpenCreate|sftp.OpenExcl)
	if err != nil {
		t.Fatal(err)
	}
	if _, err = fs.Write(h, 0, []byte("file")); err != nil {
		t.Fatal(err)
	}
	data := make([]byte, 4)
	if _, err = fs.Read(h, 0, data); err != nil || string(data) != "file" {
		t.Fatalf("read %q: %v", data, err)
	}
	if err = fs.Close(h); err != nil {
		t.Fatal(err)
	}
	if err = fs.Close(h); err == nil {
		t.Fatal("invalid handle accepted")
	}
	if err = fs.Rmdir("/files"); err == nil {
		t.Fatal("non-empty directory removed")
	}
	if err = fs.Rmdir("/files/test"); err == nil {
		t.Fatal("file removed by RMDIR")
	}
	if _, err = fs.Stat("/files/test"); err != nil {
		t.Fatal(err)
	}
	if err = fs.Rename("/files/test", "/files/new"); err != nil {
		t.Fatal(err)
	}
	if info, err := fs.Lstat("/files/new"); err != nil || info.Size != 4 {
		t.Fatalf("lstat %+v, %v", info, err)
	}
	if files, err := fs.Readdir("/files"); err != nil || len(files) != 1 {
		t.Fatalf("readdir %+v, %v", files, err)
	}
	if err = fs.Remove("/files/new"); err != nil {
		t.Fatal(err)
	}
	if err = fs.Rmdir("/files"); err != nil {
		t.Fatal(err)
	}
}

func TestRootedPaths(t *testing.T) {
	dir := t.TempDir()
	root := filepath.Join(dir, "root")
	if err := os.Mkdir(root, 0o700); err != nil {
		t.Fatal(err)
	}
	fs := New(root)
	if err := os.WriteFile(filepath.Join(dir, "outside"), []byte("test"), 0o600); err != nil {
		t.Fatal(err)
	}
	if _, err := fs.Stat("../outside"); err == nil {
		t.Fatal("external path accepted")
	}
	if err := os.Symlink("../outside", filepath.Join(root, "link")); err != nil {
		t.Skip(err)
	}
	if _, err := fs.Open("/link", sftp.OpenRead); err == nil {
		t.Fatal("external link accepted")
	}
}
