#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
gleam build >&2
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
export BENCH_SCRATCH="$scratch"
mkdir "$scratch/host" "$scratch/user"
ssh-keygen -q -t ed25519 -N "" -f "$scratch/host/ssh_host_ed25519_key"
ssh-keygen -q -t ed25519 -N "" -f "$scratch/user/id_ed25519"
cp "$scratch/user/id_ed25519.pub" "$scratch/user/authorized_keys"
erl +S 2:2 -noshell -pa build/dev/erlang/*/ebin -s bench_runner run -s erlang halt
