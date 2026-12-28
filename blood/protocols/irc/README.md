# IRC

Blood ports of the Go and Roc IRC cores, with native TCP/TLS applications.
The native server, client and bouncer use the system OpenSSL 3 library through `openssl.c`.
The IRC protocol, connection lifecycle and replay stay in Blood. The client uses POSIX poll for terminal input.
To use the IRC package as a dependency, grant `allow_ffi: true` and provide `irc.transport.OpenSSL` alongside `std.sys.Host` at a native entry point.
The private FFI operations borrow nonblocking sockets. Blood owns their descriptors and releases the OpenSSL handles on close.

The Blood SDK and the application's protocol code remain experimental and unaudited.
The [source parity table](#source-feature-parity) separates working features, native equivalents and real gaps.

[Ecosystem comparison](../../../docs/ecosystem/blood.md#protocolsirc)

## Messages and wire boundaries

```blood
let msg = irc.parse("@msgid=abc :nick!user@host PRIVMSG #blood :hello world\r\n")?
assert msg.trailing() == "hello world"
assert irc.format(msg) == "@msgid=abc :nick!user@host PRIVMSG #blood :hello world"

let outgoing = irc.line("PRIVMSG", ["#blood", "hello world"])?
assert outgoing == "PRIVMSG #blood :hello world"
```

- `irc.Message`, `Prefix`, `parse`, `format`, `parse_prefix`, `Message.param`, `Message.trailing`, `Prefix.format`
- `irc.tags.parse`, `format`, `escape`, `unescape`
- `irc.read`, `line`, `sourced`, `safe`, `input_too_long`
- `irc.key`, `valid_nick`, `valid_channel`, `upper`, `words`

The compatibility parser ignores trailing CR/LF and uppercases ASCII commands.
Tag values are unescaped, duplicate tags use the last value, and server tags are formatted before client-only tags.
Formatting is deterministic within each tag class and adds the trailing colon when needed.
Prefix formatting preserves `nick!user` even without a host.

Use `read`, not `parse`, at transport boundaries.
It rejects NUL, embedded CR/LF, malformed commands, more than 15 parameters and lines exceeding the separate 4094-byte tag and 510-byte message limits.
`line` also checks an exact parse round trip, rejecting ambiguous middle parameters.
Session outputs omit CRLF.
Do not retry a failed write on the same connection because some bytes may already have reached the peer.

## Sessions and routing

| Namespace | API and behaviour |
| --- | --- |
| `irc.client` | `Config`, `Credentials`, `State`, `Output`, `start`, `receive`, `send`, `disconnect`. Registration, PING/PONG, accepted and changed nicknames, CAP LS continuation/REQ/ACK/NAK/NEW/DEL, PLAIN/EXTERNAL/SCRAM authentication |
| `irc.server` | `State`, `AuthRequest`, `start`, `receive`, `authorise`, `authorise_sasl`, `advertise`, `reply`. Authenticated registration, CAP 302, secure PLAIN verifier requests, dynamic NEW/DEL |
| `irc.bouncer` | `State`, `Output`, `start`, `attach`, `downstream`, `authorise`, `upstream`, `detach`, `disconnect`. One upstream and one authenticated downstream, incoming replay, JOIN/PART/KICK tracking, authoritative upstream nicknames |
| `irc.room` | `State`, `Member`, `Delivery`, `add`, `receive`, `remove`, `names`, `reply`, `broadcast`, `source`. Roc-compatible local `#roc` room, 12 members, 24-byte nicknames |
| `irc.sessions` | `Owner`, `State`, `Attachment`, `attach`, `receive`, `detach`, `logout`, `replay`. Account-owned room identities separate from socket IDs |
| `irc.network` | `State`, `User`, `Channel`, `Output`, `OperRequest`, `add`, `receive`, `remove`, `find`, `source`, `matches`, `authorise_oper`, `configure`, `welcome`, `account`, `change_host`, `render`, `history_batch`, `snapshot`. Multi-channel IRCv3 routing |

The server returns `Verify(password)` without retaining the password in state.
Verify it outside the core and call `authorise`.
Set its `advertised` map to supported capabilities, or call `advertise` to update it.
REQ is atomic, LIST and LS continuation work, and CAP 302 implicitly enables cap-notify.
`VerifyPlain { authzid, user, password }` requires a secure session and negotiated SASL.
Only a trusted external verifier may call `authorise_sasl` with a canonical account name.
Payload buffers are cleared after verification requests and aborts.
Tags and client prefixes cannot become trusted forwarded server state.
Set `State.full_commands` only when dispatching into the multi-channel network core.

The network core supports JOIN/PART, private and channel PRIVMSG/NOTICE/TAGMSG, TOPIC, NAMES, NICK, AWAY, INVITE, KICK, MODE, LIST, WHO, WHOIS, WHOWAS, OPER, KILL, WALLOPS, PING/PONG and QUIT.
It also handles CHATHISTORY, MONITOR, SETNAME, USERHOST, ISON, MOTD, LUSERS, VERSION, TIME, ADMIN, INFO and STATS.
Channel creation grants operator status and enables `+nt`.
Mode checks include bans/exceptions, invitation exceptions, invite-only channels, keys, member limits, moderation and member status.
NAMES replies are split into bounded wire lines.
WHO/secret-channel visibility and user/operator privilege boundaries have focused tests.
Creation, topic setter/time, signon and idle numerics come from actual state.
Recipient capabilities control tags, extended JOIN, NAMES prefixes/userhosts, implicit NAMES, notifications, echo-message, batches and labeled responses.
Client-supplied time, msgid and account tags never become trusted server state.
OPER produces an external verification request, never a stored credential.
`authorise_oper` must only follow a trusted verifier's decision.
WHOWAS retains at most 100 nickname records.

Replay is bounded recent incoming history, not exactly-once delivery.
Account sessions retain 100 messages per account, including while detached.
The bouncer's history limit is supplied by its caller and includes private messages.
Zero disables bouncer history.
Outgoing messages enter bouncer history only when echoed by upstream.
Reattachment restores JOINs and requests fresh NAMES/TOPIC rather than caching stale channel membership.
LOGOUT releases the local account session and its history.

## Modes, history, authentication and transfers

- `irc.modes.Change`, `Formatted`, `takes_arg`, `parse`, `format`, `ModeSet.apply`, `ModeSet.format`
- `irc.history.Entry`, `Selection`, `timestamp`, `select`, `record`, `server_time`, `Stored`, `Store`, `Database`
- `irc.history.Store.append`, `entries`, `query`, `validate`, `Database.open`, `save`, `close`
- `irc.sasl.plain`, `external`, `params`, `read`, `Hash`, `Scram`, `Step`, `name`, `start`, `start_with_nonce`, `next`
- `irc.ctcp.Command`, `encode`, `decode`
- `irc.dcc.Offer`, `Mode`, `Resume`, `parse_send`, `format_send`, `parse_resume`, `format_resume`, `ack`, `read_ack`, `receive`, `send`, `download`, `download_with_progress`
- `irc.xdcc.Pack`, `parse_pack`, `parse_size`, `format_size`, `request`, `Request`, `parse_request`, `Bot`, `Reservation`
- `irc.xdcc.Bot.add`, `remove`, `list_messages`, `reserve`, `finish`
- `irc.config.Credentials`, `accounts`, `from_env`, `verify`, `valid_token`, `valid_account`, `port`
- `irc.settings.parse`, `load`, `client`, `endpoint`, `address`, `resolve`, `Server`, `Client`, `Bouncer`, `Network`
- `irc.transport.Decoder.feed`, `Connection.queue`, `flush`, `receive`, `secure`, `established`, `drained`, `open`, `open_client`, `open_server`, `connect`, `listen`, `client_config`, `server_config`, `close`, `close_fd`

History selectors implement LATEST, BEFORE, AFTER, AROUND and forward/reverse BETWEEN, oldest first.
Selectors accept `msgid=` and millisecond UTC `timestamp=` references.
Unknown message IDs return an empty complete answer.
Native timestamp validation checks calendar ranges as well as shape.
Network CHATHISTORY requires channel membership or the requester's private history scope.
TARGETS, completeness tags, batches and labels use the same permission checks.

The file backend locks a stable no-follow sibling file, validates bounded snapshots, writes mode 0600, and publishes with atomic rename plus stable fsync.
Corrupt data fails closed without truncation. Limit changes retain the newest arrivals per stream and persist the new limit.
Queries sort timestamps stably, so clock rollback does not corrupt the archive.
Storage is capped at 10,000 entries per stream, 100,000 records and a 64 MiB snapshot.
Zero disables retention. Stored history is plaintext at rest, so keep its parent directory private.

Server snapshots retain public channel history and authenticated owners' own received/sent histories.
They omit anonymous private history and shared restricted-channel history because channel ACLs do not survive restart.
After restart, recreating a formerly restricted channel does not expose another account's records.
All configured bouncer users share each upstream network identity and its history.
A device label selects a replay position within that history. It grants no access.

SASL frames use standard base64 and 400-character chunks, including the final `+` when needed.
Incoming SASL buffering is capped at 64 KiB.
SCRAM-SHA-256 and SCRAM-SHA-512 use standard SHA/HMAC helpers and RFC 8018 PBKDF2.
Production nonces use the OS CSPRNG.
Nonces, duplicate attributes, mandatory extensions, iteration bounds and server signatures are checked.
The iteration cap is 1,000,000.
Tests include the RFC 7677 SHA-256 exchange and an independent Python hashlib SHA-512 vector.
`start_with_nonce` is for deterministic interoperability tests, not nonce reuse.
Client SASL configuration requires `secure: true`, which asserts that the caller supplies a secure transport.
It does not itself create TLS. The configured applications establish and validate TLS before sending these bytes.
Blood's crypto is early pre-alpha and unaudited.

DCC supports numeric IPv4, validated IPv4/IPv6 text, quoted filenames, passive tokens and RESUME/ACCEPT records.
Malformed sizes/tokens are rejected rather than silently treated as zero.
ACKs are cumulative counts modulo 2^32, encoded as four network-order bytes.
`send` and `receive` work over an established native socket, including a reverse-DCC socket accepted by the caller.
They handle partial ACK reads and cumulative ACKs and reject premature EOF.
Their caller owns transport deadlines.
`download` owns an active connection with connect/read/ACK deadlines and an explicit memory limit.
`download_with_progress` additionally calls a visitor with the cumulative byte count and expected total before each ACK.
Returning false closes the transfer and raises `TransferCancelled`.
Bot reservations enforce a global slot limit, and `finish` releases both failed and successful transfers.

## Native applications

Use the pinned Blood SDK and native toolchain described in the [workspace setup](../../README.md#development).
Install OpenSSL 3 headers, libraries, root certificates and the command-line tool.
On Debian and Ubuntu the packages are `libssl-dev`, `ca-certificates` and `openssl`.
Run the following commands from `blood/`.

```sh
blood pkg fetch
bash protocols/irc/build.sh
```

The executables are in `target/irc`. Pass an output directory to the build script to change it.
For a local demo, set the same disposable `IRC_PASSWORD` in each terminal, then run one command per terminal.
Use your own 16-128 byte token outside this demo. All positional endpoints below use plaintext loopback.

```sh
export IRC_PASSWORD=local-test-token

# Terminal 1
target/irc/ircd 6667

# Terminal 2
target/irc/irc-bouncer 6668 6667 persistent

# Terminal 3, attached to the persistent identity
target/irc/irc-client --interactive 6668 frontend 'JOIN #blood'

# Terminal 4, connected directly to the server
target/irc/irc-client --interactive 6667 alice 'JOIN #blood'
```

Type `/msg #blood hello everyone` in terminal 4. In terminal 3, use `/quit` to detach.
Send another message, then restart the terminal 3 command without the JOIN argument to see the missed message.
The positional bouncer supports a single downstream. Use the TOML configuration below for concurrent attachments and upstream reconnects.
The separate `target/irc/irc-server 6667` entry point runs a local `#roc` room with optional account sessions.

The client reads terminal input automatically when started without initial commands on a TTY.
Pass `--interactive` or `-i` before the port or `--config` to read stdin after scripted commands, including from a pipe.
Use `/join`, `/part`, `/names`, `/nick`, `/msg`, `/notice`, `/quit` or ordinary IRC commands with an optional `/raw` prefix.
An unfinished UTF-8 input line leaves incoming messages and keepalives active. EOF sends QUIT.
For a one-shot script, use `target/irc/irc-client 6667 tester 'JOIN #blood' 'PRIVMSG #blood :hello' QUIT`.

Servers and the bouncer print `LISTEN <port>` or `TLSLISTEN <port>` for each listener.
Port zero selects an ephemeral port.
The local server caps sockets and dormant identities at 12.
The multi-channel `ircd` entry point accepts up to 1024 sockets and uses `irc.network` instead of the persistent local room.
OPER is disabled by default.
Client output is JSON-quoted so received terminal control bytes are escaped.

The local server also accepts `IRC_ACCOUNTS` containing newline-separated `name=token` entries.
Each client then uses `IRC_PASSWORD=name:token`.
Names use lowercase ASCII letters, digits, `_` and `-`, at most 32 bytes.
At most 12 accounts are allowed, with distinct tokens and a combined credential length of at most 128 bytes.
An invalid `IRC_ACCOUNTS` fails startup without falling back to the shared token.
Reconnection resumes the account's original nickname, membership and recent history.
QUIT/EOF detach, while argument-free LOGOUT deletes that logical session.
Shared-token mode is transient.
The multi-channel ircd authenticates these credentials but does not retain room sessions.
Its authenticated history ownership can survive restart through the file backend.

### Configured TLS applications

Server, ircd, client and bouncer accept `--config PATH` or `-config PATH`.
Plaintext listeners and outbound connections require literal `127.0.0.1` or `[::1]`.
For remote clients, set `listen = ""` and bind `tls_listen` to an explicit IPv4 or bracketed IPv6 interface.
The client and each bouncer network accept DNS names and IP addresses. TLS is on by default.

OpenSSL supports TLS 1.2 and 1.3. Each connection verifies the certificate chain, validity dates and subject alternative name.
A DNS name also sets SNI. An IP address requires an IP SAN. Use `server_name` to verify a particular DNS name when dialling an IP.
Omit `ca_file` to use the system trust store or specify a private PEM trust bundle.
Verification runs on every reconnect. There is no plaintext fallback.
Use a PEM certificate chain with the leaf first and a matching unencrypted private key in a private directory.
The handshake has a ten-second deadline. Queued IRC credentials are sent only after the handshake succeeds.

Example server configuration, using disposable test credentials:

```toml
[server]
name = "irc.example.test"
network = "LocalNet"
listen = ""
tls_listen = "127.0.0.1:6697"
tls_cert_file = "cert.pem"
tls_key_file = "key.pem"
password = "local-test-token"
history_file = "private/history.json"
history_limit = 500
```

For `irc-client --config client.toml 'JOIN #blood' QUIT`:

```toml
[client]
server = "127.0.0.1:6697"
server_name = "irc.example.test"
ca_file = "root.pem"
tls = true
nick = "alice"
user = "alice"
password = "local-test-token"
channels = ["#blood"]
caps = ["server-time", "message-tags", "batch", "draft/chathistory"]
```

For optional mutual TLS, add `client_ca_file = "clients.pem"` to `[server]` or `[bouncer]` and disable plaintext with `listen = ""`.
The listener then requires every peer to present a valid client certificate signed by a trusted CA from that file.
Add `tls_cert_file` and `tls_key_file` under `[client]` or each `[[bouncer.network]]` to present the client identity.
A certificate does not replace IRC account authentication on the Blood server or bouncer.
To use an upstream that supports SASL EXTERNAL, configure the client identity and set `sasl_mechanism = "EXTERNAL"`.
Omit `sasl_pass`. An optional `sasl_user` sets the authorisation identity.
Client settings also accept `sasl_user`, `sasl_pass` and `sasl_mechanism` for upstream PLAIN or SCRAM.
Server `caps`, `motd`, `max_clients`, `ping_interval` and `ping_timeout` are validated TOML settings.
`server.account` and `server.oper` require a real bcrypt backend and currently fail with `UnsupportedBcrypt`.
To use SASL PLAIN with local accounts, omit the server's shared `password`, configure a TLS listener and set `IRC_ACCOUNTS`.
When restricting server capabilities, include `sasl`. Only TLS listeners with named accounts advertise it.
In the client, omit `password` and set `sasl_user` to the account name and `sasl_pass` to its token.
Use either PASS or SASL for a session. The authorisation identity must be empty or match the login exactly.
The operator verifier is opt-in via `IRC_OPER_ACCOUNTS`, using the same newline-separated format.
Every operator must have an existing account and an independent token. Only that account's TLS session authenticated with SASL can use `OPER name token`.
These are local token accounts. They do not consume Go bcrypt records. Keep configuration files and environment variables private.

Example bouncer configuration:

```toml
[bouncer]
listen = ""
tls_listen = "127.0.0.1:6698"
tls_cert = "cert.pem"
tls_key = "key.pem"

[[bouncer.user]]
name = "alice"
password = "alice-private-test-token"

[[bouncer.network]]
name = "local"
server = "127.0.0.1:6697"
tls = true
server_name = "irc.example.test"
ca_file = "root.pem"
nick = "persistent"
user = "alice"
password = "local-test-token"
channels = ["#blood"]
auto_connect = true

[bouncer.history]
backend = "file"
dsn = "private/bouncer-history.json"
limit = 500
```

With file or SQLite storage, confirmed nick changes and channel membership survive a process restart.
Each network has its own record. A confirmed JOIN adds a dynamic channel, and PART or KICK removes it.
Leaving a configured channel suppresses its automatic rejoin until a confirmed JOIN.
Only upstream acknowledgements update this state. Stored messages, rejected requests and disconnects do not.
No channel keys or passwords are saved. Rejoining a restricted channel can require manual access.
Older snapshots start with the configured nick and channels.

For SQLite storage, set `backend = "sqlite"` and `dsn = "private/bouncer-history.sqlite"` in `[bouncer.history]`.
Use a dedicated local file in a private directory. The bouncer creates new databases with mode 0600.
Each update replaces one validated snapshot in a SQLite transaction, using the same retention limits and sibling lock as the file backend.
This favours small deployments. It rewrites the snapshot on changes and uses its own schema.
Omit the history section to keep recent messages in memory.

Authenticate downstream with `PASS alice/local:alice-private-test-token` or `PASS alice:alice-private-test-token` for the 1st network.
TLS downstreams also accept SASL PLAIN using `alice/local` as `sasl_user` and the user token as `sasl_pass`.
Tokens use constant-time comparison. Unknown users, networks and wrong tokens get the same refusal.
The full PASS must fit 128 bytes. Bcrypt-looking user passwords are rejected, never treated as literal tokens.
Up to 128 simultaneous downstreams and 32 upstream networks have independent authentication/CAP state.
Each network has one shared upstream, not one per user. `auto_connect = false` connects on the 1st authenticated attachment.
The configured bouncer keeps authenticated downstreams attached while upstream is offline.
It reconnects with a 1-30 second bounded backoff, rejoins configured/confirmed channels, removes stale visible membership and refreshes NAMES/TOPIC.
Offline commands are refused, not queued. Failed connections and their potentially partial writes are never replayed.
Incoming history and confirmed session changes are published together before fan-out. Local CHATHISTORY remains available offline and after restart.
By default, clients without CHATHISTORY receive recent messages on every attachment.
Clients with CHATHISTORY request their own windows.

#### Catch up independently on each device

Give each client a stable label when connecting to the configured bouncer.
For example, set the bouncer address and credentials in `client.toml`, then run these commands on separate devices.

```sh
IRC_DEVICE_ID=phone target/irc/irc-client --interactive --config client.toml
IRC_DEVICE_ID=laptop target/irc/irc-client --interactive --config client.toml
```

The client sends `USER device-phone 0 * :Name` for the first label, using its configured real name.
Other clients can set their IRC username to `device-phone`.
Labels are case-sensitive and use 1 to 32 ASCII letters, digits, underscores or hyphens.
The bouncer rejects an invalid label or a second simultaneous connection with the same account, network and label.
PASS and SASL PLAIN use the same authenticated account. Keep using the same login and label when changing nicks.

On attachment, a labelled device receives the newest 50 missed messages per target within the retention limit, even with CHATHISTORY enabled.
Explicit CHATHISTORY requests still query the shared backlog and leave the device position unchanged.
The bouncer tracks arrival order independently of timestamps and upstream message IDs.
It advances the position once the socket write queue drains. This cannot confirm that a person read a message.
A disconnect or crash during delivery can cause repeats.
File and SQLite snapshots preserve up to 4096 device positions across restarts. Memory-only positions expire when the process stops.

Registration is bounded to 10 seconds, idle connections to 60 seconds, and write queues to 64 KiB with a two-second total deadline.
The shells send a PING after 30 seconds idle.
Line buffering is bounded to 4608 bytes and handles split UTF-8/CRLF and coalesced reads.
Failed peers do not terminate other sessions.
Only the legacy positional bouncer exits on upstream failure. The configured runtime reconnects.
Configured upstream dials have a two-second bound and share a polling loop, so failures can briefly delay other networks.

`ircx <irc-port> <nick> <bot> <pack-number> <destination-file>` requests a pack and downloads a matching bot's active DCC offer.
The flag form can also discover packs, join a channel before the request and report progress.

```sh
target/irc/ircx --server 127.0.0.1:6667 --nick reader --bot archive --channel '#blood' --list
target/irc/ircx --server 127.0.0.1:6667 --nick reader --bot archive --pack 3 --dest ./pack.bin --progress
```

`--list` sends `XDCC LIST` and prints unique, addressed pack notices from the named bot, escaping filenames as JSON.
Listing ends after two seconds without a new pack, a zero-pack response or EOF after at least one result.
The request has a 30-second deadline and a 4096-pack limit.
Downloads accept loopback DCC addresses only, with a 64 MiB memory ceiling.
After a successful transfer the tool syncs a private staging file and publishes it using an exclusive hard link.
Use a trusted destination directory on a filesystem that supports hard links.
It never uses the peer's filename as a local path and refuses to replace an existing destination.

## Verification and CI entry points

```sh
blood check protocols/irc
blood test protocols/irc
bash protocols/irc/tests/run.sh
blood bench protocols/irc/benchmarks.blood --samples 5 --warmup-ms 10 --min-ms 10
blood lint
```

The native Blood tests cover wire bytes, malformed inputs, crypto vectors, history, state transitions, routing, native loopback sockets, DCC ACKs and queue/deadline limits.
`tests/run.sh` builds all five applications into a temporary directory, cleans them on exit and needs no `.git` metadata.
It runs four Python 3 loopback suites, including the native client talking through the bouncer to the server.
The OpenSSL suite creates temporary certificates and checks TLS 1.2 and 1.3, client identities on both bouncer legs, IP SAN verification, SNI and SASL EXTERNAL.
They check shared/account authentication, simultaneous bouncer users/networks, independent device catch-up, auth isolation, reconnect with live downstreams, certificate rejection, offline/durable history, routing, modes, DCC ACKs, exact bytes and non-overwrite behaviour.
The Blood tests also cover private/restricted history ownership across restart, exclusive storage locking, corrupt recovery, limit changes and clock rollback.
It uses no external server, container or network service.
The benchmarks measure the tagged PRIVMSG parse/format fixture used by the Roc benchmark with runtime-built input and checked parsing.
The nested `irc_apps` package keeps this a library, so plain `blood lint` works without unwired-export suppressions or artificial callers.

## Source feature parity

Compared with Go `71d13e4567caa8d5edbb2cd3ec5382b40a54f0f7` and Roc `1c66106f29c872c25d10ffcbcb3629b786db36bb`, under `protocols/irc`.
"Native equivalent" means working Blood behaviour, not the same Go object or CLI interface.
"Partial" is an actual remaining gap, not a claim that Blood cannot support it.

| Source feature | Status | Blood behaviour or exact gap |
| --- | --- | --- |
| Go/Roc wire messages, tags, names, modes, CTCP, DCC records and history selectors | Implemented | Stable `irc.parse`/`irc.format`, strict transport framing and focused byte-level tests |
| Roc client/server/bouncer sessions, local room and account-owned server sessions | Implemented | Original positional apps and pure cores, including detach/replay/logout |
| Go native client callbacks and runtime | Native equivalent | Pure action outputs plus native TCP/TLS command client. No callback registry. The client supports scripts and interactive input. The configured bouncer reconnects |
| Go CAP LS/LIST/REQ/END, NEW/DEL and recipient rendering | Implemented | Atomic negotiation, continuation, CAP 302, server tags, events, echo, extended JOIN/NAMES, labels and monitor |
| Go client SASL PLAIN and SCRAM SHA-256/512 | Implemented | Real TLS in configured apps, OS nonces, standard PBKDF2/HMAC, server-signature checks |
| Go SASL EXTERNAL payload | Implemented outbound | The native client and bouncer upstream can present a certificate and negotiate EXTERNAL |
| Go server bcrypt accounts and OPER credentials | Blocked app | `UnsupportedBcrypt` at config load. No bcrypt API in installed Blood stdlib/packages and no approved native bcrypt integration. External verifier hooks exist |
| Go server secure SASL PLAIN | Implemented with local tokens | TLS-only PLAIN verifies named accounts. OPER requires a second token and the same authenticated account. Go bcrypt account files remain unsupported |
| Certificate-validating client TLS and server TLS listeners | Implemented | OpenSSL 3, TLS 1.2 and 1.3, chain, name and time validation, client identities and no plaintext fallback |
| Source STS configuration | Unsupported | STS configuration is rejected. Remote connections always require TLS |
| Client-certificate server verification | Implemented | The server and bouncer verify client certificates when configured. Inbound EXTERNAL account mapping remains unsupported |
| Go channel/user routing, modes and administrative handlers | Implemented with native policy | Source command families work, including metadata numerics. Native privilege checks prevent self-granted operator state and hide private/secret channels |
| Go network CHATHISTORY and TARGETS | Implemented | Real command dispatch, membership/private ownership, batches, completeness and labels |
| Go multi-network/multi-downstream bouncer | Implemented | Shared per-network identity, independent authenticated sockets/CAP state, lazy/autoconnect and validated TLS both ways |
| Go bouncer history and reconnect | Native equivalent | Bounded reconnect with surviving downstreams, confirmed/configured rejoin, persistent nick and membership overrides, offline history, optional per-device catch-up and durable publication before fan-out |
| History persistence | Native equivalent | Locked atomic/fsynced file backend plus memory |
| SQLite | Native bouncer backend | Blood uses `sql.sqlite` with a private snapshot schema. Go also supports SQLite. Their database files are independent |
| Go TOML server/bouncer configuration | Implemented with explicit exclusions | Source field families plus client/custom CA/file history settings. bcrypt and STS configs fail closed. Port-zero and Roc positional commands remain available |
| Go DCC active transfers, resume offsets and XDCC pack/slot logic | Native equivalent, partial orchestration | Checked native send/receive/download and reservation completion. The progress callback supports cancelling an active download. Callers still own background tasks and reverse connections |
| Go ircx pack listing and full flag CLI | Adapted | Pack listing, flags, channel joins and progress work with loopback peers. Downloads require an explicit destination file |
| Passive DCC handshake, SASLprep, SCRAM channel binding and delivery cursors | Source limits too | Record/offset codecs exist where applicable. Inspected Go code does not orchestrate passive port-zero transfers or implement SASLprep/channel binding. No success stubs here |
| Full IRC ecosystem features | Not claimed | No server links, mature Internet rate limiting, signal-driven shutdown or production-scale event loop. These are not supplied by the inspected sources either |

The IRC TLS adapter is tested on Linux. Blood's experimental TLS package is still used by the standalone test-fixture generator.
The server continues to use token accounts. It cannot consume Go bcrypt records.
