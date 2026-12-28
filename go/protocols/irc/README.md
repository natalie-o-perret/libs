# go-irc

[![CI](https://github.com/natalie-o-perret/libs/actions/workflows/go-ci.yml/badge.svg)](https://github.com/natalie-o-perret/libs/actions/workflows/go-ci.yml)
[![Go Reference](https://pkg.go.dev/badge/github.com/natalie-o-perret/libs/go/protocols/irc.svg)](https://pkg.go.dev/github.com/natalie-o-perret/libs/go/protocols/irc)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Contributing](https://img.shields.io/badge/contributing-guide-blue)](CONTRIBUTING.md)

A client, server, and bouncer implementation for IRC in Go.

> Full IRC protocol client & server library - IRC bouncer - XDCC file transfers - IRCv3 - pure Go - no CGo.

[Ecosystem comparison](../../../docs/ecosystem/go.md#protocolsirc)

## Features

| Layer                   | What you get                                                                                        |
|-------------------------|-----------------------------------------------------------------------------------------------------|
| **`irc/`**              | RFC 1459 + RFC 2812 message parsing/formatting, IRCv3 message tags, mode change parsing             |
| **`client/`**           | Full IRC client with IRCv3 CAP negotiation, SASL (PLAIN / EXTERNAL / SCRAM-SHA-256 / SCRAM-SHA-512) |
| **`client/dcc/`**       | DCC SEND / RECV with 4-byte ACKs, resume, passive DCC (port 0 + token)                              |
| **`client/xdcc/`**      | XDCC pack list parsing (iroffer/SysReset formats), `XDCC SEND #n`, bot pack serving                 |
| **`client/sasl/`**      | SASL PLAIN, EXTERNAL, SCRAM-SHA-256, SCRAM-SHA-512                                                  |
| **`server/`**           | Full ircd: channel modes, user modes, WHOIS/WHO/WHOWAS, OPER/KILL, WALLOPS, IRCv3                   |
| **`server/mode/`**      | Channel and user mode set management with list modes (+b/+e/+I)                                     |
| **`bouncer/`**          | Multi-upstream multi-downstream IRC bouncer with history replay and cap bridging                    |
| **`bouncer/history/`**  | Memory and SQLite stores, queryable by time window                                                  |
| **`config/`**           | TOML config loading with validation and defaults                                                    |
| **`internal/ringbuf/`** | Generic thread-safe ring buffer                                                                     |

### IRCv3 capabilities advertised by the server

`server-time` · `message-tags` · `batch` · `draft/chathistory` · `echo-message` ·
`multi-prefix` · `userhost-in-names` · `no-implicit-names` · `away-notify` ·
`extended-join` · `extended-monitor` · `setname` · `cap-notify` · `invite-notify` ·
`account-tag` · `account-notify` · `chghost` · `labeled-response` · `standard-replies`

With configured accounts and TLS, the server also advertises `sasl=PLAIN`. A configured strict transport policy adds `sts`.
This covers the stable IRCv3 capabilities recognised by Ergo. Ergo additionally implements many experimental and vendor caps.

Capabilities are negotiated per connection and rendered per recipient. The client also supports dynamic `CAP NEW` negotiation
and SASL PLAIN, EXTERNAL, SCRAM-SHA-256, and SCRAM-SHA-512 when the upstream server advertises them.

## Comparison with existing frameworks

This project combines protocol primitives, client, server, bouncer, and XDCC tooling in one repository. The table below
shows how `go-irc` stacks up against the most commonly used Go IRC libraries and tools.

| Project                                              | Protocol parsing | IRC client | IRC server       | Bouncer          | DCC / XDCC | SASL                               | IRCv3 caps | Pure Go  |
|------------------------------------------------------|------------------|------------|------------------|------------------|------------|------------------------------------|------------|----------|
| **go-irc** (this repo)                               | yes              | yes        | yes              | yes              | yes        | PLAIN, EXTERNAL, SCRAM-SHA-256/512 | extensive  | yes      |
| [`go-ircevent`](https://github.com/thoj/go-ircevent) | partial          | yes        | no               | no               | no         | no                                 | limited    | yes      |
| [`girc`](https://github.com/lrstanley/girc)          | yes              | yes        | no               | no               | no         | PLAIN                              | moderate   | yes      |
| [`Ergo (ergo)`](https://github.com/ergochat/ergo)    | yes              | no         | yes (production) | no               | no         | several                            | extensive  | yes      |
| [`soju`](https://codeberg.org/emersion/soju)         | yes              | no         | no               | yes (production) | no         | several                            | extensive  | yes      |
| [`ZNC`](https://znc.in)                              | yes              | no         | no               | yes (production) | no         | several                            | limited    | no (C++) |

### Notes on each alternative

**[`go-ircevent`](https://github.com/thoj/go-ircevent)** is a well-known event-driven IRC client. It offers a simple
callback-based API and handles basic IRC connection management, but has no server, bouncer, DCC transfer, or SASL
support beyond the basics.

**[`girc`](https://github.com/lrstanley/girc)** is a modern, ergonomic IRC client library with a focus on extensibility
and clean API design. It handles IRCv3 CAP negotiation and some SASL mechanisms, but is limited to the client layer.
There is no server, bouncer, or file-transfer support.

**[Ergo (`ergochat/ergo`)](https://github.com/ergochat/ergo)** is a production-grade IRC server implementing many modern
IRCv3 extensions and targeting real-world deployments. It is a server binary rather than a reusable library, so
embedding or extending it requires more effort. It has no client or DCC/XDCC components.

**[`soju`](https://codeberg.org/emersion/soju)** is a production IRC bouncer written in Go, maintained by the IRCv3
working group contributors. It is feature-rich and battle-tested as a standalone service but is not designed to be
embedded as a library. It has no IRC server or file-transfer support.

**[ZNC](https://znc.in)** is the most widely deployed IRC bouncer. It is written in C++ and highly extensible through a
module system. `go-irc` trades the ecosystem maturity of ZNC for a pure-Go embeddable bouncer you can use directly in
your application.

If you only need one layer, a specialized project is often the best fit. If you want one Go module that spans the full
IRC stack (protocol primitives, client, server, bouncer, DCC/XDCC), `go-irc` is designed for that use case.

## Binaries

| Binary     | Description                  |
|------------|------------------------------|
| `cmd/ircd` | Standalone IRC server        |
| `cmd/ircb` | IRC bouncer (ZNC/soju-style) |
| `cmd/irc`  | Interactive chat client      |
| `cmd/ircx` | XDCC downloader CLI          |

### Build

```bash
go build ./cmd/ircd   # -> ./ircd
go build ./cmd/ircb   # -> ./ircb
go build -o bin/irc ./cmd/irc
go build ./cmd/ircx   # -> ./ircx
```

### Quick-start: ircd

```bash
./ircd                            # runs on 127.0.0.1:6667 with built-in defaults
./ircd -config ircd.toml          # use config file
```

Example `ircd.toml`:

```toml
[server]
name    = "irc.example.com"
network = "ExampleNet"
tls_listen = ":6697"
tls_cert_file = "cert.pem"
tls_key_file = "key.pem"
motd    = "Welcome to ExampleNet!\nHave fun."

[[server.oper]]
name     = "admin"
password = "$2a$10$..."   # bcrypt hash of your oper password

[[server.account]]
name     = "alice"
password = "$2a$10$..."   # bcrypt hash used by SASL PLAIN
host     = "alice.users.example.com"

[server.sts]
port      = 6697
duration  = "4320h"
preload   = false
hostnames = ["irc.example.com"]
```

### Local chat and replay

Run `make bins` in this directory. Start `bin/ircd` in one terminal without a config file.
It listens on loopback. A missing explicit `-config` path is an error.
Save this local example as `ircb.toml.local` and start `bin/ircb -config ircb.toml.local`
in a second terminal. Replace the disposable password before use.

```toml
[bouncer]
listen = "127.0.0.1:6668"

[[bouncer.user]]
name = "guest"
password = "demo-pass"

[[bouncer.network]]
name = "local"
server = "127.0.0.1:6667"
nick = "alice"
channels = ["#chat"]
auto_connect = true

[bouncer.history]
backend = "sqlite"
dsn = "history.sqlite"
limit = 500
```

Open two more terminals for Alice and Bob.

```sh
IRC_PASSWORD='guest/local:demo-pass' bin/irc -server 127.0.0.1:6668 -nick alice
bin/irc -nick bob -channel '#chat'
```

Type `/target #chat` as Alice and send a line. Use `/quit` to detach, send a line
as Bob, then restart Alice to see recent history. Use `/msg alice hello` for direct
messages. The client also supports `/join #channel`, `/part`, `/nick name` and
`/target nick`. Add `-tls` for a TLS listener. The client reads PASS from
`IRC_PASSWORD`. A server with `[server].password` requires a matching PASS.
Set `password` under `[[bouncer.network]]` for a protected upstream.

- All bouncer users share each configured upstream identity and its history.
  Use separate instances and files for unrelated users. A bcrypt hash is accepted
  in `[[bouncer.user]].password`. Use a private directory for configs and history.
- Use TLS for remote clients and remote upstreams. The configuration below
  keeps both connections encrypted.
- With `auto_connect = false` the first authenticated attach starts the upstream.
  Detaching leaves it running. Lost connections retry after 15 seconds.
- History defaults to memory. SQLite keeps a bounded backlog per network and
  target across restarts. Private chat targets are also restored.
  The bouncer saves confirmed nickname changes and memberships, removes
  parted or kicked channels and waits for a new JOIN before channel replay.
  Configured auto-joins still apply on every connection. Channel keys are
  never saved. A reattached client without a device ID or
  CHATHISTORY receives up to 50 recent messages per active target, including
  previously seen messages. Unmarked CHATHISTORY clients request the windows they need.

### Multiple networks and devices

Add a `[[bouncer.network]]` block for each upstream identity in the same process.
Give each a unique, stable name. History is keyed by name, so avoid reusing one
for an unrelated endpoint. Select a network with `PASS user/network:password`.

```sh
IRC_DEVICE_ID=phone IRC_PASSWORD='guest/local:demo-pass' bin/irc -server 127.0.0.1:6668 -nick alice
```

Set a different ID on each device. Other clients can send `USER device-phone 0 * :Alice`.
IDs use 1 to 32 ASCII letters, digits, underscores or hyphens and are case-sensitive.
Each account can register up to 64 IDs per network. A second live connection
using the same ID is refused. An ID is a label, not a credential.

New IDs receive up to 50 retained messages per active target. Returning IDs
receive up to 50 missed messages per target, even with CHATHISTORY enabled.
Explicit history requests remain available. A successful socket write advances
that device's position, which does not guarantee display. SQLite preserves
positions across restarts. Memory storage resets them on exit.

### TLS on both connections

For TLS only, set `tls_listen` and omit `listen`. Neither daemon opens an
implicit plaintext port in this mode. To also accept local plaintext, specify
a loopback `listen` explicitly. The server example above uses TLS only.
For the bouncer, make these changes to the corresponding sections above.

```toml
[bouncer]
tls_listen = ":6698"
tls_cert = "bouncer-chain.pem"
tls_key = "bouncer-key.pem"

[[bouncer.network]]
name = "local"
server = "irc.example.com:6697"
nick = "alice"
tls = true
tls_ca_file = "server-ca.pem"
auto_connect = true
```

Connect with `IRC_PASSWORD` set to the bouncer credentials.

```sh
bin/irc -server bouncer.example.com:6698 -tls -ca-file bouncer-ca.pem -nick alice
```

Omit `tls_ca_file` and `-ca-file` for system trust. A supplied PEM bundle
replaces system trust for that connection. Each certificate must cover the
address used to dial. A CA setting without TLS fails at startup.

Keep each SQLite file in a private directory. Use a fresh database if a network
name is reassigned to another person or server. Saved nicknames and memberships
require the original server and configured nick, but message history uses the
network name. A keyed or invite-only channel may need a manual rejoin.

Run `make bins && python3 integration/chat.py` with OpenSSL installed. The test
runs all three programmes with plaintext loopback and with TLS on both hops.
It checks private trust, login, nickname changes, rejoin and direct and
channel replay after a restart with an unchanged configuration.

### Quick-start: ircx (XDCC downloader)

```bash
# Download pack #42 from a bot
./ircx -server irc.rizon.net:6667 -nick mynick -channel "#channel" \
       -bot "XDCC_Bot" -pack 42 -dest ./downloads

# List all available packs from a bot
./ircx -server irc.rizon.net:6667 -nick mynick \
       -bot "XDCC_Bot" -list
```

## Library usage

### Parsing IRC messages

```go
import "github.com/natalie-o-perret/libs/go/protocols/irc/irc"

msg, err := irc.Parse(":nick!user@host PRIVMSG #go :Hello world")
fmt.Println(msg.Command) // PRIVMSG
fmt.Println(msg.Prefix.Nick) // nick
fmt.Println(msg.Trailing()) // Hello world
fmt.Println(irc.Format(msg)) // back to wire format
```

### Connecting a client

```go
import (
"github.com/natalie-o-perret/libs/go/protocols/irc/client"
"github.com/natalie-o-perret/libs/go/protocols/irc/client/sasl"
"github.com/natalie-o-perret/libs/go/protocols/irc/irc"
)

c := client.New(client.Config{
Addr:     "irc.libera.chat:6667",
Nick:     "mynick",
User:     "mynick",
RealName: "My Name",
SASL:     &sasl.Plain{Username: "mynick", Password: "hunter2"},
})

c.On("001", func (cl *client.Client, msg *irc.Message) {
cl.Sendf(irc.JOIN, "#go")
})

c.On(irc.PRIVMSG, func (cl *client.Client, msg *irc.Message) {
fmt.Printf("<%s> %s\n", msg.Prefix.Nick, msg.Trailing())
})

if err := c.Connect(); err != nil {
log.Fatal(err)
}
```

### XDCC download

```go
import (
"github.com/natalie-o-perret/libs/go/protocols/irc/client"
"github.com/natalie-o-perret/libs/go/protocols/irc/client/dcc"
"github.com/natalie-o-perret/libs/go/protocols/irc/irc"
)

manager := dcc.NewManager()

c := client.New(client.Config{Addr: "irc.rizon.net:6667", Nick: "mynick"})

c.On("001", func (cl *client.Client, _ *irc.Message) {
cl.Sendf(irc.PRIVMSG, "XDCC_Bot", "XDCC SEND #1")
})

c.On(irc.PRIVMSG, func (cl *client.Client, msg *irc.Message) {
cmd, args, ok := dcc.DecodeCTCP(msg.Trailing())
if !ok || cmd != "DCC" {
return
}
req, _ := dcc.ParseSendRequest(args[5:]) // strip "SEND "
sess, _ := manager.Receive(req, "./downloads")
go func () {
if err := sess.Wait(); err != nil {
log.Println("transfer error:", err)
}
fmt.Println("done:", sess.Filename)
}()
})
```

### Embedding the server

```go
import "github.com/natalie-o-perret/libs/go/protocols/irc/server"

srv := server.New(server.Config{
Name:    "irc.local",
Network: "LocalNet",
Listen:  ":6667",
MOTD:    "Hello!",
})
log.Fatal(srv.ListenAndServe())
```

## Architecture

```text
go-irc/
├── irc/                    # Pure protocol: message parsing, numerics, caps, modes
├── internal/ringbuf/       # Generic thread-safe ring buffer
├── client/                 # IRC client library
│   ├── sasl/               #   PLAIN, EXTERNAL, SCRAM-SHA-256/512
│   ├── dcc/                #   DCC SEND/RECV with resume + passive DCC
│   └── xdcc/               #   XDCC pack lists, downloading, bot serving
├── server/                 # IRC server (ircd)
│   └── mode/               #   Channel / user mode sets
├── bouncer/                # IRC bouncer
│   └── history/            #   History storage (memory ring buffer)
├── config/                 # TOML config loader
└── cmd/
    ├── ircd/               # IRC server binary
    ├── irc/                # Interactive terminal client
    ├── ircb/               # IRC bouncer binary
    └── ircx/               # XDCC CLI downloader
```

### Bouncer internals

```text
                ┌─────────────────────────────┐
                │          Bouncer             │
                │                             │
  IRC client -->│  DownstreamSession          │
  IRC client -->│  DownstreamSession   ------->  UpstreamSession --> libera.chat
  IRC client -->│  DownstreamSession          │    (client.Client)
                │                             │
                │  history.Store (memory)     │
                └─────────────────────────────┘
```

- Each downstream authenticates with `PASS user/network:password`
- The bouncer keeps the upstream connection alive even when all downstreams disconnect
- New downstreams receive an instant channel state replay (JOIN + NAMES + TOPIC) plus the last 50 messages per channel
- IRCv3 `server-time` tags are added to replayed messages

## Dependencies

| Package                      | Purpose                                           |
|------------------------------|---------------------------------------------------|
| `github.com/BurntSushi/toml` | TOML config parsing                               |
| `golang.org/x/crypto`        | bcrypt (oper passwords) + PBKDF2 (SCRAM SASL)     |
| `modernc.org/sqlite`         | Optional SQLite history backend (pure Go, no CGo) |

## License

MIT - see [LICENSE](LICENSE).
