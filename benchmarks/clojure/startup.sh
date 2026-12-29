#!/usr/bin/env bash
# End-to-end ZIP read, including a fresh JVM in each sample.
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
bash build-media.sh "$work/aot"
export PYTHONPATH="$PWD/.."
cd ../../clojure/data
python3 - "$(clojure -Spath)" "$work/aot/media" <<'PY'
from pathlib import Path
import sys
import tempfile
import zipfile

from media import command
from paired import compare

_, cp, launcher = sys.argv
with tempfile.TemporaryDirectory() as directory:
    path = Path(directory) / "input.zip"
    expected = bytes(range(256)) * 576
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("first", expected)
    compare(13, "CLI read only ZIP member (144 KiB)", "JVM source then packaged AOT launcher",
            lambda: command("java", "-cp", cp, "clojure.main", "-m", "clojure-libs.data.media",
                            "read", path, "0"),
            lambda: command(launcher, "read", path, "0"),
            expected)
PY
