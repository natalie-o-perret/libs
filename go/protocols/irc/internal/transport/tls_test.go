package transport

import (
	"crypto/tls"
	"os"
	"path/filepath"
	"testing"
)

func TestTLSOptions(t *testing.T) {
	file := filepath.Join(t.TempDir(), "bad.pem")
	if _, err := ClientTLS(true, file); err == nil {
		t.Fatal("accepted missing CA file")
	}
	if err := os.WriteFile(file, []byte("not a certificate"), 0o600); err != nil {
		t.Fatal(err)
	}
	for _, enable := range []bool{false, true} {
		if _, err := ClientTLS(enable, file); err == nil {
			t.Fatal("accepted invalid CA options")
		}
	}
	cfg, err := ClientTLS(true, "")
	if err != nil || cfg.RootCAs != nil || cfg.InsecureSkipVerify || cfg.MinVersion < tls.VersionTLS12 {
		t.Fatal("invalid default trust policy")
	}
}
func TestListenerSelection(t *testing.T) {
	const addr = "127.0.0.1:0"
	if _, err := Listen("", "", nil); err == nil {
		t.Fatal("no listeners")
	}
	if _, err := Listen(addr, addr, nil); err == nil {
		t.Fatal("plaintext fallback")
	}
	for _, test := range []struct {
		plain, secure string
		count         int
	}{{addr, "", 1}, {"", addr, 1}, {addr, addr, 2}} {
		l, err := Listen(test.plain, test.secure, &tls.Config{MinVersion: tls.VersionTLS12, Certificates: []tls.Certificate{{}}})
		if err != nil {
			t.Fatal(err)
		}
		for _, ln := range l {
			_ = ln.Close()
		}
		if len(l) != test.count || l[0].Secure != (test.secure != "") {
			t.Errorf("unexpected listeners %+v", l)
		}
	}
}
