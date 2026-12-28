# Roc libraries

Run the commands below from `roc/` unless a package specifies otherwise.

[Compare these libraries with ecosystem alternatives](../docs/ecosystem/roc.md)

## Packages

Each directory with a `main.roc` package header is its own Roc package.

| Directory | Modules | Scope |
| --- | --- | --- |
| [`api-docs`](api-docs) | `ApiDocs` | API documentation pages: Scalar and Swagger UI |
| [`data`](data) | `Data`, `DataPath`, `DataQuery`, `Pretty`, `SchemaExample`, `JsonC`, `JsonCodec`, `TomlCodec`, `XmlCodec`, `YamlCodec`, `JsonHighlight`, `TomlHighlight`, `XmlHighlight`, `YamlHighlight`, `SyntaxHighlight`, `TerminalColor`, `JsonPrettifier`, `JsonValidator`, `Base64` | Traversal, RFC 6901 lookup/replacement, compiled selectors, tree/table/CSV/gron/record rendering, request examples, data codecs and syntax highlighting, colour policy, Base64 |
| [`media`](media) | `Media`, `Archive` | Inspect local media, decode RGB and PCM previews, list and read archive members |
| [`tui`](tui) | `Tui` | Pure keys/mouse input, line editing, styled screens, gradients and tables |
| [`protocols/ftp`](protocols/ftp) | `Ftp` | FTP replies, commands and data connection addresses |
| [`protocols/http`](protocols/http) | `Http` | Pure form encoding, Link fields and retry policy |
| [`protocols/irc`](protocols/irc) | `Irc` | IRC messages, sessions, [native TLS client, server and persistent multi-network bouncer with per-device replay](protocols/irc/README.md#run-the-three-apps) |
| [`protocols/mail`](protocols/mail) | `Mail` | SMTP/POP3 commands and replies, bounded dot framing, message headers and UTF-8 MIME text |
| [`protocols/sftp`](protocols/sftp) | `Sftp` | SFTP v3 framing, attributes and typed file/directory requests and replies |
| [`protocols/torrent`](protocols/torrent) | `Torrent` | BitTorrent bencode, metainfo, trackers and peer wire |

## Installation

Clone this repository beside your application. Use the package's `main.roc`
as a path dependency and keep the checkout together. IRC and mail import
Base64 through `../../data/main.roc` in the checkout.

The [media package](media) uses FFmpeg for images, audio and video, and
the [libs-archive helper](../tools/archive) for compressed files.

```roc
app [main!] {
	pf: platform "...",
	data: "../libs/roc/data/main.roc",
}

import data.JsonPrettifier
```

## Standalone library bundles

Run `./scripts/bundle.sh` with Roc 0.1.0, a POSIX shell and zstd-capable tar.
The script builds all ten packages in temporary directories, tests each
extracted archive and writes the verified files under `dist/<package>/`.
Pass a different output directory as the first argument if needed.
The HTTP archive tests use a single interpreter worker and lambda-set
specialisation to avoid an intermittent Roc 0.1.0 compiler crash in
`boxy_lowering`. The source checks still run in the default mode.

For IRC and mail, the script copies `data/Base64.roc` into each standalone
archive and points each staged manifest at its own `data/main.roc`. Find these
archives under `dist/protocols/irc/` and `dist/protocols/mail/`. Use the script
when distributing those packages. Running `roc bundle main.roc` directly
inside them cannot include their sibling dependency.

Extract a bundle and point your app at its `main.roc`, or host the archive
unchanged and use its full URL as the dependency. Keep the content-derived
filename. CI rebuilds twice and compares the archives. The script publishes
nothing. App entry points and test harnesses stay in the checkout.

## Development

Needs Roc 0.1.0.

```sh
cd data
roc fmt --check .
roc check main.roc
roc test main.roc
```

Each `.roc` file stays at 100 lines max, tests included. CI checks it.

For new and modified code, keep routines short and mostly linear, with named steps.
Use flat pattern matches for protocol decisions and focused helpers for parsing.
Don't write nested validation ladders, inline `if ... Ok ... else Err` checks,
or branches packed into long one-liners. Keep validation and error handling explicit.
Split long method chains across lines, with one operation per line, rather than
adding helpers just to shorten them.

Benchmarks live in [`bench`](bench), with results.

## Licence

MIT.
