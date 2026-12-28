# Bouncer networks and device history

## Run two networks in one process

With the [IRC executables](README.md) built, supply one line per network in
`IRC_BOUNCER_CONFIG`. Use five fields separated by single spaces.

```text
NAME LISTEN_PORT UPSTREAM_HOST UPSTREAM_PORT NICK
```

For example, with two local IRC servers already running, export the four
passwords from your secret store and start the bouncer.

```sh
mkdir -m 700 irc-state
export IRC_BOUNCER_CONFIG='WORK 6668 127.0.0.1 6667 alice
HOME 6670 127.0.0.1 6669 erin'
export IRC_WORK_PASSWORD IRC_WORK_UPSTREAM_PASSWORD
export IRC_HOME_PASSWORD IRC_HOME_UPSTREAM_PASSWORD
export IRC_WORK_HISTORY_FILE="$PWD/irc-state/work"
export IRC_HOME_HISTORY_FILE="$PWD/irc-state/home"
./irc-bouncer --networks
```

Each profile has one upstream connection, a private listener, independent
channel membership, history and device positions. The process prints
`LISTEN 6668 WORK` and `LISTEN 6670 HOME` as the respective upstreams
finish registration. Output order can vary. Set a listener port to `0`
to let the OS choose a free port.

- Configure 1 to 8 profiles. Names use 1 to 32 uppercase ASCII letters or
  digits. `UPSTREAM` is reserved. Use a distinct name, nonzero listener
  port, downstream credential and history file for each profile.
- `IRC_WORK_PASSWORD` authenticates devices. `IRC_WORK_UPSTREAM_PASSWORD`
  authenticates the bouncer to WORK. Credentials use 16 to 128 UTF-8 bytes.
  Omit the upstream variable to send no PASS. Named profiles never forward
  a device password as a fallback. An unset history file selects memory.
- Listeners share `IRC_LISTEN_HOST`, TLS identity and client trust settings.
  Upstreams share `IRC_UPSTREAM_TLS`, trust store and client identity.
  The profile selects the upstream host. Plain TCP is loopback-only.
  Use [native TLS](README.md) for remote hosts.
- `IRC_CLIENT_LIMIT` applies per listener, defaults to 16 and accepts 1 to 64.
  One event loop polls all networks. Registration and retry timers run
  independently. A synchronous dial, slow write or disk operation can
  briefly delay other networks.
- A transport failure or IRC `ERROR` after registration pauses only the
  affected profile's clients. Retries keep attached devices and their
  history positions. Delays start at 100, 200, 400, 800, 1600 and 1600 ms, then
  stay at five seconds for named profiles. The bouncer requests its last
  nickname and rejoins confirmed channels. Interrupted sends can be lost.
  A registration refusal, including `ERROR` during registration, or a
  changed nickname on recovery stops that profile. Restart to restore it.

The original `./irc-bouncer 6668 6667 alice` still uses the original
environment variables, requires a successful first connection and stops
on IRC `ERROR` or after six unsuccessful reconnect attempts.

## Resume a device

```sh
IRC_PASSWORD="$IRC_WORK_PASSWORD" IRC_DEVICE_ID=phone \
  ./irc-client 6668 frontend --interactive '#work'
```

The client sends `USER device-phone 0 * :roc-libs client`. Other clients
can use the same USER convention. IDs are case-sensitive and use 1 to 32
ASCII letters, digits, underscores or hyphens. Up to 64 IDs are remembered
per profile. An invalid ID or a second live connection with the same ID
on that profile is refused. The same ID works independently on HOME.
IDs are labels. Anyone with the profile password can use a detached ID.

The first login receives up to 100 recent incoming PRIVMSG and NOTICE
lines. A returning device receives only the retained lines it missed.
Unmarked USER names get the full retained history on every attachment.
Messages sent by another device are mirrored live. Only incoming chat
enters the log.

Each named device has an unread count within that log. The bouncer records
incoming messages before fan-out and advances a device's position after a
successful socket write. A completed write does not prove a human read it.
A crash before the checkpoint may cause a duplicate. More than 100 missed
messages lose the oldest entries.

With a history file, the log and counts share a single atomically replaced
snapshot. Use a private directory and one writer per file. The file contains
plaintext chat and device IDs. Keep the profile name, upstream host, TLS
mode, port and original nickname unchanged on restart. A corrupt or mismatched
snapshot aborts startup before registration. Existing single-network snapshots
remain readable. Changing a password preserves the old history.

## Check the executables

From the repository root, run the loopback integration test.

```sh
python3 protocols/irc/tests/networks.py ./irc-server ./irc-client ./irc-bouncer
```
