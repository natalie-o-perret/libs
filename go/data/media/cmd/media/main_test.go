package main

import (
	"os"
	"path/filepath"
	"runtime"
	"testing"
)

func TestRun(t *testing.T) {
	t.Setenv("LIBS_PREVIEW", "")
	ctx := t.Context()
	for _, args := range [][]string{
		{}, {"bad", "file"}, {"read", "file", "-1"}, {"info", "missing"},
		{"entries", "missing"}, {"frame", "file", "0"},
	} {
		if _, err := run(ctx, args); err == nil {
			t.Errorf("accepted %v", args)
		}
	}
	if runtime.GOOS == "windows" {
		t.Skip("test tools require a POSIX shell")
	}
	dir := t.TempDir()
	t.Setenv("PATH", dir)
	for name, script := range map[string]string{
		"ffprobe": `echo '{"format":{"format_name":"avi"},"streams":[
		{"codec_type":"video","codec_name":"ffv1","width":1,"height":1},
		{"codec_type":"audio","codec_name":"flac","sample_rate":"8000","channels":1}]}'`,
		"ffmpeg":       `case "$*" in *rgb24*) printf 'rgb' ;; *) printf 'ab' ;; esac`,
		"libs-archive": `case "$1" in entries) printf '1\tf\n' ;; *) printf x ;; esac`,
	} {
		if err := os.WriteFile(filepath.Join(dir, name), []byte("#!/bin/sh\n"+script+"\n"), 0700); err != nil {
			t.Fatal(err)
		}
	}
	file := filepath.Join(dir, "ffprobe")
	for cmd, want := range map[string]string{
		"frame": "rgb", "audio": "ab", "entries": "1\tf\n", "read": "x",
		"info": `{"kind":"video","video_codec":"ffv1","width":1,"height":1,` +
			`"audio_codec":"flac","sample_rate":8000,"channels":1}`,
	} {
		args := []string{cmd, file}
		if cmd == "read" {
			args = append(args, "0")
		}
		if b, err := run(ctx, args); err != nil || string(b) != want {
			t.Errorf("%s returned %q, %v", cmd, b, err)
		}
	}

	t.Setenv("LIBS_PREVIEW", "1")
	helper := filepath.Join(dir, "libs-preview")
	for _, test := range []struct {
		script, want string
		failed       bool
	}{
		{"printf fast", "fast", false},
		{"exit 0", "rgb", false},
		{"printf incomplete; exit 1", "", true},
	} {
		if err := os.WriteFile(helper, []byte("#!/bin/sh\n"+test.script+"\n"), 0700); err != nil {
			t.Fatal(err)
		}
		got, err := run(ctx, []string{"frame", file})
		if (err != nil) != test.failed || string(got) != test.want {
			t.Errorf("preview %q returned %q, %v", test.script, got, err)
		}
	}
}
