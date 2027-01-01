# Bloody Git

Bloody Git is a local Git library and command-line tool written in Blood.
Both the package and the command are called `bgit`. Create a bare repository,
commit files, inspect history and merge branches by fast-forward. Other Git
clients can clone the result directly.

Blood's `git` package reads objects, packs, references and revisions. The
[writer](repository.blood) builds and compresses Git blobs, trees and commits,
then publishes the new tip with a Git-compatible ref lock. Neither the library
nor the CLI launches a Git subprocess. The [interop tests](repository_tests.blood)
use Git as an independent reader and writer.

[Compare Bloody Git with the SDK and Git](../../docs/ecosystem/blood.md#git).

## Try it

Follow the [workspace setup](../README.md#development). Run these commands in
`blood/` with Git installed for the tests and the final clone.

```sh
blood test bgit
demo=$(mktemp -d)
blood build bgit.cli.main -o "$demo/bgit"
cd "$demo"

export GIT_AUTHOR_NAME='Local author'
export GIT_AUTHOR_EMAIL='author@example.org'
./bgit init demo.git
printf 'Hello\n' > note
./bgit commit demo.git main docs/hello.txt note 'Add a greeting'
./bgit branch demo.git edit main
printf 'Hello again\n' > note
./bgit commit demo.git edit docs/hello.txt note 'Revise the greeting'
./bgit diff demo.git main edit
./bgit merge demo.git main edit
./bgit log demo.git
./bgit show demo.git main:docs/hello.txt

git clone demo.git checkout
./bgit status checkout
```

`branch DIR` lists branches. `branch DIR NAME` starts a branch from HEAD.
`show DIR REV` prints a commit and its first-parent patch. `log` lists up to
100 commits. Set both author variables to control the author and committer.
The CLI defaults to `Local user <local@localhost>`.

To add several files in one commit, supply pairs of repository and local paths.
Use `rm` to commit a deletion. Both commands keep the local input files.

```sh
./bgit commit-many demo.git main 'Add notes' first.txt note docs/second.txt note
./bgit rm demo.git main first.txt 'Remove duplicate'
```

## Use the library

A caller needs `std.sys.Fs` and handles `bgit.Error`. Repository paths point
directly to the bare Git directory. Supply Unix seconds and a Git identity.

```blood
fn example(dir: str) -> str needs { std.sys.Fs } fails { bgit.Error } {
    bgit.init_bare(dir)?
    let author = "Local author <author@example.org>"
    let base = bgit.commit_file(dir, "main", "", "README.md", "Hello\n", "Start", author, 1700000000)?
    bgit.create_branch(dir, "edit", base)?
    let reviewed = bgit.commit_file(dir, "edit", base, "README.md", "Hi\n", "Edit", author, 1700000001)?
    bgit.fast_forward(dir, "main", reviewed, base)?
}
```

- `head(dir, branch)` returns a full object ID or `""` for a missing branch.
  Pass that value back as the expected tip. A stale write fails with `Conflict`.
  A held ref lock returns `Locked`. Re-read before retrying.
- `create_branch` and `fast_forward` accept a local branch name, HEAD or
  a full commit ID as the source. Pass the reviewed ID to merge a specific
  snapshot. Diverging histories return `NotFastForward`.
- `write_blob(dir, data)` stores arbitrary bytes without moving a ref.
  `commit_file` updates a regular file, creates missing parent trees and
  preserves an existing executable bit. It rejects symlinks, submodules
  and directory/file conflicts along the edited path.
- `commit_files` takes a list of changes in place of the path and bytes.
  Use `bgit.Change { path: "a", data: .Some(bytes) }` to write a file or
  `bgit.Change { path: "a" }` to delete it. Changes apply in order, and the
  branch moves only when the entire batch succeeds. Deleting a missing file
  fails with `PathConflict`. Empty parent directories disappear.
- `patch` takes a mutable SDK object store, an optional base commit ID and
  a head commit ID. It limits each input blob to 1 MiB and the patch to 4 MiB.

## Scope

New repositories use SHA-1 and `main`. Existing SHA-1 and SHA-256 repositories
may contain loose or packed objects and refs. Use the files ref backend and
a trusted repository root. Writes check names and reject symlinked ref and
object directories. The owner must prevent other processes from swapping
directories under a writer. Failed ref updates may leave unreachable objects
for Git's normal garbage collection.

Tree paths are UTF-8, at most 64 components and 4096 bytes. Object writes
are limited to 63 MiB. Changes go straight to branches. No staging, checkout,
network transport, reflogs, hooks or three-way merges are implemented here.
Use an existing Git client for those operations.
