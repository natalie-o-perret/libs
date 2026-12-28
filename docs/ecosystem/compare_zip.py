"""Read the first member through bsdtar and one libs CLI. Never write members."""
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile


def compare(command):
    payload = bytes(range(256))
    print(subprocess.check_output(["bsdtar", "--version"], text=True).strip())
    print("case,reader,exit,bytes")
    with tempfile.TemporaryDirectory() as folder:
        for case in ("valid", "parent-path", "bad-crc"):
            path = Path(folder) / (case + ".zip")
            with zipfile.ZipFile(path, "w", zipfile.ZIP_STORED) as archive:
                archive.writestr("first", payload)
                archive.writestr("../outside" if case == "parent-path" else "second", b"original")
            if case == "bad-crc":
                path.write_bytes(path.read_bytes().replace(b"original", b"modified"))
            for reader, args in (
                ("bsdtar", ["bsdtar", "-xOf", path, "first"]),
                ("libs", [*command, "read", path, "0"]),
            ):
                proc = subprocess.run(args, capture_output=True, timeout=60, stdin=subprocess.DEVNULL)
                print(f"{case},{reader},{proc.returncode},{len(proc.stdout)}")
                # Let the reference behaviour vary by version. A silent broken
                # reader must never be counted as a pass on the negative cases.
                if proc.returncode < 0 or (proc.returncode == 0 and proc.stdout != payload):
                    raise SystemExit(f"{reader} returned invalid data for {case}")
                if case == "valid" and proc.returncode:
                    raise SystemExit(proc.stderr.decode(errors="replace")[-500:])
                if case != "valid" and reader == "libs" and (proc.returncode == 0 or proc.stdout):
                    raise SystemExit(f"unexpected libs result for {case}")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit("usage: python3 compare_zip.py COMMAND [ARG ...]")
    compare(sys.argv[1:])
