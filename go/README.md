# Go libraries

Protocol, SQL, structured-data, OpenAPI and functional programming libraries for Go.

[Compare these libraries with ecosystem alternatives](../docs/ecosystem/go.md)

## Modules

The eight libraries below are independent Go modules. Each has its own
dependencies, README and version tags. Tags include the full path from the
repository root, for example `go/protocols/irc/vX.Y.Z`.

| Directory | Module | Scope |
| --- | --- | --- |
| [`functionalish`](functionalish) | `github.com/natalie-o-perret/libs/go/functionalish` | Lazy sequences, option, result and tuple types |
| [`data`](data) | `github.com/natalie-o-perret/libs/go/data` | Codecs, traversal, transformations and rendering |
| [`sql`](sql) | `github.com/natalie-o-perret/libs/go/sql` | Zero-reflection, generics-native SQL with explicit column bindings |
| [`api-docs`](api-docs) | `github.com/natalie-o-perret/libs/go/api-docs` | OpenAPI 3.1 from Go types, Scalar and Swagger UI |
| [`protocols/ftp`](protocols/ftp) | `github.com/natalie-o-perret/libs/go/protocols/ftp` | FTP and FTPS client library and server |
| [`protocols/irc`](protocols/irc) | `github.com/natalie-o-perret/libs/go/protocols/irc` | IRC client, server, bouncer and protocol packages |
| [`protocols/sftp`](protocols/sftp) | `github.com/natalie-o-perret/libs/go/protocols/sftp` | SFTP client library and server |
| [`protocols/torrent`](protocols/torrent) | `github.com/natalie-o-perret/libs/go/protocols/torrent` | BitTorrent client library and CLI (BEP 3) |

```sh
go get github.com/natalie-o-perret/libs/go/functionalish@latest
```

## Development

Start in the repository's `go/` directory. Go 1.27 or newer uses `go.work` to
link the libraries and OpenAPI example modules. For instance, the SQL tests
use your local changes to `functionalish`. Set `GOWORK=off` to test against
released dependencies as CI does.

```sh
cd sql
go test ./...
```

## Releases

The [Go release job](../.github/workflows/go-release.yml) uses conventional
commits since each library's last `go/<directory>/vX.Y.Z` tag. A `feat` bumps
the minor version. A `fix` or `perf` bumps the patch version. A breaking change
bumps the minor version below v1. From v1 onwards, it requires a new `/vN`
module path and a manual tag.

## History

These modules originated in go-functionalish, go-data, go-sql, go-api-docs
and go-protocols. When migrating a project, update its imports and module
requirements together, then run `go mod tidy`.

## Licence

MIT. Each module keeps its own `LICENSE`, and `api-docs` keeps its third-party notices.
