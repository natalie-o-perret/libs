# Gleam libraries

Protocol, SQL, structured data, media and archive libraries for Gleam on Erlang.

Ports of [go/protocols](https://github.com/natalie-o-perret/libs/tree/main/go/protocols),
[go/sql](https://github.com/natalie-o-perret/libs/tree/main/go/sql), and
[go/data](https://github.com/natalie-o-perret/libs/tree/main/go/data).
Gleam's native `Result`, `Option`, and collection functions replace the relevant
parts of `go/functionalish`.

[Compare these libraries with ecosystem alternatives](../docs/ecosystem/gleam.md)

## Packages

| Directory | Package | Scope |
| --- | --- | --- |
| [`gleam-protocols/irc`](gleam-protocols/irc) | `gleam_irc` | [IRC server, persistent multi-network, multi-client bouncer and interactive client](gleam-protocols/irc/README.md#run-all-three-locally) |
| [`gleam-protocols/ftp`](gleam-protocols/ftp) | `gleam_ftp` | FTP and FTPS |
| [`gleam-protocols/sftp`](gleam-protocols/sftp) | `gleam_sftp` | SFTP |
| [`gleam-protocols/torrent`](gleam-protocols/torrent) | `gleam_torrent` | BitTorrent primitives |
| [`gleam-sql`](gleam-sql) | `gleam_sql` | Typed SQLite queries, scoped cursors and transactions |
| [`gleam-data`](gleam-data) | `gleam_data` | Codecs, traversal, transformations, and rendering |
| [`gleam-media`](gleam-media) | `gleam_media` | Inspect local media, decode RGB and PCM previews, list and read archive members |

Each package has its own `gleam.toml`, dependency lockfile, tests, and README.
Directory names use hyphens. Gleam package and module names use underscores.

## Status

Work in progress. These are new ports, not production-ready replacements for
the Go libraries. Package READMEs track implemented features and remaining
parity gaps. A working protocol codec does not imply a complete client or server.

The runtime target is Erlang. JavaScript is not currently supported.

## Use from another project

These packages have not been published to Hex. Clone this repository beside
your application and add only the packages you need to its `gleam.toml`:

```toml
[dependencies]
gleam_sql = { path = "../libs/gleam/gleam-sql" }
gleam_data = { path = "../libs/gleam/gleam-data" }
gleam_media = { path = "../libs/gleam/gleam-media" }
gleam_irc = { path = "../libs/gleam/gleam-protocols/irc" }
```

The [media package](gleam-media) uses FFmpeg for images, audio and video,
and the [libs-archive helper](../tools/archive) for compressed files.

## Development

Install Gleam 1.19.0, Erlang/OTP 29, rebar3 3.27.0, a C compiler, Python 3.11+, OpenSSL and the OpenSSH client tools. Run the checks from `gleam/`.

```sh
make check
```

This runs the formatter check, type check, and tests for all seven packages,
including TLS and SQLite restart checks for the three IRC programmes and an OpenSSH file transfer.
Use `make package` to build and inspect the seven local Hex archives without publishing.
Individual checks are available as `make lint`, `make typecheck`, and `make test`.
The CLI loopback tests target Linux. On other systems, run the individual
package checks instead. SQL cancellation tests need at least two dirty I/O
schedulers, as provided by OTP's default configuration.
Dependencies are downloaded by Gleam. Some Erlang dependencies require a C
compiler and build tools, as documented by the packages that use them.

To work on one package, start in `gleam/`.

```sh
cd gleam-protocols/irc
gleam test
```

## Source snapshots

The initial port used these commits from the original Go repository.
The links point to the current source directories.

| Source | Commit |
| --- | --- |
| [`go/protocols`](../go/protocols) | `41c7a9bc59e52d78828d9c532d6ac5f2df86b33c` |
| [`go/sql`](../go/sql) | `aa5ce6dff1679c0557fa73eead310e2667cfade4` |
| [`go/data`](../go/data) | `844b68bfa78148c1d03ec8c675293295c2f46977` |

## Licence

Our code is MIT licensed. Upstream copyright notices are retained in the package
directories. Adapted barcode routines also carry MIT/Apache-2.0 notices in
[`gleam-data/NOTICE`](gleam-data/NOTICE). Dependencies keep their own licences.
