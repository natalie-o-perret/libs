#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
export GOWORK=off GOMAXPROCS=${GOMAXPROCS:-4}
tools=$(mktemp -d)
trap 'rm -rf "$tools"' EXIT
build=(-mod=readonly)
if [[ -n ${GO_BENCH_OVERLAY:-} ]]; then
  build+=(-overlay "$GO_BENCH_OVERLAY")
fi
go build "${build[@]}" -o "$tools/" tool
go build "${build[@]}" -o "$tools/measure" .
BENCH_BIN="$tools" "$tools/measure" "$@"
if [[ -n ${BENCH_STARTUP:-} ]]; then
  python3 -B ../startup.py "$BENCH_STARTUP" goapi-gen "$tools/goapi-gen"
fi
