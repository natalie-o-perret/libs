"""Regression tests for the shared archive reader. Put libs-archive on PATH."""
import gzip
import os
from pathlib import Path
import stat
import subprocess
import tempfile
import unittest
import zipfile


class ArchiveTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.file = Path(folder.name) / "input"

    def check(self, expected, *index):
        command = ["libs-archive", "read" if index else "entries", self.file, *index]
        result = subprocess.run(command, env={**os.environ, "LC_ALL": "C"},
                                capture_output=True, timeout=15)
        if expected is None:
            self.assertGreater(result.returncode, 0)
            self.assertEqual(result.stdout, b"")
        else:
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout, expected)

    def rejected(self):
        self.check(None)
        self.check(None, "0")

    def test_empty_files(self):
        self.file.touch()
        self.rejected()
        with zipfile.ZipFile(self.file, "w") as archive:
            archive.comment = b"empty"
        self.check(b"")
        self.check(None, "0")
        self.file.write_bytes(gzip.compress(b""))
        self.check(b"0\tdata\n")
        self.check(b"", "0")

    def test_zip_directory_and_links(self):
        for name in ("/absolute", "a/../b", "C:/file", "tab\tname", "dir/", "link"):
            with self.subTest(name=name):
                with zipfile.ZipFile(self.file, "w") as archive:
                    archive.writestr("safe", b"first")
                    entry = zipfile.ZipInfo(name)
                    entry.create_system = 3
                    mode = {"link": stat.S_IFLNK, "dir/": stat.S_IFDIR}.get(name, stat.S_IFREG)
                    entry.external_attr = (mode | 0o700) << 16
                    archive.writestr(entry, b"second")
                self.rejected()

    def test_zip_requires_central_directory(self):
        with zipfile.ZipFile(self.file, "w") as archive:
            archive.writestr("été", b"abc")
        self.check("3\tété\n".encode())
        self.file.write_bytes(self.file.read_bytes().split(b"PK\x01\x02")[0])
        self.rejected()

    def test_header_count_limit(self):
        with zipfile.ZipFile(self.file, "w") as archive:
            for i in range(10001):
                archive.writestr(str(i), b"")
        self.rejected()

    def test_listing_limit(self):
        with zipfile.ZipFile(self.file, "w") as archive:
            for i in range(1024):
                archive.writestr(str(i) + "x" * 1024, b"")
        self.check(None)
        self.check(b"", "0")

    def test_compressed_zero_prefix(self):
        for data in (bytes(512), bytes(1024) + b"tail"):
            self.file.write_bytes(gzip.compress(data))
            self.check(f"{len(data)}\tdata\n".encode())
            self.check(data, "0")

    def test_selected_member_across_buffer_boundaries(self):
        for size in (65535, 65536, 65537, 3 * 65536 + 1):
            with self.subTest(size=size):
                data = bytes(range(256)) * (size // 256) + bytes(range(size % 256))
                with zipfile.ZipFile(self.file, "w", zipfile.ZIP_DEFLATED) as archive:
                    archive.writestr("a", b"before")
                    archive.writestr("selected", data)
                    archive.writestr("b", b"after")
                self.check(data, "1")
                self.check(b"after", "2")

    def test_compressed_member_limit(self):
        # The filter does not provide a size header. Count decoded bytes.
        with gzip.open(self.file, "wb", compresslevel=1) as stream:
            for _ in range(64):
                stream.write(bytes(1024 * 1024))
            stream.write(b"x")
        self.rejected()


if __name__ == "__main__":
    unittest.main()
