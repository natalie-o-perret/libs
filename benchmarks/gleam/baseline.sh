#!/usr/bin/env bash
# Keep the current workloads and Hex lockfile, reverting only the local packages.
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
base=6bed53d11aa6cb8d01f25a4e215797e8a65e3753
git -C ../.. archive "$base" gleam | tar -xf - -C "$work"
mkdir -p "$work/benchmarks/gleam"
cp -R gleam.toml manifest.toml src run.sh "$work/benchmarks/gleam/"
export GLEAM_CASES=02,03,08,09,23,26,27,29,30,39,40,41,44
bash "$work/benchmarks/gleam/run.sh"
