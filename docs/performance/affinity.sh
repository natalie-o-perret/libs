#!/usr/bin/env bash
# Run one workload group at a time. Use two CPU IDs inside the original mask.
set -euo pipefail
out=${1:?usage: bash docs/performance/affinity.sh NEW_DIRECTORY [CPU_LIST]}
pair=${2:-2,3}
mkdir "$out"
out=$(cd "$out" && pwd -P)
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
roc build benchmarks/roc/main.roc --opt=speed --output="$work/compare" >&2
taskset -pc "$$" >&2
for i in 1 2 3 4; do
  run=()
  if [[ $i == 2 || $i == 3 ]]; then run=(taskset -c "$pair"); fi
  "${run[@]}" bash benchmarks/go/run.sh 04 07 08 09 19 22 30 32 35 37 49 51 53 57 59 60 > "$out/go-$i.tsv"
  GLEAM_CASES=22,24,43 "${run[@]}" bash benchmarks/gleam/run.sh > "$out/gleam-$i.tsv"
  "${run[@]}" bash benchmarks/clojure/run.sh 18 23 28 33 34 50 55 > "$out/clojure-$i.tsv"
  "${run[@]}" python3 -B benchmarks/native.py roc "$work/compare" 19 > "$out/roc-$i.tsv"
done
