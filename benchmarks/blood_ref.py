"""Extra operations and case mapping for the Blood comparison driver."""
from concurrent.futures import ThreadPoolExecutor
import ftplib
from itertools import accumulate, islice
import json
import operator
import posixpath
import secrets
import sqlite3

import irctokens
import paramiko
import zxingcpp

from reference import b64, compact


def mask(s):
    data = json.loads(s)
    original = data.copy()
    data["id"] = secrets.token_hex(8)
    return "changed" if original != data else "unchanged"


def encode(s):
    return zxingcpp.write_barcode(zxingcpp.BarcodeFormat.QRCode, s, 160, 160)


def validate(name):
    if not name or name in (".", "..") or any(c in name for c in "/\\\0"):
        raise ValueError(name)
    return name


def sftp_request(s):
    hello = paramiko.Message(paramiko.Message().add_int(3).asbytes())
    if hello.get_int() != 3:
        raise ValueError("version")
    return b64(paramiko.Message().add_int(1).add_string(s).asbytes())


def confine(s):
    return "/".join(validate(n) for n in s.split("/") if n and n != ".")


def blood_cases(shared):
    mapping = {1: 6, 2: 8, 3: 9, 4: 11, 5: 10, 6: 19, 8: 3, 10: 12, 11: 13, 12: 16,
               31: 1, 32: 2, 35: 26, 36: 27, 37: 28, 38: 33, 39: 35, 40: 36,
               41: 49, 42: 50, 43: 51, 44: 31, 49: 52, 52: 56, 53: 60, 54: 58, 55: 61,
               57: 37, 58: 43, 60: 40, 61: 44, 62: 46, 63: 39, 64: 41, 65: 42}
    import jmespath
    import jsonpointer
    db = sqlite3.connect(":memory:")
    pool = ThreadPoolExecutor(max_workers=2)

    def tx(query):
        db.execute("BEGIN")
        with db:
            return str(db.execute(query).fetchone()[0])

    return {
        **{i: shared[n] for i, n in mapping.items()},
        7: ("Decode object and resolve JSON Pointer", "json + jsonpointer", "/a~1b/0",
            lambda s: compact(jsonpointer.resolve_pointer(json.loads('{"a/b":["hit"]}'), s))),
        9: ("Decode object and select first item", "json + JMESPath search", "body[0]",
            lambda s: compact(jmespath.search(s, json.loads('{"body":["hit"]}')))),
        13: ("Decode and mask one ID, verify changed", "json + secrets.token_hex", '{"id":"0123456789abcdef"}', mask),
        14: ("QR encode then read back text", "zxing-cpp Python", "hello",
             lambda s: zxingcpp.read_barcode(encode(s)).text),
        15: ("QR render, verify minimum image size", "zxing-cpp Python", "hello",
             lambda s: "1" if min(encode(s).shape) >= 160 else "0"),
        21: ("Bind one integer column", "Python dict + int", "42",
             lambda s: str(dict(zip(["id"], [int(s)]))["id"])),
        22: ("In-memory SQLite fetch one integer", "sqlite3", "SELECT 42 AS id",
             lambda s: str(db.execute(s).fetchone()[0])),
        23: ("SQLite transaction, read one integer and commit", "sqlite3", "SELECT 42 AS id", tx),
        24: ("Combine two present integers", "Python pair + sum", "23", lambda s: str(sum((int(s), 1)))),
        25: ("Accumulate two validation failures", "Python list comprehension", "bad",
             lambda s: ",".join(err for err in (s, None, "last") if err is not None)),
        26: ("Prefix sums of four integers to JSON", "itertools.accumulate", "1",
             lambda s: compact(list(accumulate([int(s), 2, 3, 4], initial=0)))),
        27: ("Project keys preserving duplicates", "Python itemgetter", "x",
             lambda s: ",".join(map(operator.itemgetter(0), [(s, 1), ("b", 2), (s, 3)]))),
        28: ("First eight integers of lazy range to JSON", "itertools.islice", "1000000",
             lambda s: compact(list(islice(range(1, int(s)), 8)))),
        29: ("Two-worker double eight integers to JSON", "ThreadPoolExecutor", "1",
             lambda s: compact(list(pool.map(lambda x: x * 2, [int(s), 2, 3, 4, 5, 6, 7, 8])))),
        30: ("Collect eight successive values without errors", "Python range + list", "8",
             lambda s: compact(list(range(int(s))))),
        33: ("Encode string schema with description", "Python json", "task",
             lambda s: compact({"description": s, "type": "string"})),
        34: ("Bind string query parameter from JSON", "Python json", '{"name":"test"}',
             lambda s: json.loads(s)["name"]),
        45: ("Extract quoted FTP working directory", "ftplib.parse257", '"/a""b" directory',
             lambda s: ftplib.parse257("257 " + s)),
        48: ("Resolve relative virtual FTP path", "posixpath", "a/../b",
             lambda s: posixpath.normpath(posixpath.join("/home", s))),
        50: ("Accept SFTP v3 and prepare first STAT payload", "Paramiko Message", "/tmp/file", sftp_request),
        51: ("Confine path and drop dot segments", "Python segment validation", "/home/./data", confine),
        56: ("Validate single output path component", "Python segment validation", "demo.txt", validate),
        59: ("Split and parse CRLF IRC frame", "irctokens StatefulDecoder", "PING foo\r\n",
             lambda s: "\n".join(line.format() for line in irctokens.StatefulDecoder().push(s.encode()))),
    }
