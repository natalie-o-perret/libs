# Bloody Git CLI

Run `bgit --help` to list the commands.

[Build the CLI and try the commands](../README.md#try-it) or
[compare it with Git](../../../docs/ecosystem/blood.md#gitcli).

Run the [interoperability test](test.sh) from the Blood workspace with Git
installed. It creates a temporary repository, clones it, pushes a commit back
and checks that bgit can read the packed result.

```sh
blood build bgit.cli.main -o ./bgit
sh git/cli/test.sh "$PWD/bgit"
```
