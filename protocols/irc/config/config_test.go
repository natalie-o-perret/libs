package config

import (
	"testing"
	"time"

	"golang.org/x/crypto/bcrypt"
)

func TestServerAccountAndSTSValidation(t *testing.T) {
	hash, err := bcrypt.GenerateFromPassword([]byte("secret"), bcrypt.MinCost)
	if err != nil {
		t.Fatal(err)
	}
	cfg := &Config{Server: &ServerConfig{
		TLSListen:   ":6697",
		TLSCertFile: "cert.pem",
		TLSKeyFile:  "key.pem",
		Accounts:    []AccountConfig{{Name: "alice", Password: string(hash), Host: "alice.example"}},
		STS:         &STSConfig{Port: 6697, Duration: time.Hour, Hostnames: []string{"irc.example"}},
	}}
	if err := cfg.validate(); err != nil {
		t.Fatalf("valid config: %v", err)
	}
	cfg.Server.Accounts = append(cfg.Server.Accounts, cfg.Server.Accounts[0])
	if err := cfg.validate(); err == nil {
		t.Fatal("duplicate account accepted")
	}
}

func TestBouncerConfig(t *testing.T) {
	b := &BouncerConfig{
		Users:    []UserConfig{{Name: "guest", Password: "secret"}},
		Networks: []NetworkConfig{{Name: "local", Server: "127.0.0.1:6667"}},
	}
	cfg := Config{Bouncer: b}
	if err := cfg.validate(); err != nil {
		t.Fatal(err)
	}
	for _, change := range []func(*BouncerConfig){
		func(b *BouncerConfig) { b.History.Backend = "sqlite" },
		func(b *BouncerConfig) { b.History.Backend = "unknown" },
		func(b *BouncerConfig) { b.TLSListen = ":6697" },
		func(b *BouncerConfig) { b.Users = nil },
		func(b *BouncerConfig) { b.Networks = append(b.Networks, b.Networks[0]) },
	} {
		test := *b
		change(&test)
		cfg.Bouncer = &test
		if err := cfg.validate(); err == nil {
			t.Fatalf("invalid configuration accepted: %+v", test)
		}
	}
}

func TestTLSOnlyDefaults(t *testing.T) {
	c := Config{Server: &ServerConfig{TLSListen: ":6697"}, Bouncer: &BouncerConfig{TLSListen: ":6698"}}
	c.applyDefaults()
	if c.Server.Listen != "" || c.Bouncer.Listen != "" {
		t.Fatal("implicit plaintext listener")
	}
	if c.validate() == nil {
		t.Fatal("accepted TLS without keys")
	}
	c.Server = &ServerConfig{}
	c.Bouncer = &BouncerConfig{}
	c.applyDefaults()
	if c.Server.Listen != "127.0.0.1:6667" || c.Bouncer.Listen != "127.0.0.1:6668" {
		t.Fatal("missing loopback defaults")
	}
}
