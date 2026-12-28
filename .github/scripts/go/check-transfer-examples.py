"""Compile each complete Go example without running any network calls."""
import os
from pathlib import Path
import re
import subprocess
import tempfile

root = Path(__file__).resolve().parents[3] / "go"
with tempfile.TemporaryDirectory() as scratch:
    for name in ("ftp", "sftp"):
        module = root / "protocols" / name
        readme = (module / "README.md").read_text()
        examples = re.findall(r"^```go\n(.*?)^```", readme, re.S | re.M)
        if not examples:
            raise SystemExit(f"No Go examples in {name}")
        for i, example in enumerate(examples, 1):
            path = Path(scratch) / f"{name}{i}.go"
            path.write_text(example)
            subprocess.run(
                ["go", "build", "-mod=readonly", "-o", os.devnull, path],
                env=dict(os.environ, GOWORK="off"), cwd=module, check=True,
            )
            print("Compiled", path.name)
