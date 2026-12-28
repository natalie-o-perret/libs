# libs

Libraries for Blood, Gleam, Go and Roc. Each language keeps its own build
tools and package layout. Run the commands in each guide from its language
directory.

| Language | Start here | IRC |
| --- | --- | --- |
| [Blood](blood/) | [Build and test the workspace](blood/README.md) | [CLI and bouncer](blood/protocols/irc/) |
| [Gleam](gleam/) | [Build the Erlang packages](gleam/README.md) | [CLI and bouncer](gleam/gleam-protocols/irc/) |
| [Go](go/) | [Use the Go modules](go/README.md) | [CLI and bouncer](go/protocols/irc/) |
| [Roc](roc/) | [Build standalone packages](roc/README.md) | [CLI and bouncer](roc/protocols/irc/) |

All four implementations include FTP, IRC, SFTP, BitTorrent and structured
data libraries. The guides describe the features available in each language.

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

## Contributing

Open a pull request against `main`. A change spanning multiple languages can
be reviewed together. CI runs the workflows for the affected directories.
Keep test fixtures and examples alongside the packages they exercise.

## Licence

[MIT](LICENSE). The individual packages retain their original licences and
third-party notices.
