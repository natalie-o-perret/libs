package sftp

import (
	"bytes"
	"io"
	"testing"
	"time"
)

func TestPacketRoundtrip(t *testing.T) {
	var buf bytes.Buffer
	payload := []byte("hello")
	if err := WritePacket(&buf, TypeVersion, payload); err != nil {
		t.Fatal(err)
	}
	pkt, err := ReadPacket(&buf)
	if err != nil {
		t.Fatal(err)
	}
	if pkt.Type != TypeVersion {
		t.Fatalf("got type %d", pkt.Type)
	}
	if !bytes.Equal(pkt.Payload, payload) {
		t.Fatalf("got payload %q", pkt.Payload)
	}
}

func TestAppendReadString(t *testing.T) {
	buf := AppendString(nil, "abc")
	s, off, err := ReadString(buf, 0)
	if err != nil {
		t.Fatal(err)
	}
	if s != "abc" {
		t.Fatalf("got %q", s)
	}
	if off != 7 {
		t.Fatalf("off %d", off)
	}
}

func TestAppendReadUint32(t *testing.T) {
	buf := AppendUint32(nil, 0xdeadbeef)
	v, _, err := ReadUint32(buf, 0)
	if err != nil {
		t.Fatal(err)
	}
	if v != 0xdeadbeef {
		t.Fatalf("got %x", v)
	}
}

func TestFileAttrRoundtrip(t *testing.T) {
	a := FileAttr{Size: 1024, UID: 1000, GID: 1000, Mode: 0o644}
	enc := a.Encode()
	got, _, err := DecodeAttrs(enc, 0)
	if err != nil {
		t.Fatal(err)
	}
	if got.Size != a.Size || got.UID != a.UID || got.GID != a.GID || got.Mode != a.Mode {
		t.Fatalf("got %+v want %+v", got, a)
	}
}

func TestTimestampPair(t *testing.T) {
	for _, attr := range []FileAttr{{Atime: time.Unix(1, 0)}, {Mtime: time.Unix(1, 0)}} {
		wire := attr.Encode()
		expected := []byte{0, 0, 0, 8, 0, 0, 0, 1, 0, 0, 0, 1}
		if !bytes.Equal(wire, expected) {
			t.Fatalf("got %x, want %x", wire, expected)
		}
	}
	wire := []byte{0, 0, 0, 8, 0, 0, 0, 1, 0, 0, 0, 2}
	attr, n, err := DecodeAttrs(wire, 0)
	if err != nil || n != 12 || attr.Atime.Unix() != 1 || attr.Mtime.Unix() != 2 || !bytes.Equal(attr.Encode(), wire) {
		t.Fatalf("bad pair: %+v, read %d, err=%v", attr, n, err)
	}
	if _, _, err := DecodeAttrs(wire[:8], 0); err == nil {
		t.Fatal("accepted truncated pair")
	}
	if _, _, err := DecodeAttrs([]byte{0, 0, 0, 16}, 0); err == nil {
		t.Fatal("accepted non-v3 flags")
	}
}

func TestAttributeExtensions(t *testing.T) {
	wire := AppendUint32(nil, attrExtended)
	wire = AppendUint32(wire, 1)
	wire = AppendString(wire, "label")
	wire = AppendString(wire, "payload")
	if _, end, err := DecodeAttrs(append(wire, 1), 0); err != nil || end != len(wire) {
		t.Fatalf("end=%d err=%v", end, err)
	}
	for i := range wire {
		if _, _, err := DecodeAttrs(wire[:i], 0); err == nil {
			t.Fatalf("accepted %d bytes", i)
		}
	}
}

type shortWriter struct{}

func (shortWriter) Write(p []byte) (int, error) { return len(p) - 1, nil }

func TestWritePacketShortWrite(t *testing.T) {
	if err := WritePacket(shortWriter{}, TypeData, []byte("payload")); err != io.ErrShortWrite {
		t.Fatalf("short write returned %v, want %v", err, io.ErrShortWrite)
	}
}
