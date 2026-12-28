"""Audit the immutable import against a full clone of the combined repository."""
import hashlib
from pathlib import Path
import subprocess
import sys


def git(*args, data=None):
    return subprocess.check_output(["git", *args], input=data, text=True).strip()


def require(actual, expected, label):
    if actual != expected:
        raise SystemExit(f"{label}: expected {expected}, found {actual}")


def main():
    revision = sys.argv[1] if len(sys.argv) > 1 else "HEAD"
    inventory = Path("docs/sources.txt").read_bytes()
    require(hashlib.sha256(inventory).hexdigest(),
            "313b4a6ea5a21e0923a8d631fba68577265d249d471404daf692c24300ff8d0a",
            "Source inventory")
    archive = "refs/remotes/origin/history/sources"
    require(git("show", archive + ":refs.txt"), inventory.decode().strip(), archive)
    tips = set()
    for entry in inventory.decode().splitlines():
        sha, name = entry.split()
        lang, kind, ref = name.split("/", 2)
        if kind == "heads":
            dest = f"refs/remotes/origin/legacy/{lang}/{ref}"
        elif kind == "tags":
            dest = f"refs/tags/legacy/{lang}/{ref}"
        elif kind == "pull":
            dest = sha
        else:
            raise ValueError(name)
        require(git("rev-parse", "--verify", dest), sha, name)
        tips.add(git("rev-parse", "--verify", sha + "^{commit}"))
        if kind == "heads" and ref == "main":
            git("merge-base", "--is-ancestor", sha, revision)
    data = "\n".join(sorted(tips)) + "\n"
    require(git("rev-list", "--count", "--stdin", data=data), "373", "Source commits")
    require(git("rev-list", "--count", "^" + archive, "--stdin", data=data), "0", "Unarchived commits")
    print("All 373 commits and 170 original refs verified. All four default branches are ancestors.")


if __name__ == "__main__":
    main()
