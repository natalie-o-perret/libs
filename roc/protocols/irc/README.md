# irc

IRC library, client, server and bouncer for Roc 0.1.0.
See [multiple upstreams and per-device history](SESSIONS.md),
[TLS for remote connections](#tls-for-remote-connections) and
[Persistent bouncer history](#persistent-bouncer-history) for deployment options.
See [Run the three apps](#run-the-three-apps) for an interactive chat and replay example.

[Ecosystem comparison](../../../docs/ecosystem/roc.md#protocolsirc)

## Irc

Parses and formats IRC lines (RFC 1459, RFC 2812), with IRCv3 message tags.
The rest lives in namespaces under `Irc`: `Irc.Modes`, `Irc.History`, `Irc.Sasl`, `Irc.Ctcp`, `Irc.Dcc` and `Irc.Xdcc`.

```roc
import irc.Irc

Irc.parse("@msgid=abc :nick!user@host PRIVMSG #roc :hello world\r\n")
# Ok({
#   tags: { "msgid": "abc" },
#   prefix: Prefix({ nick: "nick", user: "user", host: "host" }),
#   command: "PRIVMSG",
#   params: ["#roc", "hello world"],
# })

Irc.format({ tags: Dict.empty(), prefix: NoPrefix, command: "PRIVMSG", params: ["#roc", "hi there"] })
# "PRIVMSG #roc :hi there"
```

Commands are uppercased on parse, tag values are unescaped, and a trailing CR/LF is ignored.
`format` writes server tags before client-only `+` tags, and adds the `:` to the last param only when it needs one.
`Irc.input_too_long` checks a received line against the 4094-byte tag and 510-byte message limits.

### Client session

`Irc.Client` is a pure session, not a TCP client:

```roc
session = Irc.Client.start({ nick: "nick", user: "user", real_name: "Real Name" })?
# session.send: NICK and USER lines, without CRLF
next = Irc.Client.receive(session.state, ":server 001 nick :Welcome")?
Irc.Client.send(next.state, "JOIN", ["#roc"])?
```

The caller opens the transport, writes `send` lines in order with CRLF, and feeds
complete received lines to `receive`. PING replies work during registration too.
Welcome numerics supply the accepted nickname, self NICK messages update it,
and ERROR closes the session. Call `disconnect` on transport EOF or failure.
Do not reuse a session after a failed write, which may have sent a partial line.

Session boundaries reject CR/LF/NUL injection, malformed commands, more than 15
parameters and oversized lines. The older `Irc.parse` stays permissive.
Nicknames and comparisons use RFC 1459 ASCII rules. Server-advertised nickname
limits and CASEMAPPING are not negotiated yet. CAP, SASL, reconnect policy and
socket buffering remain outside this initial client session.

### Server session

`Irc.Server` handles one downstream registration and dispatches validated
commands. It is not a standalone ircd, and does not own users or channels.

Start with `Irc.Server.start("bouncer.local")`, then call `receive(state, line)`.
Each result contains the next `state`, local `send` lines, `forward` lines for
the application, and `auth`: either `NoAuth` or `Verify(password)`.
Verify credentials outside the session and call `authorise(state, accepted)`.
Never log the `Verify` payload. No password is retained in session state.
The host must use a secure transport and an appropriate credential verifier.

Welcome requires successful authentication, NICK, USER and completion of any
CAP negotiation. This initial session advertises no capabilities and NAKs requests.
PING stays local. QUIT closes only this session, without forwarding upstream.
Client prefixes are rejected and tags are stripped from forwarded commands.
Nick uniqueness, routing, channel permissions, registration deadlines and rate
limits belong to the embedding application, not this single-session helper.

Run the Roc-only client/server test over ephemeral loopback TCP sockets from `roc/`.

```sh
roc protocols/irc/tests/sessions.roc
```

### Bouncer core

`Irc.Bouncer` manages one upstream identity. For a single downstream socket,
use the original attach and detach API.

```roc
started = Irc.Bouncer.start({ nick: "nick", user: "user", real_name: "Name" }, "bouncer.local", 100)?
# Write started.upstream to the upstream connection, adding CRLF.
welcomed = Irc.Bouncer.upstream(started.state, ":server 001 nick :Welcome")?
attached = Irc.Bouncer.attach(welcomed.state)?
# Feed client lines to Bouncer.downstream. Verify its auth request externally,
# then call Bouncer.authorise(state, accepted).
```

Outputs contain the next `state`, `upstream` and `downstream` lines without CRLF,
an `auth` request, and `close` for the downstream transport. Apply outputs in
order. On a write failure, drop that connection rather than retrying a possibly
partial line. Call `detach` for downstream EOF, `disconnect` for upstream EOF.
Keep servicing the upstream even while detached, including PING/PONG.

Only successful downstream registration receives live traffic or replay.
The upstream nickname is authoritative. QUIT detaches the client without
quitting upstream. Incoming PRIVMSG/NOTICE history has one global message-count
bound, including private messages. Zero disables history. Reattachment replays
recent messages, so messages already seen can repeat. Outgoing messages are only
recorded if the upstream echoes them. The standalone app can persist this
history. The pure state machine has no file I/O or delivery cursor.

Confirmed self JOIN/PART/KICK events track joined channels using RFC 1459 case
mapping. Reattachment restores self JOINs and requests fresh NAMES and TOPIC
from upstream rather than maintaining a potentially stale member/mode cache.
No capabilities are advertised downstream, and tags are stripped in both directions.

For simultaneous clients, call `shared_start(welcomed.state)` once. Allocate a
distinct U64 ID for each socket and use `shared_attach(state, id)`. Route input
through `shared_downstream(state, id, line)` and answer each credential check
with `shared_authorise(state, id, accepted)`. Call `shared_upstream(state, line)`
once per server line. Each output carries one updated state, upstream commands
and a list of `{ id, lines }` deliveries. After sending final replies, close
sockets removed from `state.sessions`. Call `shared_detach(state, id)` on EOF.

The embedding application handles transport, credentials, connection limits
and reconnects. CAP negotiation and SASL remain outside these helpers.

### Channel routing

`Irc.Room` routes up to 64 registered users across multiple public channels.
Authenticate with `Irc.Server` before calling
`Room.add(state, connection_id, nick)`, then feed its `forward` lines to
`Room.receive`. Results contain the next state and `{ id, line }` deliveries.
Call `Room.remove` on disconnect to notify peers sharing any channel.

Each member may join 32 channels. Send one JOIN or PART per channel.
Channel names start with `#`, `&`, `+` or `!` and have a 50-byte limit.
Nicknames have a 24-byte limit. Both use RFC 1459 case mapping.
Member records now hold a `channels` list of canonical names in place of
the former `joined` flag. Initialise room state with `Room.empty`.

Members can change the channel TOPIC (up to 300 bytes). The server discards
a topic when the last member leaves. NAMES splits large replies into several
353 lines. NICK and QUIT reach each shared peer once, even across multiple
channels. PRIVMSG and NOTICE support channels and direct recipients.
A missing PRIVMSG recipient gets a 401 reply. Undeliverable NOTICE is silent.
Channel modes, operators and server links remain outside this server's scope.

### Server-owned sessions

`Irc.ServerSessions` keeps authenticated logical identities separate from socket
IDs. Call `attach(state, connection_id, Account(account_id), requested_nick)`
only after external authentication. It returns the accepted nickname and replay
lines, with the original nickname and channel membership on reattachment.
Only one connection can attach to an account at a time.

`receive` routes validated room commands and returns deliveries addressed to
connection IDs, never internal member IDs. `detach` preserves account state
without broadcasting QUIT. `logout` releases the nickname, channel membership
and that account's history. `Transient` owners retain the old disconnect cleanup.

Recent incoming PRIVMSG/NOTICE history is bounded to 100 messages per account.
Replay restores JOIN/NAMES/TOPIC from the authoritative room state, followed by
recent messages. Already seen messages can repeat, and older messages are evicted.
No credentials, sockets, clock, durable storage or upstream connection live in
this pure core. Dormant sessions still count towards the room's 64-member bound.

## Run the three apps

Build on the machine that will run the apps. The build selects a native
target from the five architectures supplied by basic-cli 0.28.1. Install
Roc 0.1.0, Rust with rustup, curl, Git and zstd or 7-Zip.

| System | Processors | Additional build tools |
| --- | --- | --- |
| Linux | x86-64, ARM64 | C toolchain and musl-tools |
| macOS | Intel, Apple Silicon | Xcode command line tools |
| Windows | x86-64 | Git Bash, MSVC build tools, Windows SDK, Zig 0.17.0 and Python 3 for the platform compiler adapter |

Run these commands from `roc/` in Bash (Git Bash on Windows).
On Linux, add the musl target for your CPU with
`rustup target add --toolchain 1.97.1 x86_64-unknown-linux-musl` or
`rustup target add --toolchain 1.97.1 aarch64-unknown-linux-musl`
between the install and build commands below.

```sh
rustup toolchain install 1.97.1 --profile minimal --component llvm-tools-preview
RUSTUP_TOOLCHAIN=1.97.1 bash protocols/irc/native/build.sh
```

All three binaries contain the TLS implementation. On Windows they have an
`.exe` suffix. CI builds and runs a two-device mutual TLS test on each target.
To repeat it, run `python3 protocols/irc/tests/native_tls.py ./irc-server ./irc-client ./irc-bouncer`
with OpenSSL on PATH. On Windows use `python` and include the `.exe` suffixes.

The script verifies the two Roc package archives and the basic-cli 0.28.1
source revision. It builds the host with Cargo's locked dependency versions
and links rustls into each app. The patch extends the host's socket I/O while
keeping the Roc platform ABI and existing connection handles. No extra process
is needed. A plain `roc build` uses the stock platform and supports loopback
TCP only. Use the script above for [TLS](#tls-for-remote-connections).

Run each of the following commands in its own terminal. The public tokens
are disposable test fixtures. Replace them with private random tokens of
16-128 UTF-8 bytes for local use. Keep the two credentials separate.

```sh
# 1. Start the server.
IRC_PASSWORD=local-test-token ./irc-server 6667

# 2. Keep the upstream nickname alice connected.
IRC_UPSTREAM_PASSWORD=local-test-token IRC_PASSWORD=private-chat-token ./irc-bouncer 6668 6667 alice

# 3. Connect through the bouncer.
IRC_PASSWORD=private-chat-token ./irc-client 6668 frontend --interactive

# 4. Connect Bob directly to the server.
IRC_PASSWORD=local-test-token ./irc-client 6667 bob --interactive
```

Both clients join `#roc`. Send a message from Alice, then type `/quit` there.
In Bob's terminal, type `/msg alice welcome back`. Run command 3 again.
Alice keeps her nickname and receives Bob's message.

### Interactive client

Start with `--interactive '#chat'` to select a channel. The default is `#roc`.
Use `/join #other` to join and select another channel for plain text.
`/part` leaves the selected channel and `/join` rejoins it. `/part #other`
targets a specific channel. Try `/msg nick text` or `/msg #other text`,
`/names`, `/topic`, `/topic new topic`, `/nick name` and `/help`.
Start with `//` to send a literal slash. Use `/quit` or EOF to detach.
A final unterminated line is sent on EOF.

Interactive mode polls the socket while a helper copy of the client reads
stdin. Input can arrive in fragments, including split UTF-8. The client
rejects malformed or oversized input. It reserves 40 of the 510 IRC bytes
for the server's prefix. Incoming lines are quoted and escaped. The helper
is closed on exit. When running from source, keep `roc` on PATH.

### Scripted client and server

```sh
IRC_PASSWORD=local-test-token ./irc-client 6667 carol 'JOIN #roc' 'PRIVMSG #roc :hello all' QUIT
```

The server prints `LISTEN <port>`. Port zero selects a free port on the configured address.
It caps all accepted connections at 64, registration at 10 seconds, and idle
sessions at 60 seconds with a PING after 30 seconds. Failed peers are removed
without terminating the other sessions. Transport writes have a 2-second bound.

The client sends its command arguments after welcome, handles PING/PONG and
waits for EOF after QUIT. Without QUIT it receives until disconnect or Ctrl-C.
Scripted mode also quotes and escapes received lines.

### Server-owned accounts

For separate accounts, set `IRC_ACCOUNTS` on the server to newline-separated
`name=token` entries, and set `IRC_PASSWORD=name:token` on each client.
Names use lowercase ASCII letters, digits, `_` and `-`, at most 32 bytes.
Tokens must be distinct, 16-128 bytes, with `name:token` fitting 128 bytes.
At most 64 accounts and one connection per account are allowed.
Unknown accounts, wrong tokens and duplicate account logins get the same refusal.
An invalid `IRC_ACCOUNTS` fails startup, it never falls back to the shared token.
Without that variable the original shared `IRC_PASSWORD` mode is unchanged.
The server accepts random tokens directly. Keep the environment private.

Account mode includes the bouncer behaviour inside the server, without a proxy
connection. QUIT, EOF, timeouts and write failures detach the socket but keep the
account's nickname, channel membership and 100-message recent incoming history.
Reconnect with the same account credentials to resume, even if the new client
requests a different nickname. Another account cannot claim a retained nickname.

The local `LOGOUT` command takes no arguments and ends only the authenticated
connection's logical session. It releases that nickname and deletes its recent
history. It is an application command, not an advertised IRCv3 capability.
Shared-token mode remains transient, so QUIT still removes its member normally.
Server restarts lose all session state. Recent replay can duplicate messages
already seen and does not guarantee delivery beyond its 100-message bound.

For example, set `IRC_ACCOUNTS` to `alice=alice-test-token` on the server and
`IRC_PASSWORD=alice:alice-test-token` on a client. Those public fixtures are for
local testing only. Start the server normally, then reconnect the client after
QUIT without running `apps/bouncer.roc`. Keep the standalone bouncer for other
servers that do not provide persistent sessions themselves.

### Standalone bouncer

Use `./irc-bouncer --networks` to run up to eight identities in one process.
[Configure an independent listener, credentials and history per network](SESSIONS.md).
Set `IRC_DEVICE_ID` in the client to resume only missed messages on that device.
Without a label, each attachment receives the retained incoming history.

Each network shares one upstream connection between devices. Set
`IRC_CLIENT_LIMIT` to a number from 1 to 64 (default 16). Clients still
registering count towards this limit. Each device authenticates
independently. Registered clients share the upstream nickname, channels and
incoming traffic. PRIVMSG and NOTICE sent by one device also reach its
siblings, except for self-addressed chat delivered by the server. PING, authentication replies and login history stay local to the
requesting client. A failed login, DETACH, QUIT or dropped socket affects
only that device. Downstream writes time out after 250 ms.

Set `IRC_PASSWORD` for clients attaching to the bouncer and
`IRC_UPSTREAM_PASSWORD` for its connection to the server. An account login
uses `name:token` upstream. When `IRC_UPSTREAM_PASSWORD` is absent, TLS connections
send no PASS. Plain loopback connections retain the original `IRC_PASSWORD`
fallback. An empty or invalid value fails startup.

Reattachment authenticates again and restores joined channels. Without
`IRC_HISTORY_FILE`, stopping the bouncer loses this in-memory state.

In single-network mode, after a registered upstream disconnects, the bouncer
keeps its listener, attached clients and recent history. It reconnects at most six
times, waiting 100, 200, 400, 800, 1600 and 1600 ms before those attempts.
Connection and registration timeouts are additional. While retrying, it
pauses frontend I/O. It authenticates again with its last accepted nickname
and rejoins previously confirmed channels. Each JOIN takes effect after
the new upstream confirms it.

The bouncer never retries an interrupted chat write. Messages during an
outage can be lost. Explicit IRC ERROR, registration refusal, a changed
welcome nickname on reconnect or exhausted retries stop the bouncer.
The first connection at startup must succeed.

### Persistent bouncer history

Set `IRC_HISTORY_FILE` for the standalone bouncer to keep the last accepted
nickname, confirmed channels and up to 100 incoming PRIVMSG/NOTICE lines.
Use a private directory and a separate file for each account and network.
Supply both passwords through your environment. For example, with the
server listening on local port 6667, start the bouncer like this.

```sh
mkdir -m 700 irc-state
IRC_HISTORY_FILE=irc-state/alice ./irc-bouncer 6668 6667 alice
```

Restart with the same file, upstream host, transport, port and original nickname. The bouncer
authenticates upstream, requests its saved nickname, rejoins the channels
and replays history after downstream authentication. Changing credentials
does not clear the file. Existing IPv4 loopback snapshots still work with the same plaintext endpoint.
Use a separate history file when migrating from a local relay to native TLS.

The snapshot is plaintext and contains no login credentials. Treat chat as
sensitive. Only one process should own a file. Changes go to a new owner-only
file in the same directory, then replace the old snapshot by rename.
The bouncer rejects symlinks, non-regular files, snapshots over 64 KiB,
invalid UTF-8, mismatched identities or counts and non-chat replay records.
It stops on read or write failure. Preserve a damaged file for inspection
and choose a new path to start fresh. This feature covers process restarts.
Power-loss durability and exactly-once delivery are outside its scope.
Server-owned accounts still reside in memory.

### TLS for remote connections

Raw TCP defaults to `127.0.0.1` and is limited to that address and `::1`.
Configure each TLS leg independently. Supply passwords through the environment
as above. Use PEM certificate chains with the leaf first and unencrypted PEM
keys readable only by the service account.

```sh
# Server or bouncer listener. Set IRC_CLIENT_CA to require client certificates.
IRC_LISTEN_HOST=0.0.0.0 IRC_TLS_CERT=server.pem IRC_TLS_KEY=server.key \
  IRC_CLIENT_CA=clients.pem ./irc-server 6697

# Client connecting directly to the server with mutual TLS.
IRC_UPSTREAM_TLS=true IRC_UPSTREAM_HOST=irc.example.org IRC_UPSTREAM_CA_FILE=roots.pem \
  IRC_UPSTREAM_CERT=client.pem IRC_UPSTREAM_KEY=client.key ./irc-client 6697 bob --interactive

# Bouncer with TLS on both legs. Devices authenticate with IRC_PASSWORD.
IRC_LISTEN_HOST=0.0.0.0 IRC_TLS_CERT=bnc.pem IRC_TLS_KEY=bnc.key \
  IRC_UPSTREAM_TLS=true IRC_UPSTREAM_HOST=irc.example.org IRC_UPSTREAM_CA_FILE=roots.pem \
  IRC_UPSTREAM_CERT=client.pem IRC_UPSTREAM_KEY=client.key ./irc-bouncer 6698 6697 alice
```

The listener uses TLS whenever its certificate and key are present.
Set `IRC_UPSTREAM_TLS=true` to dial with TLS. The client verifies the
DNS name or IP against the certificate and trusts the bundled WebPKI roots
unless `IRC_UPSTREAM_CA_FILE` supplies a replacement trust store.
Omit both upstream identity files when the server does not require mutual TLS.
TLS 1.2 and 1.3 are supported. Invalid settings or verification failures
stop the connection without retrying in plaintext. STARTTLS is unsupported.

### Integration tests

After building the programs above, run the executable test. It checks all
three together, including separate credentials, input split mid-character,
direct messages while the client is offline and successful reattachment.
A local TCP peer drops two connections to check upstream recovery,
nickname retention, channel rejoin and history across the gap.

```sh
roc protocols/irc/tests/apps.roc -- ./irc-server ./irc-client ./irc-bouncer
python3 protocols/irc/tests/multi.py ./irc-server ./irc-bouncer
python3 protocols/irc/tests/parity.py ./irc-server ./irc-client ./irc-bouncer
```

The Python 3.11+ test drivers exercise the compiled applications. The second
test covers simultaneous logins, fan-out, detach, capacity and reconnect.
The third uses the OpenSSL CLI to create temporary
certificates and checks mutual TLS on both hops, rejection of untrusted peers,
multi-channel chat, offline replay across a process restart, invalid snapshots
and rejoin after an encrypted connection drops.

The recovery and server-owned persistence checks also run separately.

```sh
roc protocols/irc/tests/apps.roc -- --reconnect ./irc-bouncer
roc protocols/irc/tests/apps.roc -- ./irc-server
```

### Modes

```roc
Irc.Modes.parse("+o-v+b", ["nick", "other", "*!*@*"])
# [
#   { sign: Add, mode: 'o', arg: Arg("nick") },
#   { sign: Remove, mode: 'v', arg: Arg("other") },
#   { sign: Add, mode: 'b', arg: Arg("*!*@*") },
# ]

Irc.Modes.format(changes)
# { modes: "+o-v+b", args: ["nick", "other", "*!*@*"] }
```

Modes that take an arg (`o h v b e I q a k`, and `l` when added) consume the next one, and a missing arg becomes `NoArg`.

### Chat history

Answers IRCv3 `CHATHISTORY` requests from stored messages, oldest first.

```roc
Irc.History.select(entries, "BEFORE", ["msgid=d"], 2)
# Ok({ entries: [b, c], complete: False })

Irc.History.select(entries, "BETWEEN", ["timestamp=2026-09-08T12:00:00.000Z", "msgid=e"], 50)
```

Each entry is `{ time, msg }`, with `time` in the server-time format (`2026-09-08T12:00:00.000Z`).
`LATEST`, `BEFORE`, `AFTER`, `AROUND` and `BETWEEN` work as in the Go package, and an unknown `msgid` selects nothing.

### SASL

The PLAIN and EXTERNAL payloads, and the base64 `AUTHENTICATE` chunks both ways (IRCv3 SASL).

```roc
Irc.Sasl.params(Irc.Sasl.plain("", "jilles", "sesame"))
# ["AGppbGxlcwBzZXNhbWU="], one AUTHENTICATE line each

match Irc.Sasl.read(buffer, param) {
    More(next) => # keep `next`, more chunks are coming
    Done(challenge) => # the whole server challenge, decoded
    Abort => # send AUTHENTICATE *
}
```

Payloads are split into 400-character chunks, with a final `+` when the last one is exactly 400.
In the checkout, SASL imports `data.Base64` via `../../data/main.roc`.
The [bundle script](../../scripts/bundle.sh) includes the same module
inside the standalone archive under `dist/protocols/irc/`.

### CTCP and DCC

```roc
Irc.Ctcp.encode("ACTION", "waves")       # "\u(0001)ACTION waves\u(0001)"
Irc.Ctcp.decode(trailing)                # Ok({ command: "DCC", args: "SEND ..." })

Irc.Dcc.parse_send("file.txt 3232235777 1234 102400")
# Ok({ filename: "file.txt", host: "192.168.1.1", port: 1234, size: 102400, mode: Active })
```

`Irc.Dcc.parse_send` takes the IPv4 address as a number or an address as text, quoted filenames with spaces, and port `0` or a 5th token as passive DCC (`Passive(token)`).
`Irc.Dcc.format_send`, `format_resume` and `format_accept` write the args back.

### XDCC

```roc
Irc.Xdcc.parse_pack(" #3  12x  [45.6M]  some.movie.2024.mkv")
# Ok({ number: 3, gets: 12, size: Known(47815065), filename: "some.movie.2024.mkv" })

Irc.Xdcc.request(3)          # "XDCC SEND #3", to send to the bot
Irc.Xdcc.format_size(47815065) # "45.6M"
```

Pack lines follow iroffer's format. Sizes with an unreadable `[...]` come back as `Unknown`.
