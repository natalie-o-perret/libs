"""Fresh bgit and Git processes on identical single-commit bare repositories."""
import itertools
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from paired import compare


def main(bgit):
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    env.update(GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull,
               GIT_AUTHOR_NAME="Bench", GIT_AUTHOR_EMAIL="bench@example.org")

    def run(*args):
        return subprocess.check_output(args, env=env, stdin=subprocess.DEVNULL, timeout=30)

    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        a, b = root / "a.git", root / "b.git"
        data = bytes(range(256)) * 256
        sample = root / "sample"
        sample.write_bytes(data)
        run(bgit, "init", a)
        oid = run(bgit, "commit", a, "main", "docs/sample", sample, "Initial").strip()
        shutil.copytree(a, b)
        left, right = itertools.count(), itertools.count()
        compare(66, "CLI create a local branch at HEAD", "git branch",
                lambda: run(bgit, "branch", a, f"feature-{next(left)}"),
                lambda: run("git", "-C", b, "branch", f"feature-{next(right)}"), b"")
        for repo in (a, b):
            refs = run("git", "-C", repo, "for-each-ref", "--format=%(objectname)",
                       "refs/heads/feature-*").splitlines()
            if refs != [oid] * 8:
                raise ValueError(f"{repo}: expected eight branches pointing at the original commit")
        compare(67, "CLI print a 64 KiB binary blob", "git show",
                lambda: run(bgit, "show", a, "HEAD:docs/sample"),
                lambda: run("git", "-C", b, "show", "HEAD:docs/sample"), data)


if __name__ == "__main__":
    main(sys.argv[1])
