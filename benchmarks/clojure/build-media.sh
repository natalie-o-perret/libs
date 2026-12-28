#!/usr/bin/env bash
# Build the existing media entry point ahead of time, in a fresh directory.
set -euo pipefail
out=${1:?usage: build-media.sh NEW_DIRECTORY}
mkdir "$out"
out=$(cd "$out" && pwd -P)
cd "$(dirname "$0")/../../clojure/data"
cp=$(clojure -Spath)
mkdir "$out/classes"
CLASSES="$out/classes" java -cp "$cp" clojure.main -e \
  '(binding [*compile-path* (System/getenv "CLASSES")] (compile (quote clojure-libs.data.media)))' >&2
# The local src directory has been compiled. Keep the launcher independent of cwd.
{
  echo '#!/usr/bin/env bash'
  printf 'exec java -XX:TieredStopAtLevel=1 -cp %q clojure.main -m clojure-libs.data.media "$@"\n' "$out/classes:${cp#src:}"
} > "$out/media"
chmod +x "$out/media"
