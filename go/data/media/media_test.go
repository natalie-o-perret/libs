package media

import (
	"context"
	"errors"
	"math"
	"os"
	"path/filepath"
	"runtime"
	"testing"
)

const sample = `{"format":{"format_name":"matroska,webm"},"streams":[
{"codec_type":"video","codec_name":"jpeg","disposition":{"attached_pic":1}},
{"codec_type":"audio","codec_name":"flac","sample_rate":"8000","channels":2},
{"codec_type":"video","codec_name":"ffv1","width":1,"height":2},
{"codec_type":"audio","codec_name":"mp3","sample_rate":"16000","channels":1}]}`

func mockTools(t *testing.T, commands map[string]string) string {
	t.Helper()
	if runtime.GOOS == "windows" {
		t.Skip("test tools require a POSIX shell")
	}
	dir := t.TempDir()
	for name, script := range commands {
		if err := os.WriteFile(filepath.Join(dir, name), []byte("#!/bin/sh\n"+script+"\n"), 0700); err != nil {
			t.Fatal(err)
		}
	}
	t.Setenv("PATH", dir)
	path := filepath.Join(dir, "-file $1.été")
	if err := os.WriteFile(path, nil, 0600); err != nil {
		t.Fatal(err)
	}
	return path
}

func TestOpen(t *testing.T) {
	ctx := t.Context()
	file := mockTools(t, map[string]string{
		"ffprobe": "echo '" + sample + "'",
		"ffmpeg":  `case "$*" in *rgb24*) printf '123456' ;; *) printf 'abcd' ;; esac`,
	})
	f, err := Open(ctx, file)
	if err != nil {
		t.Fatal(err)
	}
	if f.Info() != (Info{"video", "ffv1", 1, 2, "flac", 8000, 2}) {
		t.Fatal(f.Info())
	}
	if b, err := f.Frame(ctx); err != nil || string(b) != "123456" {
		t.Fatalf("frame: %q, %v", b, err)
	}
	if b, err := f.Audio(ctx); err != nil || string(b) != "abcd" {
		t.Fatalf("audio: %q, %v", b, err)
	}
	cancelled, cancel := context.WithCancel(ctx)
	cancel()
	if _, err := f.Frame(cancelled); !errors.Is(err, context.Canceled) {
		t.Fatal(err)
	}
	for _, path := range []string{file + ".missing", filepath.Dir(file)} {
		if _, err := Open(ctx, path); err == nil {
			t.Errorf("opened %s", path)
		}
	}
}

func TestInvalidOutput(t *testing.T) {
	path := mockTools(t, map[string]string{"ffmpeg": "printf xx", "ffprobe": "printf ok; exit 1"})
	ctx := t.Context()
	if _, err := Open(ctx, path); err == nil {
		t.Fatal("accepted failed probe")
	}
	for _, x := range []int{0, 1, math.MaxInt} {
		f := File{path: path, info: Info{Width: x, Height: x, SampleRate: x, Channels: 2}}
		if _, err := f.Frame(ctx); err == nil {
			t.Error("accepted incomplete or invalid frame")
		}
		if _, err := f.Audio(ctx); err == nil {
			t.Error("accepted incomplete or invalid audio")
		}
	}
	if data, err := capture(ctx, 1, "ffmpeg"); err == nil || data != nil {
		t.Error("oversized output")
	}
}
