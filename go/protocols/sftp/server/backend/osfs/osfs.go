// Package osfs is an OS-backed implementation of server.Backend.
// All operations are constrained to a root directory; the server
// is responsible for authenticating the user before reaching this
// package.
package osfs

import (
	"errors"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"

	"github.com/natalie-o-perret/libs/go/protocols/sftp/server"
	"github.com/natalie-o-perret/libs/go/protocols/sftp/sftp"
)

// FS is an OS-backed SFTP backend.
type FS struct {
	root string

	mu      sync.Mutex
	handles map[server.FileHandle]*os.File
	next    int
}

// New returns an FS rooted at root.
func New(root string) *FS {
	abs, err := filepath.Abs(root)
	if err != nil {
		abs = root
	}
	return &FS{root: abs, handles: map[server.FileHandle]*os.File{}}
}

// Let os.Root resolve each component relative to the configured directory.
// Opening per operation keeps New free of descriptors that callers must close.
func (f *FS) withRoot(action func(*os.Root) error) error {
	root, err := os.OpenRoot(f.root)
	if err != nil {
		return err
	}
	defer func() { _ = root.Close() }()
	return action(root)
}

func relative(name string) string {
	name = strings.TrimLeft(name, "/")
	if name == "" {
		return "."
	}
	return filepath.FromSlash(name)
}

func (f *FS) newHandle(file *os.File) server.FileHandle {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.next++
	h := server.FileHandle("h" + strconv.Itoa(f.next))
	f.handles[h] = file
	return h
}

func (f *FS) getHandle(h server.FileHandle) (*os.File, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	file, ok := f.handles[h]
	if !ok {
		return nil, errors.New("invalid handle")
	}
	return file, nil
}

func (f *FS) drop(h server.FileHandle) {
	f.mu.Lock()
	defer f.mu.Unlock()
	delete(f.handles, h)
}

func statToFileStat(name string, fi os.FileInfo) server.FileStat {
	// Version 3 sends POSIX file type bits together with the permissions.
	mode := uint32(fi.Mode().Perm())
	switch {
	case fi.IsDir():
		mode |= 0o040000
	case fi.Mode().IsRegular():
		mode |= 0o100000
	case fi.Mode()&os.ModeSymlink != 0:
		mode |= 0o120000
	}
	return server.FileStat{
		Name:  name,
		Size:  uint64(fi.Size()),
		Mode:  mode,
		IsDir: fi.IsDir(),
		Mtime: fi.ModTime().Unix(),
		UID:   0,
		GID:   0,
	}
}

// Stat implements server.Backend.
func (f *FS) Stat(path string) (server.FileStat, error) {
	var fi os.FileInfo
	err := f.withRoot(func(root *os.Root) error {
		var err error
		fi, err = root.Stat(relative(path))
		return err
	})
	if err != nil {
		return server.FileStat{}, err
	}
	return statToFileStat(fi.Name(), fi), nil
}

// Lstat implements server.Backend.
func (f *FS) Lstat(path string) (server.FileStat, error) {
	var fi os.FileInfo
	err := f.withRoot(func(root *os.Root) error {
		var err error
		fi, err = root.Lstat(relative(path))
		return err
	})
	if err != nil {
		return server.FileStat{}, err
	}
	return statToFileStat(fi.Name(), fi), nil
}

// Open implements server.Backend. The flags argument is a bitmask
// of the sftp.OpenRead/Write/Append/Create/Trunc/Excl constants.
func (f *FS) Open(path string, flags uint32) (server.FileHandle, error) {
	oflags := 0
	if flags&sftp.OpenRead != 0 {
		oflags |= os.O_RDONLY
	}
	if flags&sftp.OpenWrite != 0 {
		oflags |= os.O_WRONLY
	}
	if flags&sftp.OpenRead != 0 && flags&sftp.OpenWrite != 0 {
		oflags = os.O_RDWR
	}
	if flags&sftp.OpenAppend != 0 {
		oflags |= os.O_APPEND
	}
	if flags&sftp.OpenCreate != 0 {
		oflags |= os.O_CREATE
	}
	if flags&sftp.OpenTrunc != 0 {
		oflags |= os.O_TRUNC
	}
	if flags&sftp.OpenExcl != 0 {
		oflags |= os.O_EXCL
	}
	var file *os.File
	err := f.withRoot(func(root *os.Root) error {
		var err error
		file, err = root.OpenFile(relative(path), oflags, 0o644)
		return err
	})
	if err != nil {
		return "", err
	}
	return f.newHandle(file), nil
}

// Read implements server.Backend.
func (f *FS) Read(h server.FileHandle, offset uint64, data []byte) (int, error) {
	file, err := f.getHandle(h)
	if err != nil {
		return 0, err
	}
	if _, err := file.Seek(int64(offset), io.SeekStart); err != nil {
		return 0, err
	}
	return file.Read(data)
}

// Write implements server.Backend.
func (f *FS) Write(h server.FileHandle, offset uint64, data []byte) (int, error) {
	file, err := f.getHandle(h)
	if err != nil {
		return 0, err
	}
	if _, err := file.Seek(int64(offset), io.SeekStart); err != nil {
		return 0, err
	}
	return file.Write(data)
}

// Close implements server.Backend.
func (f *FS) Close(h server.FileHandle) error {
	file, err := f.getHandle(h)
	if err != nil {
		return err
	}
	f.drop(h)
	return file.Close()
}

// Readdir implements server.Backend.
func (f *FS) Readdir(path string) ([]server.FileStat, error) {
	var out []server.FileStat
	err := f.withRoot(func(root *os.Root) error {
		entries, err := fs.ReadDir(root.FS(), relative(path))
		if err != nil {
			return err
		}
		for _, e := range entries {
			fi, err := e.Info()
			if err != nil {
				return err
			}
			out = append(out, statToFileStat(e.Name(), fi))
		}
		return nil
	})
	return out, err
}

// Mkdir implements server.Backend.
func (f *FS) Mkdir(path string) error {
	return f.withRoot(func(root *os.Root) error { return root.MkdirAll(relative(path), 0o755) })
}

// Rmdir implements server.Backend.
func (f *FS) Rmdir(path string) error {
	return f.withRoot(func(root *os.Root) error {
		info, err := root.Lstat(relative(path))
		if err != nil {
			return err
		}
		if !info.IsDir() {
			return errors.New("sftp: not a directory")
		}
		return root.Remove(relative(path))
	})
}

// Remove implements server.Backend.
func (f *FS) Remove(path string) error {
	return f.withRoot(func(root *os.Root) error { return root.Remove(relative(path)) })
}

// Rename implements server.Backend.
func (f *FS) Rename(from, to string) error {
	return f.withRoot(func(root *os.Root) error { return root.Rename(relative(from), relative(to)) })
}
