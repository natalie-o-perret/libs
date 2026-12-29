#!/usr/bin/env bash
# Compile only the affected cases using the original libraries and current driver.
set -euo pipefail
cd "$(dirname "$0")/.."
lang=${1:?usage: bash benchmarks/baseline-native.sh blood|roc}
case "$lang" in
  blood|roc) ;;
  *) echo "Expected blood or roc" >&2; exit 2 ;;
esac
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
base=6bed53d11aa6cb8d01f25a4e215797e8a65e3753
git archive "$base" "$lang" | tar -xf - -C "$out"
mkdir "$out/benchmarks"
cp -R "benchmarks/$lang" "$out/benchmarks/"
case "$lang" in
  blood)
    (
      cd "$out"
      bash benchmarks/blood/stage.sh "$out/ws"
      cd "$out/ws"
      blood pkg fetch
      blood build compare.main --release -o "$out/compare"
    ) >&2
    ;;
  roc)
    roc build "$out/benchmarks/roc/main.roc" --opt=speed --output="$out/compare" >&2
    ;;
esac
mapfile -t ids < <(cut -f1 "benchmarks/$lang/before.tsv")
python3 -B benchmarks/native.py "$lang" "$out/compare" "${ids[@]}"
