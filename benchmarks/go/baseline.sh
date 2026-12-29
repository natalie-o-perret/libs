#!/usr/bin/env bash
# Use today's benchmark code and modules with the pre-optimisation Go sources.
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 - "$work" <<'PY'
import json
from pathlib import Path
import subprocess
import sys

revision = "6bed53d11aa6cb8d01f25a4e215797e8a65e3753"
files = [
    "api-docs/openapi/router.go",
    "data/anonymize/string.go",
    "functionalish/kv/kv.go",
    "functionalish/set/set.go",
    "functionalish/taskseq/taskseq.go",
    "functionalish/validation/validation.go",
    "protocols/irc/client/xdcc/xdcc.go",
    "protocols/irc/irc/mode.go",
    "protocols/irc/server/mode/set.go",
    "protocols/irc/bouncer/history/device.go",
    "protocols/sftp/sftp/packet.go",
    "protocols/torrent/bitfield/bitfield.go",
]
directory = Path(sys.argv[1]).resolve()
replace = {}
for path in files:
    original = directory / path.replace("/", "_")
    original.write_bytes(subprocess.check_output(["git", "show", f"{revision}:go/{path}"]))
    replace[str((Path("../../go") / path).resolve())] = str(original)
harness = Path("functional.go").resolve()
adapter = directory / "functional.go"
code = harness.read_text().replace(".ToMapWithCapacity(len(dict))", ".ToMap()")
start = code.index("validation.CollectErrors(xs")
end = code.index("})", start) + 2
adapter.write_text(code[:start] + code[start:end].replace("CollectErrors", "Traverse") +
                   ".UnwrapErrors()" + code[end:])
replace[str(harness)] = str(adapter)
(directory / "base.json").write_text(json.dumps({"Replace": replace}))
PY
GO_BENCH_OVERLAY="$work/base.json" bash run.sh 01 10 20 24 25 28 45 46 48 50 51 52 53 55
