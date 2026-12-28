# gleam_irc

IRC codecs, an interactive client, an authenticated daemon and a persistent
multi-network bouncer for Gleam's Erlang target. Version 0.1.0.

Use Gleam 1.19, Erlang/OTP 29, rebar3 and a C compiler. The SQLite driver
`esqlite` builds a native library even when you use in-memory history.

[Ecosystem comparison](../../../docs/ecosystem/gleam.md#gleam-protocolsirc)

## Run all three locally

In each terminal, start in `gleam-protocols/irc`. These examples use two
different throwaway secrets for a private loopback demo.

1. Start the server.

   ```sh
   printf '%s\n' 'name = "irc.local"' 'port = 6667' 'password_env = "SERVER_PASS"' > demo-irc.toml
   SERVER_PASS=demo-server IRC_CONFIG=demo-irc.toml gleam run -m gleam_irc/ircd
   ```

2. Start the bouncer and leave it running.

   ```sh
   IRC_LISTEN_PORT=16667 IRC_PASSWORD=demo-local \
     IRC_UPSTREAM_HOST=127.0.0.1 IRC_UPSTREAM_PORT=6667 IRC_UPSTREAM_TLS=false \
     IRC_UPSTREAM_NICK=alice IRC_UPSTREAM_PASSWORD=demo-server \
     gleam run -m gleam_irc/ircb
   ```

3. Attach with the interactive client.

   ```sh
   IRC_HOST=127.0.0.1 IRC_PORT=16667 IRC_TLS=false IRC_NICK=alice \
     IRC_PASSWORD=demo-local gleam run -m gleam_irc/ircx
   ```

Type `JOIN #chat`, then `DETACH`. In another terminal, connect directly to
port 6667 using `IRC_NICK=bob` and `IRC_PASSWORD=demo-server`. Type `JOIN #chat`
and `PRIVMSG #chat :hello Alice`. Repeat step 3 to see the missed message.
To try two simultaneous terminals, keep the first one attached and repeat
step 3 with `IRC_NICK=laptop`. Both terminals use the shared upstream identity
`alice`. Send `PRIVMSG #chat :from laptop` and check that it appears on the
other screen. Type `DETACH` in either terminal and keep chatting in the other.
Use Ctrl+C to stop the server and bouncer when finished.

## Run the daemon

Create `irc.toml`:

```toml
name = "irc.local"
port = 6667
password_env = "IRC_PASSWORD"

# Optional SASL PLAIN accounts and IRC operators.
# Values name environment variables, not passwords or password hashes.
[accounts]
alice = "IRC_ALICE_PASSWORD"

[operators]
admin = "IRC_ADMIN_PASSWORD"
```

Set the named secrets in your environment, then run:

```sh
IRC_CONFIG=irc.toml gleam run -m gleam_irc/ircd
```

The listener defaults to `127.0.0.1`. Port 0 selects an ephemeral port, printed
at startup. Authenticate using PASS before NICK/USER, or negotiate SASL PLAIN
using CAP. A valid account replaces the shared PASS requirement. Operator
credentials are separate and never grant registration on their own.

Secrets are converted to salted PBKDF2-SHA256 credentials with 210000 iterations.
Comparisons use constant-time digest comparison. Config errors never print
secret values. Empty secrets, unknown config keys and incorrectly typed values
are rejected. Config files are limited to 64 KiB. This schema does not accept
upstream Go TOML files or bcrypt hashes.

## TLS for the daemon and bouncer

By default both listeners accept plaintext on 127.0.0.1 only. They treat
loopback as trusted for password authentication. Do not forward these ports.
For any other bind address, both processes require TLS. Set
`IRC_LISTEN_HOST` to a numeric address, `IRC_TLS_CERT` to your PEM certificate
chain (leaf first) and `IRC_TLS_KEY` to the matching unencrypted PEM key.
Keep the key readable only by the service user. The listener accepts TLS 1.2
and 1.3 immediately on connection. Leave `IRC_LISTEN_HOST` unset for local TLS.

For example, set the secrets named in `irc.toml`, choose an address present on
the machine, and start the daemon with a certificate for `irc.example.org`.

```sh
IRC_LISTEN_HOST=192.0.2.10 IRC_CONFIG=irc.toml \
  IRC_TLS_CERT=/etc/irc/chain.pem IRC_TLS_KEY=/etc/irc/privkey.pem \
  gleam run -m gleam_irc/ircd
```

On the bouncer host, set independent `IRC_UPSTREAM_PASSWORD` and `IRC_PASSWORD`
secrets. Use a certificate for the bouncer's own name, here `bnc.example.org`.
The example uses a private certification authority. Omit the CA file options
to use system roots.

```sh
install -d -m 700 "$HOME/.local/state/ircb"
IRC_LISTEN_HOST=192.0.2.11 IRC_LISTEN_PORT=16697 \
  IRC_TLS_CERT=/etc/ircb/chain.pem IRC_TLS_KEY=/etc/ircb/privkey.pem \
  IRC_UPSTREAM_HOST=irc.example.org IRC_UPSTREAM_PORT=6667 \
  IRC_UPSTREAM_CA_FILE=/etc/ircb/server-ca.pem IRC_UPSTREAM_NICK=alice \
  IRC_STATE_FILE="$HOME/.local/state/ircb/alice.sqlite" \
  gleam run -m gleam_irc/ircb
```

On the client host, provide the bouncer password in `IRC_PASSWORD`.

```sh
IRC_HOST=bnc.example.org IRC_PORT=16697 IRC_NICK=alice \
  IRC_CA_FILE=/etc/irc/bouncer-ca.pem gleam run -m gleam_irc/ircx
```

The client and upstream bouncer link check certificate chains and peer
names. Use an IP subject alternative name when connecting by IP. Private
CA files replace the system roots for their respective connections.
An invalid certificate never triggers a plaintext retry.

## Server features

- PASS, NICK/USER registration and CAP negotiation. NICK and QUIT notifications
  reach shared peers once, even across multiple channels. Socket loss also sends
  QUIT and removes memberships. KILL closes the target socket.
- JOIN, comma-separated JOIN targets and keys, JOIN 0, PART, channel/private
  PRIVMSG and NOTICE. Both `#` and `&` channels use RFC1459 case folding.
- TOPIC, NAMES, LIST, KICK and INVITE with channel privilege checks.
- Channel modes `n`, `t`, `i`, `m`, `s`, `k`, `l`, `o`, `v`, and `b`. Ban masks
  support `*` and `?`. Only members can query channel modes and bans. Keys are
  revealed only to members. Unsupported modes return an error.
- WHOIS, exact-nick/channel WHO, bounded WHOWAS, AWAY, USERHOST, ISON and MONITOR
  with online/offline notifications. OPER, KILL and operator-only WALLOPS are
  backed by separately configured credentials. INFO, VERSION, TIME, LUSERS and
  operator-only STATS u return actual local state. MOTD and ADMIN explicitly
  report that no content is configured.
- Recipient-specific `message-tags`, `echo-message`, `multi-prefix`,
  `away-notify`, `server-time` and `batch`. `sasl` is offered only on trusted
  transports with configured accounts. TAGMSG reaches only message-tags clients.
  Clients cannot inject source prefixes or server-owned tags.
- Channel CHATHISTORY LATEST, BEFORE, AFTER, AROUND and BETWEEN with msgid or
  RFC3339 timestamp references and BATCH responses. LATEST also accepts `*`.
  Replays retain original timestamps. Only current members can query messages
  sent since their latest JOIN. Pre-JOIN and unknown message IDs are rejected
  alike. Timestamp bounds may predate JOIN, but never include hidden entries.
  Private messages are not stored. The incomplete
  `draft/chathistory` capability is deliberately not advertised.

Limits: 256 clients, 100 joined channels per user, 100 bans per channel,
100 MONITOR entries per user, 64-byte keys, 128-byte ban masks, 2000 history
messages total and 100 per wire query. Channel names are at most 50 bytes.
The listener accepts at most 40 commands per 2-second window per connection,
allows 30 seconds for registration and closes connections after 120 seconds
without a command. Clients must send PING to keep an idle connection open.
Authentication work stops after 3 failed attempts per connection. Socket input
is bounded to 4608 bytes, then checked against the IRC codec's 510-byte message,
4094-byte tag and 15-parameter limits. Forwarded client tags have a 4000-byte
budget, reserving room for server-owned tags. Writes time out after 100 ms. Outgoing
trailing text is shortened if its source prefix would exceed IRC line limits.

## Client and bouncer

`ircx` reads raw IRC commands, sanitises display lines, answers PING and sends
a keepalive every minute. TLS verification is on by default. The only
permitted plaintext destination for `IRC_TLS=false` is `127.0.0.1`. The client supports
`IRC_PASSWORD` for PASS and does not automatically negotiate SASL.

`ircb` connects immediately as `IRC_UPSTREAM_NICK` (default `bouncer`).
It uses verified TLS unless the host is exactly `127.0.0.1` and
`IRC_UPSTREAM_TLS=false`. The upstream PASS comes only from the optional
`IRC_UPSTREAM_PASSWORD`. The required `IRC_PASSWORD` authenticates each local
session. Use `IRC_LISTEN_PORT=0` for an ephemeral port. The listener follows
the same TLS rules as the daemon.

### Run several networks in one process

Set `IRC_BOUNCER_CONFIG` to a trusted TOML file of at most 64 KiB. Each
`[[network]]` gets its own listener, credentials, upstream connection, TLS
settings, channel list, clients and history. Select the network by connecting
to its port. The workers run concurrently in one Erlang VM. A reconnect on
one network leaves the others online.

```toml
[[network]]
name = "work"
listen_port = 16667
password_env = "WORK_LOCAL"
upstream_host = "irc.example.org"
upstream_port = 6697
upstream_nick = "alice"
upstream_password_env = "WORK_UPSTREAM"
state_file = "/srv/ircb/work.db"

[[network]]
name = "friends"
listen_port = 16668
password_env = "FRIENDS_LOCAL"
upstream_host = "chat.example.net"
upstream_port = 6697
upstream_nick = "ally"
state_file = "/srv/ircb/friends.db"
history_limit = 200
client_limit = 8
```

Create the private state directory as described below, set the three secret
environment variables and start the bouncer.

```sh
IRC_BOUNCER_CONFIG=/etc/irc/networks.toml gleam run -m gleam_irc/ircb
```

- Define 1 to 16 tables. Each requires `name`, `listen_port`, `password_env`,
  `upstream_host` and `upstream_port`. Names use 1 to 32 ASCII letters,
  digits, underscores or hyphens. Names must be unique ignoring case. Use
  distinct listener ports (0 requests a free port), local passwords, state
  paths and upstream identities. Never reuse a local password upstream.
- Secret fields name environment variables. Literal passwords are rejected.
  A table inherits no single-network settings. Unset `IRC_BOUNCER_CONFIG`
  to use the original environment-only setup.
- Both example listeners use loopback. For remote clients set `listen_host`
  to an IP address and provide `tls_cert` and `tls_key` in that table.
  Upstream TLS defaults to verified system roots. Set `upstream_ca_file`
  for a private CA. Only `127.0.0.1` accepts `upstream_tls = false`.
- Startup checks every listener and state file before opening upstream
  connections. A configuration or state error aborts startup.

### Share one session across devices

Each terminal authenticates separately with PASS, NICK and USER. The 001
welcome reports the shared upstream nick. `IRC_CLIENT_LIMIT` defaults to 16,
accepts values from 1 to 64 and can be set to 1 for exclusive use. Only
give the password to devices you trust with **all** chat and account actions.

- JOIN, PART, NICK and other changes affect the shared upstream session.
  A newly attached terminal receives the current nick and confirmed JOINs.
  Incoming channel and private messages reach every attached terminal.
- Outgoing PRIVMSG and NOTICE appear on the other screens after a successful
  upstream write. This is a local copy, so the upstream can still reject the
  message. Messages addressed to your own nick arrive only from upstream.
  Enable `CAP REQ :echo-message` to see your other sends too. Each
  terminal negotiates capabilities independently. CAP and keepalives stay
  local, and the bouncer strips client-supplied prefixes and tags.
- DETACH, QUIT, failed authentication or socket loss affects only that
  terminal. With no terminals attached, the bouncer collects the last
  `IRC_HISTORY_LIMIT` incoming PRIVMSG and NOTICE lines (default 100, range
  0 to 1000) for clients without a device ID. The first unlabelled terminal
  back receives this shared backlog oldest first. A failed replay can be
  retried on another unlabelled terminal.
- An upstream outage leaves terminals attached. The bouncer sends a notice,
  retries with backoff from 1 to 30 seconds and attempts to rejoin up to 100
  remembered channels at one per second. Already attached devices receive a
  NICK update if the server assigns a new nick. It rejects chat while offline
  and never stores channel keys. Rejoin keyed or invite-only channels manually.
- Local registration allows 16 commands in 30 seconds with a five-second
  read timeout. Each terminal has its own limit of 40 lines per two seconds.
  Shared network limits still apply. The bouncer pings terminals every 60
  seconds and removes clients silent for 120 seconds. Upstream keepalives
  run every 45 seconds. Registration has a 30-second deadline.
- Each terminal has a separate writer. A failed write, a 250 ms send timeout
  or a full 64-item mailbox disconnects that device. A welcome with JOINs and
  a bounded replay each count as one item. Queued live messages can be lost
  if the connection ends before the device receives them.
- The embedding APIs `bouncer.serve` and `bouncer.connect_and_serve` retain
  their original single-session relay behaviour.

### Keep a separate replay position for each device

Add `IRC_DEVICE_ID=phone` to the client command in step 3. Use a different
ID such as `laptop` on another device. Other clients can set the username
in USER to `device-phone`. The `device-` prefix is reserved. The ID is
case-sensitive and accepts 1 to 32 ASCII letters, digits, underscores or
hyphens. Invalid IDs and duplicate active IDs on the same network are
rejected. The same ID can be used on different networks.

A label selects a replay position within the authenticated account. Only
the password authenticates a client. Anyone with it can claim an offline ID.
Use an ID only when connecting to the bouncer. A direct server connection
would expose it as the IRC username.

Each new ID receives this account's retained history on first attachment.
On reconnect it receives only its missed PRIVMSG and NOTICE lines, even while
another terminal stayed online. This includes outgoing copies from other
terminals. Reading them advances only this device's position. Labelled
devices never consume the shared backlog. The network retains at most
`IRC_HISTORY_LIMIT` lines for named devices, separately from the legacy
backlog. The window includes chat from before any devices registered.
Older messages expire even if a device stays offline. A successful
socket write advances the position. A failed replay can repeat some lines.

Each network remembers up to 64 distinct IDs. Reuse stable IDs. Once full,
the registry accepts existing IDs only. Configure a state file to retain
the positions and missed messages through restarts.

## Restore the bouncer after restart

Set `IRC_STATE_FILE` to an absolute path for one dedicated SQLite file inside
an existing private directory (mode 0700). Keep the path and its ancestors
under trusted ownership. Leave the variable unset for memory-only operation.
The database is created with mode 0600. A symlink, hard link, shared file
or second writer is rejected.

The bouncer durably replaces one encrypted snapshot whenever its confirmed
nick, channel list, missed messages or device positions change. On restart
it restores them and rejoins the remembered channels. Channels only appear as joined after an
upstream confirmation. Lowering `IRC_HISTORY_LIMIT` discards older entries
when the database opens. A limit of 0 disables message retention.
The bouncer cannot collect messages while its upstream connection is down.

AES-256-GCM protects the snapshot. Its key is derived from the local
password using a random salt and PBKDF2-SHA256 with 600000 iterations. Use a long,
random password. Neither password nor JOIN keys are stored. The upstream
host, port, TLS mode, configured nick and network name are authenticated
with the snapshot. Single-network mode reads earlier databases and upgrades
them on the next change. Use fresh files when moving to named networks.
A wrong local password, a changed identity or damaged data stops startup.
Choose a fresh path for a different identity or a new local password. Back up
the stopped service's database before making changes.

Failed writes stop the affected network. A crash after replay but before
the next commit can repeat messages. Delivery means the write succeeded,
without an application-level acknowledgement. The format is specific to
this package. This store does not archive server history or prevent rollback
to an older, valid database.

## Embedding

```gleam
import gleam_irc
import gleam_irc/auth
import gleam_irc/daemon
import gleam_irc/server

let assert Ok(message) = gleam_irc.parse(":nick!user@host PRIVMSG #chat :hello")
let assert Ok(wire) = gleam_irc.format(message)
let assert Ok(password) = auth.credential("use a strong secret")
let assert Ok(#(listener, port)) = daemon.start(server.private("irc.local", password), 0)
// Close with daemon.stop(listener).
```

`server.new` and the legacy single-socket `server.serve` remain explicitly
unauthenticated embedding APIs. `daemon.start` rejects public state. Callers
using the pure state machine must route Delivery values and call
`server.disconnect` on socket loss. `server.detach` removes state without
notifications. Use `daemon.start_on` with
`transport.Encrypted(address, certificate, key)` for a TLS listener.
Daemon start/stop owns all its sockets. Low-level transport
callers own their sockets and must close them.

## Remaining source parity

| Source area | Implemented and explicit gaps |
| --- | --- |
| IRC message/mode/history codecs | Ordered tag pairs retain duplicate keys, with validated format/parse roundtrips. In-memory history includes tied timestamps and selection queries. Codec timestamps are caller-supplied integers. Unknown message IDs return errors. No numeric/command constant catalogue, persistent server history or unset-only mode class |
| Client transport | TCP and verified TLS, registration, send/receive and PING response. No automatic CAP/SASL negotiation, reconnect/backoff, event handlers, rate limiting, reconnect state or client certificates |
| Client SASL | PLAIN, EXTERNAL and SCRAM-SHA-256/SHA-512 payload state machines, 400-character chunks and server-signature checks. PLAIN requires an explicit TLS assertion. SCRAM permits 4096..1000000 iterations. Caller drives negotiation and base64 challenge decoding. No SASLprep |
| Server | Commands above. No user modes, wildcard WHO/WHOIS, WHOX, configured MOTD/admin content, full ISUPPORT catalogue, SETNAME, extended-monitor, other IRCv3 capabilities, labelled responses, history TARGETS, private-message history or server federation. WHOWAS retains 100 nick/user/realname records. Historical AROUND excludes the reference message. Operator privileges do not bypass channel privileges |
| Credentials/config | Salted PBKDF2 rather than Go's bcrypt. Secrets come from environment variables, credentials are not serialisable. No upstream config compatibility, reload or per-client host addresses |
| Bouncer | Always-on upstream, authenticated reattachment, optional encrypted SQLite state, bounded replay and reconnect. Up to 16 networks per process with up to 64 terminals per network and separate device cursors. No automatic SASL |
| DCC | Integer IPv4 SEND offers, RESUME/ACCEPT text and bounded raw transfers with resume and verified acknowledgements. Passive tokens parse, but no reverse negotiation. No automatic dial, dotted addresses, unknown-size/filesystem integration, progress actors or transfer manager. At most 16 MiB per transfer, 16 KiB blocks and 5-second I/O deadlines. Fractional-byte transfers and socket writes are rejected |
| XDCC | Iroffer-style notices including fractional K/M/G sizes, and SEND request text. No serving bot, slot manager, pack CRUD or DCC orchestration |

DCC is plaintext and unauthenticated. Dial offered addresses only after approval.
The daemon is intended for private networks. Server state and server history
are lost on restart. It has no supervision tree or automatic listener restart.
Slow peers and password hashing can delay shared dispatch.

## Verification

```sh
gleam format --check src test
gleam check
gleam test
python3 test/cli_loopback.py
python3 -B test/tls_restart.py
python3 -B test/networks.py
```

The CLI tests use Linux process groups and child subreaping. The TLS tests
require Python 3.11+ with SQLite and the OpenSSL command-line tools. They
create temporary CAs and test all three programmes, including concurrent TLS
terminals, isolated CAP and authentication, bidirectional chat, individual
detach, forced reconnect, restart, rejoin, encrypted replay, writer exclusion
and rejection of altered data. They also exercise two independent networks in
one VM and verify device-specific playback after a forced restart.

The other tests exercise channel permissions, SASL verifier rejection,
history queries, operator and MONITOR state, client input limits, CAP,
resumed DCC transfers and rejected fractional-byte writes. Successful
SCRAM verification, external IRC clients and sustained load remain untested.
