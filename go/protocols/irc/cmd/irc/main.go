// Command irc is a line-oriented terminal client for an IRC server or bouncer.
package main

import (
	"bufio"

	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"strings"
	"sync"
	"time"
	"unicode"

	"github.com/natalie-o-perret/libs/go/protocols/irc/client"
	"github.com/natalie-o-perret/libs/go/protocols/irc/internal/device"
	"github.com/natalie-o-perret/libs/go/protocols/irc/internal/transport"
	"github.com/natalie-o-perret/libs/go/protocols/irc/irc"
)

const usage = "commands: /join #channel, /part, /msg nick text, /nick name, /target nick-or-channel, /quit [reason]"

func main() {
	addr := flag.String("server", "127.0.0.1:6667", "server or bouncer host:port (PASS from IRC_PASSWORD)")
	nick := flag.String("nick", "gopher", "nickname")
	channel := flag.String("channel", "", "channel to join on welcome")
	secure := flag.Bool("tls", false, "use TLS with certificate verification")
	ca := flag.String("ca-file", "", "PEM trust bundle for a private TLS server or bouncer")
	flag.Parse()
	cfg := client.Config{Addr: *addr, Nick: *nick, User: *nick, RealName: *nick, Password: os.Getenv("IRC_PASSWORD"),
		DisableDefaultCaps: true, RequestedCaps: []string{irc.CapServerTime}}
	if id, set := os.LookupEnv("IRC_DEVICE_ID"); set {
		cfg.User = device.Prefix + id
		if _, err := device.Parse(cfg.User); err != nil {
			fmt.Fprintln(os.Stderr, "irc:", err)
			os.Exit(1)
		}
	} else if strings.HasPrefix(cfg.User, device.Prefix) {
		// A nickname alone must never opt in to a persistent device.
		cfg.User = "irc"
	}
	tlsConfig, err := transport.ClientTLS(*secure, *ca)
	if err != nil {
		fmt.Fprintln(os.Stderr, "irc:", err)
		os.Exit(1)
	}
	cfg.TLS = tlsConfig
	if err := run(cfg, *channel, os.Stdin, os.Stdout); err != nil {
		fmt.Fprintln(os.Stderr, "irc:", err)
		os.Exit(1)
	}
}

func printable(s string) string {
	return strings.Map(func(r rune) rune {
		if unicode.IsControl(r) {
			return -1
		}
		return r
	}, s)
}

func validTarget(s string) bool {
	return s != "" && !strings.ContainsAny(s, " ,\t\r\n\x00") && !strings.HasPrefix(s, ":")
}

func run(cfg client.Config, channel string, input io.Reader, output io.Writer) error {
	if !validTarget(cfg.Nick) || strings.ContainsAny(cfg.Password, "\r\n\x00") || channel != "" && !validTarget(channel) {
		return errors.New("invalid registration or channel")
	}
	c := client.New(cfg)
	ready := make(chan error, 1)
	ended := make(chan error, 1)
	var once sync.Once
	c.On("*", func(_ *client.Client, m *irc.Message) {
		_, _ = fmt.Fprintln(output, printable(m.String()))
		switch m.Command {
		case "001":
			once.Do(func() { ready <- nil })
		case "432", "464", "465", irc.ERROR:
			once.Do(func() { ready <- fmt.Errorf("registration failed (%s)", m.Command) })
		}
	})
	go func() { ended <- c.Connect() }()
	select {
	case err := <-ended:
		if err == nil {
			return errors.New("server closed before welcome")
		}
		return err
	case err := <-ready:
		if err != nil {
			c.Disconnect("")
			return err
		}
	case <-time.After(45 * time.Second):
		c.Disconnect("")
		return errors.New("registration timeout")
	}
	if channel != "" {
		if err := c.Sendf(irc.JOIN, channel); err != nil {
			c.Disconnect("")
			return err
		}
	}
	fmt.Fprintln(os.Stderr, usage)
	lines := make(chan string)
	stop := make(chan struct{})
	defer close(stop)
	scanner := bufio.NewScanner(input)
	go func() {
		defer close(lines)
		for scanner.Scan() {
			select {
			case lines <- scanner.Text():
			case <-stop:
				return
			}
		}
	}()
	for {
		select {
		case err := <-ended:
			return err
		case line, ok := <-lines:
			if !ok {
				c.Disconnect("")
				return scanner.Err()
			}
			if line == "" {
				continue
			}
			msg, target, err := command(line, channel)
			if err != nil {
				fmt.Fprintln(os.Stderr, err)
				continue
			}
			channel = target
			if msg == nil {
				continue
			}
			if msg.Command == irc.QUIT {
				c.Disconnect(msg.Param(0))
				return nil
			}
			if err := c.Send(msg); err != nil {
				c.Disconnect("")
				return err
			}
		}
	}
}

func command(line, target string) (*irc.Message, string, error) {
	invalid := func() (*irc.Message, string, error) { return nil, target, errors.New(usage) }
	if strings.ContainsAny(line, "\r\n\x00") {
		return invalid()
	}
	m := &irc.Message{}
	next := target
	if strings.HasPrefix(line, "/") {
		cmd, arg, _ := strings.Cut(line, " ")
		arg = strings.TrimSpace(arg)
		switch strings.ToLower(cmd) {
		case "/target", "/nick", "/join":
			if !validTarget(arg) {
				return invalid()
			}
			if strings.EqualFold(cmd, "/target") {
				return nil, arg, nil
			}
			m.Command = strings.ToUpper(cmd[1:])
			m.Params = []string{arg}
			if m.Command == irc.JOIN {
				next = arg
			}
		case "/msg":
			dest, body, _ := strings.Cut(arg, " ")
			if !validTarget(dest) || body == "" {
				return invalid()
			}
			m.Command = irc.PRIVMSG
			m.Params = []string{dest, body}
		case "/part":
			if arg == "" {
				arg = target
			}
			if !validTarget(arg) {
				return invalid()
			}
			m.Command = irc.PART
			m.Params = []string{arg}
			if strings.EqualFold(target, arg) {
				next = ""
			}
		case "/quit":
			m.Command = irc.QUIT
			if arg != "" {
				m.Params = []string{arg}
			}
		default:
			return invalid()
		}
	} else {
		if target == "" {
			return invalid()
		}
		m.Command = irc.PRIVMSG
		m.Params = []string{target, line}
	}
	if irc.InputTooLong(m.String()) {
		return nil, target, errors.New("IRC line too long")
	}
	return m, next, nil
}
