#!/usr/bin/env bash
# Stage a separate workspace so measurement dependencies never change package locks.
set -eu
out=$1
mkdir -p "$out/compare"
cp -R blood/{api-docs,bench,data,functionalish,media,protocols,sql,tui} "$out/"
# The historical baseline predates the Git package.
if [[ -d blood/git ]]; then cp -R blood/git "$out/"; fi
cp benchmarks/blood/*.blood "$out/compare/"
sed 's/members: \[/members: ["compare",/' blood/workspace.blood >"$out/workspace.blood"
cp blood/package.lock "$out/"
