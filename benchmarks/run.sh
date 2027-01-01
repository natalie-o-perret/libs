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
export LIBS_PREVIEW=${LIBS_PREVIEW:-1}
if [[ "$LIBS_PREVIEW" == 1 ]]; then
  bash tools/preview/build.sh "$out/libs-preview"
fi
media=("$out/media")
case "$lang" in
  blood)
    bash benchmarks/blood/stage.sh "$out/ws"
    (
      cd "$out/ws"
      blood pkg fetch
      blood build bgit.cli.main --release -o "$out/bgit"
      blood build compare.main --release -o "$out/compare"
      blood build ftpd.main --release -o "$out/ftpd"
      blood build media.cli.main -o "$out/media"
    ) >&2
    ;;
  roc)
    roc build benchmarks/roc/main.roc --opt=speed --output="$out/compare" >&2
    roc build roc/media/apps/media.roc --opt=speed --output="$out/media" >&2
    (cd "$out" && bash "$root/roc/protocols/irc/native/build.sh") >&2
    ;;
  clojure)
    bash benchmarks/clojure/build-media.sh "$out/aot"
    media=("$out/aot/media")
    ;;
  gleam)
    (cd gleam/gleam-media && gleam build) >&2
    media=(erl +S 2:2 +A 1 -noshell -pa "$root"/gleam/gleam-media/build/dev/erlang/*/ebin
      -s gleam_media_cli main -s erlang halt -extra)
    ;;
  go)
    (cd go/data && GOWORK=off go build -o "$out/media" ./media/cmd/media)
    ;;
  *) echo "Unknown language: $lang" >&2; exit 2 ;;
esac

measure() {
  case "$lang" in
    blood|roc)
      python3 -B benchmarks/native.py "$lang" "$out/compare"
      if [[ "$lang" == blood ]]; then
        python3 -B benchmarks/bgit.py "$out/bgit"
        python3 -B benchmarks/listeners.py blood "$out/ftpd"
      else
        python3 -B benchmarks/listeners.py roc "$out/irc-server"
      fi
      ;;
    *) bash "benchmarks/$lang/run.sh" ;;
  esac
  python3 -B benchmarks/media.py "$lang" "${media[@]}"
}

# Each pass starts fresh runtimes and listeners. Every timed CLI call still
# launches its own process, including when BENCH_RESULTS is set.
if [[ -n ${BENCH_RESULTS:-} ]]; then
  BENCH_RESULTS=$(cd "$BENCH_RESULTS" && pwd -P)
  export BENCH_STARTUP
  for pass in 1 2 3; do
    BENCH_STARTUP="$BENCH_RESULTS/$lang-$pass-usage.tsv"
    : > "$BENCH_STARTUP"
    measure > "$BENCH_RESULTS/$lang-$pass.tsv"
    python3 -B benchmarks/startup.py "$BENCH_STARTUP" "$lang" "${media[@]}"
  done
else
  measure
fi
