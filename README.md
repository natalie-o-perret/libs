# libs

Libraries for Blood, Clojure, Gleam, Go and Roc. Each language keeps its own build
tools and package layout. Run the commands in each guide from its language
directory.

| Language | Start here | IRC | Ecosystem |
| --- | --- | --- | --- |
| [Blood](blood/) | [Build and test the workspace](blood/README.md) | [CLI and bouncer](blood/protocols/irc/) | [Compare](docs/ecosystem/blood.md) |
| [Clojure](clojure/) | [Use the JVM modules](clojure/README.md) | [Client, server and bouncer](clojure/protocols/irc/) | [Compare](docs/ecosystem/clojure.md) |
| [Gleam](gleam/) | [Build the Erlang packages](gleam/README.md) | [CLI and bouncer](gleam/gleam-protocols/irc/) | [Compare](docs/ecosystem/gleam.md) |
| [Go](go/) | [Use the Go modules](go/README.md) | [CLI and bouncer](go/protocols/irc/) | [Compare](docs/ecosystem/go.md) |
| [Roc](roc/) | [Build standalone packages](roc/README.md) | [CLI and bouncer](roc/protocols/irc/) | [Compare](docs/ecosystem/roc.md) |

All five implementations include FTP, IRC, SFTP, BitTorrent and structured
data libraries. The guides describe the features available in each language.

## Choosing a library

[Compare each component with ecosystem alternatives](docs/ecosystem/README.md).
The inventory links to code and tests, explains where other libraries fit
better and links to [benchmarks for each component](benchmarks/README.md).
See [six full passes after optimisation](docs/performance/README.md),
[CLI startup](docs/performance/startup.md) and [the 29 variable comparisons](docs/performance/variation.md).
The [earlier measurements](benchmarks/changes.md) remain available.

## Images, audio, video and archives

[Open a local file](docs/media.md) from any of the five languages. Read media
metadata, decode the first frame or a one-second audio preview, or list and
read compressed files in memory. The [shared tests](tools/check_media.py)
check the decoded bytes and error cases against the same fixtures.

## Updating an existing checkout

Clone the combined repository and enter the directory for your language.

```sh
git clone https://github.com/natalie-o-perret/libs.git
cd libs/go
go work edit -json
```

Go imports now start with `github.com/natalie-o-perret/libs/go/`. Update the
module requirement and the imports together. See the [migration guide](docs/migration.md)
for version tags, historical branches and the original Git commits.

## Cross-language tests

[Run the IRC conformance suite](conformance/irc/devices.py) on Linux to test
Blood, Clojure, Gleam, Go and Roc together. Each of the 25 server and
bouncer pairs uses two TLS upstreams and two devices per network. The
test checks network isolation, duplicate logins, missed messages and
replay after restart. With `--clients`, all five interactive clients
then exchange private messages on each restored connection. This covers
125 client, bouncer and server combinations.

See [the workflow](.github/workflows/conformance.yml) for the pinned tools
and build steps. Install Python bcrypt and JDK 21 for the Clojure TLS fixtures.
Once the binaries are built, run

```sh
python3 conformance/irc/devices.py --clients
python3 conformance/irc/devices.py --server roc --bouncer clojure --client go
```

## Contributing

Open a pull request against `main`. A change spanning multiple languages can
be reviewed together. CI runs the workflows for the affected directories.
Keep test fixtures and examples alongside the packages they exercise.

## Dependency updates

[Merge Dependabot](.github/workflows/dependabot-merge.yml) merges updates of
any version targeting `main` once every applicable PR workflow and reported
check or status succeeds on the current head. Only same-repository Dependabot
PRs with verified bot commits qualify. A manual commit, a change request or
a merge restriction keeps the PR open.

The job reads its policy from `main`, checks the exact SHA again at merge
time and explicitly starts the affected post-merge workflows, including Go
releases. It retries hourly and can be run manually from Actions on `main`.

## Licence

[MIT](LICENSE). The individual packages retain their original licences and
third-party notices.
