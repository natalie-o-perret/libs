#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
exec clojure -J-Xms256m -J-Xmx512m -J-XX:ActiveProcessorCount=2 -J-Djava.awt.headless=true -M -m bench.main "$@"
