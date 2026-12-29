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
# JARs keep the class path suitable for HotSpot's dynamic class archive.
(cd "$out/classes" && python3 -m zipfile -c "$out/media.jar" ./*)
cp="$out/media.jar:${cp#src:}"
opts=(-XX:+UseSerialGC -XX:TieredStopAtLevel=1)
# Prime the code only, never a data file. A JVM without CDS can still run the JAR.
if java "${opts[@]}" -XX:ArchiveClassesAtExit="$out/media.jsa" -cp "$cp" clojure.main \
    -e '(Class/forName "clojure_libs.data.media")' >&2 && [[ -s "$out/media.jsa" ]]; then
  opts+=(-Xshare:auto -XX:SharedArchiveFile="$out/media.jsa" -Xlog:cds=off)
fi
{
  echo '#!/usr/bin/env bash'
  printf 'exec java'
  printf ' %q' "${opts[@]}" -cp "$cp" clojure_libs.data.media
  printf ' "$@"\n'
} > "$out/media"
chmod +x "$out/media"
