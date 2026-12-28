# Clojure libraries

Clojure ports of the protocol, SQL, structured-data, OpenAPI and functional
libraries in [`go/`](../go).

The port aims to preserve Go library behaviour. Clojure's persistent collections,
lazy sequences, transducers and threading macros replace the corresponding
Go wrappers. JVM libraries supply established codecs and transports where useful.

[Compare these libraries with ecosystem alternatives](../docs/ecosystem/clojure.md)

## Modules

Each directory has its own `deps.edn` and can be used independently.

| Directory | Scope |
| --- | --- |
| [functionalish](functionalish) | Option, result, validation and sequence operations |
| [data](data) | Codecs, traversal, anonymisation, barcodes and rendering |
| [sql](sql) | Explicit JDBC column mapping, queries and transactions |
| [api-docs](api-docs) | OpenAPI 3.1, HTTP routing and documentation UIs |
| [protocols/ftp](protocols/ftp) | FTP and FTPS |
| [protocols/irc](protocols/irc) | IRC messages, clients, servers and bouncers |
| [protocols/sftp](protocols/sftp) | SFTP framing, clients, server subsystems and SSH daemon |
| [protocols/torrent](protocols/torrent) | BEP 3 BitTorrent |

See [PORTING.md](PORTING.md) and each module's README for compatibility details
and remaining work. Some Go features are still in progress.

## Requirements

Clojure CLI and Java 21 or newer. Dependencies are pinned in each `deps.edn`.

## Use a module

Clone [libs](https://github.com/natalie-o-perret/libs) beside your application.
Add the module you need to your application's `deps.edn`. The library coordinates
and namespaces keep their `clojure-libs` prefix.

```clojure
{:deps {org.clojure/clojure {:mvn/version "1.12.7"}
        clojure-libs/data {:local/root "../libs/clojure/data"}}}
```

```clojure
(require '[clojure-libs.data.json :as json])
(json/unmarshal "{\"hello\":\"world\"}")
;; => {"hello" "world"}
```

For a Git dependency, pin a full commit SHA from this repository and set
`:deps/root` to the module's path under `clojure/`.

```clojure
{:deps {org.clojure/clojure {:mvn/version "1.12.7"}
        clojure-libs/data
        {:git/url "https://github.com/natalie-o-perret/libs.git"
         :git/sha "47ec3723aeae8082ae1531ec8d85840ef2818fe4"
         :deps/root "clojure/data"}}}
```

## Development

Run these commands from `clojure/`.

```sh
clojure -M:fmt-check
clojure -M:lint
clojure -M:check
clojure -M:test
```

`check` loads every production namespace. Clojure does not have a static
typecheck step. `clojure -M:fmt` applies the same formatter used by CI.

To test one module, start in `clojure/` and enter its directory.

```sh
cd functionalish
clojure -M:test
```

The [workspace manifest](deps.edn) links the modules locally. Development
tools are excluded from runtime dependencies.

[JMH benchmarks](bench/README.md) measure runtime and allocations. Pull requests
touching Clojure compare base and head on one runner when a baseline exists.

## Licence

MIT, like the Go source. Third-party dependencies and bundled UI assets retain
their own licences. See [the UI notices](api-docs/THIRD_PARTY_NOTICES.md).
