# Blood libraries

Companion to the [Go](../go) and [Roc](../roc) packages in this repository.
Run the development commands from `blood/` unless a package specifies otherwise.

[Compare these libraries with ecosystem alternatives](../docs/ecosystem/blood.md)

## Packages

Each directory with a `package.blood` is its own Blood package.

| Directory | Namespace | Scope |
| --- | --- | --- |
| [`data`](data) | `data` | Codecs, pointers, traversal, selectors, schema examples, rendering and highlighting |
| [`data/anonymize`](data/anonymize) | `anonymize` | Non-mutating identifier masking with consistent references |
| [`data/barcode`](data/barcode) | `data.barcode` | Twelve barcode readers and ten writers through native ZXing |
| [`git`](git) | `bgit` | Bloody Git reads and writes Git repositories, compares revisions and fast-forwards branches from Blood or the CLI |
| [`media`](media) | `media` | Read images, audio, video and compressed archives |
| [`sql`](sql) | `typed_sql` | Explicit typed row mapping and query helpers over Blood's SQL adapters |
| [`tui`](tui) | `tui` | Incremental keyboard/mouse decoding, editing, styles, screens and tables |
| [`api-docs`](api-docs) | `api_docs` | Scalar, Swagger UI, explicit OpenAPI schemas and typed HTTP routing |
| [`functionalish`](functionalish) | `functionalish` | Immutable collections, iterator adapters, validation and parallel operations |
| [`protocols/sftp`](protocols/sftp) | `sftp` | SFTP v3 framing, attributes, typed operations and stream-based clients/servers |
| [`protocols/torrent`](protocols/torrent) | `torrent` | Bencode, metainfo, trackers, peers, verified downloads and a CLI |
| [`protocols/ftp`](protocols/ftp) | `ftp` | FTP wire codecs, clients, servers and FTPS |
| [`protocols/http`](protocols/http) | `http_helpers` | Forms, Link fields, retries and OpenAPI parameter encoding |
| [`protocols/mail`](protocols/mail) | `mail` | SMTP/POP3 framing, headers, dot transparency and MIME text |
| [`protocols/irc`](protocols/irc) | `irc` | IRC framing, TLS applications, sessions, history, bouncer and DCC/XDCC |

The target is full Go and Roc parity, including their applications.
The migration is in progress. [PORTING.md](PORTING.md) tracks coverage and blockers.
Package READMEs describe implemented APIs and limits.
Blood's existing JSON types, SQL adapters and transaction helpers are reused rather than duplicated.

IRC uses the system OpenSSL 3 library. The Blood SDK and its native cryptography remain pre-alpha and unaudited.
Don't use these network applications in production.

## Run IRC locally

Install the OpenSSL 3 development files and CA certificates. After fetching dependencies, run `bash protocols/irc/build.sh`.
The [native IRC walkthrough](protocols/irc#native-applications) connects the interactive client through the bouncer to the server.
It also covers verified remote TLS, optional mutual TLS, named accounts, file and SQLite history, and XDCC.

## Use

From an existing Blood package:

```sh
blood pkg add github:natalie-o-perret/libs --branch main --path blood/data --name data
```

## Development

Needs [Blood 0.0.19](https://github.com/anomalyco/blood/releases/tag/v0.0.19), also pinned in CI,
and Clang 16 or newer plus lld for native tests.
Integration scripts also use Python 3 and Node.js. On Debian or Ubuntu, install `libssl-dev openssl ca-certificates` for the IRC builds and tests.
Barcode tests also need ZXing-C++ 3.1.1 development headers and its shared library.
See [the barcode setup](data/barcode#native-dependency) for compiler search paths.
The [Blood workspace](workspace.blood) links all packages.

```sh
blood pkg fetch
blood check
blood test
blood lint
blood bench --samples 5 --warmup-ms 10 --min-ms 10
```

The same commands work from an individual package directory.
CI runs the workspace checks, tests, lint and [benchmarks](bench).

## Licence

MIT.
