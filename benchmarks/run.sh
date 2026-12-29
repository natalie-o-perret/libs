#!/usr/bin/env bash
# stdout is the checked, tab-separated stream. Diagnostics belong on stderr.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
lang=${1:?usage: bash benchmarks/run.sh blood|clojure|gleam|go|roc}
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
export PATH="$out:$PATH"
cc -std=c11 -O2 tools/archive/main.c -larchive -o "$out/libs-archive"
case "$lang" in
  blood)
    bash benchmarks/blood/stage.sh "$out/ws"
    (
      cd "$out/ws"
      blood pkg fetch
      blood build compare.main --release -o "$out/compare"
      blood build ftpd.main --release -o "$out/ftpd"
      blood build media.cli.main -o "$out/media"
    ) >&2
    python3 -B benchmarks/native.py blood "$out/compare"
    python3 -B benchmarks/listeners.py blood "$out/ftpd"
    ;;
  roc)
    roc build benchmarks/roc/main.roc --opt=speed --output="$out/compare" >&2
    roc build roc/media/apps/media.roc --output="$out/media" >&2
    (cd "$out" && bash "$root/roc/protocols/irc/native/build.sh") >&2
    python3 -B benchmarks/native.py roc "$out/compare"
    python3 -B benchmarks/listeners.py roc "$out/irc-server"
    ;;
  clojure)
    bash benchmarks/clojure/run.sh
    bash benchmarks/clojure/build-media.sh "$out/aot"
    python3 -B benchmarks/media.py clojure "$out/aot/media"
    exit
    ;;
  gleam)
    bash benchmarks/gleam/run.sh
    cd gleam/gleam-media
    gleam build >&2
    python3 -B ../../benchmarks/media.py gleam erl +S 2:2 -noshell -pa build/dev/erlang/*/ebin \
      -s gleam_media_cli main -s erlang halt -extra
    exit
    ;;
  go)
    bash benchmarks/go/run.sh
    (cd go/data && GOWORK=off go build -o "$out/media" ./media/cmd/media)
    ;;
  *) echo "Unknown language: $lang" >&2; exit 2 ;;
esac
python3 -B benchmarks/media.py "$lang" "$out/media"
