#!/usr/bin/env bash
# Stage a separate workspace so measurement dependencies never change package locks.
set -eu
out=$1
mkdir -p "$out/compare"
cp -R blood/{api-docs,bench,data,functionalish,media,protocols,sql,tui} "$out/"
cp benchmarks/blood/*.blood "$out/compare/"
sed 's/members: \[/members: ["compare",/' blood/workspace.blood >"$out/workspace.blood"
cp blood/package.lock "$out/"
