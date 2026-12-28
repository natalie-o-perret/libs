"""Check the contents of a local gleam export hex-tarball. No publishing."""

import io
import tarfile
import tomllib
from pathlib import Path


def main():
    package = tomllib.loads(Path("gleam.toml").read_text())
    path = Path("build") / f"{package['name']}-{package['version']}.tar"
    required = {Path("LICENSE"), Path("README.md"), Path("gleam.toml")}
    if Path("NOTICE").exists():
        required.add(Path("NOTICE"))
    for directory in ("src", "priv"):
        required.update(p for p in Path(directory).rglob("*") if p.is_file())
    with tarfile.open(path) as archive:
        content = io.BytesIO(archive.extractfile("contents.tar.gz").read())
    with tarfile.open(fileobj=content, mode="r:gz") as files:
        for item in sorted(required):
            if files.extractfile(item.as_posix()).read() != item.read_bytes():
                raise SystemExit(f"Archive differs from {item}")
    print(f"Verified {path} including {len(required)} project files")


if __name__ == "__main__":
    main()
