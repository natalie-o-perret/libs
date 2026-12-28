# Moving to libs

Each original default branch was merged with its Git objects unchanged.
Commits before the import still use their original paths. To inspect an
older file, use its original revision and omit the language prefix.

| Original repository | Folder | Last imported main commit |
| --- | --- | --- |
| [blood-libs](https://github.com/natalie-o-perret/libs/tree/legacy/blood/main) | [blood](../blood) | `3e16b0ffcac7aacde9867aea9784b556d06d0f2f` |
| [clojure-libs](https://github.com/natalie-o-perret/libs/tree/legacy/clojure/main) | [clojure](../clojure) | `924652856dd193ee607d3ba310df24ddaaba00ca` |
| [gleam-libs](https://github.com/natalie-o-perret/libs/tree/legacy/gleam/main) | [gleam](../gleam) | `60409ae6fd18c450dddee1fd251c6ebeff4f0ae6` |
| [go-libs](https://github.com/natalie-o-perret/libs/tree/legacy/go/main) | [go](../go) | `5b1173f67db7e90b776a1cf7b1a85df045a8fd77` |
| [roc-libs](https://github.com/natalie-o-perret/libs/tree/legacy/roc/main) | [roc](../roc) | `056f7bf614a1ae790009469fee16e38085ed7d3d` |

## Imports and builds

- In Blood and Roc, run the original workspace or package commands from
  `blood/` or `roc/`. Package and namespace names are unchanged.
- In Clojure, use the [module examples](../clojure/README.md) with
  `:git/url "https://github.com/natalie-o-perret/libs.git"`, a commit
  containing the import and `:deps/root "clojure/<module>"`. The library
  coordinates and namespaces keep their `clojure-libs` prefix.
- In Gleam, use the package under `gleam/`, for example
  `gleam/gleam-protocols/irc`. Hex package names are unchanged.
- In Go, replace `github.com/natalie-o-perret/go-libs/` with
  `github.com/natalie-o-perret/libs/go/` in imports and module requirements.
  Each module is independently versioned. Tags take the form
  `go/<module>/vX.Y.Z`. Until a module has its first tag, use a commit
  containing the migrated module or resolve `@main` and commit the
  resulting pseudo-version. Run `go mod tidy` in the consuming module.
  A fresh build using an old module path may fail if the original source
  is no longer available.

For example, after changing the imports of a project using Functionalish, run

```sh
go get github.com/natalie-o-perret/libs/go/functionalish@v1.10.0
go mod tidy
go test ./...
```

## History

The [first inventory](sources.txt) records 170 refs for Blood, Gleam, Go
and Roc. The `history/sources` branch preserves all 373 commits, including
closed PRs and deleted branch tips still present in GitHub's PR refs.
Both branches and the PR in the [Clojure inventory](clojure-sources.txt)
are reachable from its imported default branch, covering eight more commits.

Only the original default branches were integrated into the working tree.
Git history excludes GitHub discussions, review records and release assets.

Original branches are available at `origin/legacy/<language>/<branch>`.
The old version tags are under `legacy/go/<original-tag>`. They retain
their original Git objects and refer to the old Go module paths. Use
`go/<module>/vX.Y.Z` for the new paths.

A full clone includes the archive. To inspect an original change, look up
its SHA in the inventory and use `git show`. For an annotated tag the SHA
identifies the tag object itself.

```sh
git show 5b1173f67db7e90b776a1cf7b1a85df045a8fd77:protocols/irc/go.mod
git log --first-parent --oneline main
git log --oneline origin/history/sources
git show legacy/go/functionalish/v1.10.0:functionalish/go.mod
python3 conformance/history.py
```
