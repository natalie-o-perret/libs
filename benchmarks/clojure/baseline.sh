#!/usr/bin/env bash
# Run the same harness against the original implementation of each changed file.
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
base=6bed53d11aa6cb8d01f25a4e215797e8a65e3753
for source in data/src/clojure_libs/data.clj \
              functionalish/src/clojure_libs/functionalish/pseq.clj \
              protocols/irc/src/clojure_libs/protocols/irc/{message,server/state}.clj \
              protocols/torrent/src/clojure_libs/protocols/torrent/{bencode,bitfield,output}.clj; do
  target="$work/${source#*/src/}"
  mkdir -p "$(dirname "$target")"
  git show "$base:clojure/$source" > "$target"
done
if (( $# == 0 )); then set -- 01 20 42 54 55 56 57 60 61; fi
java -cp "$work:$(clojure -Spath)" -Xms256m -Xmx512m -XX:ActiveProcessorCount=2 \
  -Djava.awt.headless=true clojure.main -m bench.main "$@"
