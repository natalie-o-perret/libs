"""Executable reference implementations for Roc and Blood.

These compare observable operations, including the reported projection.
Python recipes explicitly name their building blocks. They only implement the
work described in the row, e.g. an IRC registration, never an entire daemon.
"""
import base64
import collections
import email.parser
import ftplib
import hashlib
import io
import json
import poplib
import re
import smtplib
import struct
import tomllib
import urllib.parse
from xml.etree import ElementTree

import irctokens
import jinja2
import jmespath
import json5
import jsonpointer
import libtorrent as lt
import paramiko
from prompt_toolkit.input.vt100_parser import Vt100Parser
from pygments.lexers import JsonLexer, XmlLexer
import requests
from ruamel.yaml import YAML
from urllib3.util.retry import Retry


def validate_json(source):
    json.loads(source)
    return "valid"


def compact(value):
    return json.dumps(value, separators=(",", ":"), sort_keys=True, ensure_ascii=False)


def b64(data):
    return base64.b64encode(data).decode()


def page(script, init):
    env = jinja2.Environment(autoescape=True)
    view = env.from_string(
        '<!DOCTYPE html><html><head><title>{{ title }}</title><meta charset="utf-8"/>'
        '<meta name="viewport" content="width=device-width, initial-scale=1"/>'
        '</head><body><div id="mount"></div><script src="{{ script }}"></script>'
        '<script>' + init + '</script></body></html>'
    )

    def render(title):
        html = view.render(title=title, script=script, url="/openapi.json")
        return str(int("<title>A &amp; B</title>" in html and "/openapi.json" in html))
    return render


def visit(obj):
    if isinstance(obj, dict):
        return 1 + sum(visit(obj[k]) for k in sorted(obj))
    if isinstance(obj, list):
        return 1 + sum(map(visit, obj))
    return 1


def tree(source):
    return "".join(f"└── {compact(k)}: {compact(v)}\n" for k, v in json.loads(source).items())


def gron(source):
    return "json = {};\n" + "".join(f"json.{k} = {compact(v)};\n" for k, v in json.loads(source).items())


def keys(s):
    events = []
    parser = Vt100Parser(events.append)
    parser.feed(s)
    parser.flush()
    return str(len(events))


def mouse(s):
    button, x, y, _ = re.fullmatch(r"(\d+);(\d+);(\d+)([Mm])", s).groups()
    if not (int(button) <= 255 and 0 < int(x) <= 65535 and 0 < int(y) <= 65535):
        raise ValueError(s)
    return f"{int(x)-1},{int(y)-1}"


def ftp_reply(s):
    ftp = ftplib.FTP()
    ftp.file = io.StringIO(s)
    return ftp.getresp()[:3]


def smtp_reply(s):
    smtp = smtplib.SMTP(local_hostname="localhost")
    smtp.file = io.BytesIO(s.encode())
    return str(smtp.getreply()[0])


def pop_reply(s):
    # POP3's parser reads a file-like object, no network in this workload.
    pop = poplib.POP3.__new__(poplib.POP3)
    pop.file = io.BytesIO(s.encode())
    pop._debugging = 0
    return pop._getresp()[4:].decode()


def attributes(size):
    attr = paramiko.SFTPAttributes()
    attr.st_size = int(size)
    msg = paramiko.Message()
    attr._pack(msg)
    return b64(msg.asbytes())


def register(nick):
    return "\n".join((irctokens.build("NICK", [nick]).format(),
                       irctokens.build("USER", ["user", "0", "*", "Real Name"]).format()))


def attach(nick):
    if not re.fullmatch(r"[a-zA-Z][a-zA-Z0-9_-]*", nick):
        raise ValueError(nick)
    members = {0: (nick, [])}
    connections = {1: 0}
    accounts = {"account": 0}
    if accounts["account"] != connections[1]:
        raise ValueError(nick)
    return members[connections[1]][0]


def start_proxy(nick):
    session = {"nick": nick, "upstream": register(nick), "history": collections.deque(maxlen=50),
               "channels": {}, "downstream": None}
    return session["upstream"]


def load_snapshot(s):
    version, owner, port, nick, channels, messages, *rest = s.splitlines()
    if (version, owner, port) != ("roc-irc-v1", "account", "6667"):
        raise ValueError(s)
    if int(channels) + int(messages) != len(rest) or not re.fullmatch("[a-z]+", nick):
        raise ValueError(s)
    for line in rest[int(channels):]:
        if irctokens.tokenise(line).command not in ("NOTICE", "PRIVMSG"):
            raise ValueError(line)
    return nick


def parse_modes(s):
    current = ""
    changes = []
    args = iter(("alice", "bob"))
    for c in s:
        if c in "+-":
            current = c
        elif c in "ov":
            changes.append((current, c, next(args)))
    return "".join(sign + mode for sign, mode, _ in changes)


def piece(data):
    return str(int(hashlib.sha1(data.encode()).hexdigest() == "a9993e364706816aba3e25717850c26c9cd0d89d"))


def cases():
    xml = "<root><x>hello</x></root>"
    obj = '{"a":[1,2,3],"b":true,"c":"hello"}'
    line = ":bob!u@host PRIVMSG #chat :hello there"
    yaml = YAML(typ="safe")
    retry = Retry()
    lexer = JsonLexer(ensurenl=False)
    xml_lexer = XmlLexer(ensurenl=False)
    # A real v1 single-file torrent with exactly one piece.
    torrent = lt.bencode({b"info": {b"length": 3, b"name": b"demo",
                         b"piece length": 16384, b"pieces": b"x" * 20}}).decode()
    scalar = page("https://cdn.jsdelivr.net/npm/@scalar/api-reference/dist/browser/standalone.js",
                  'Scalar.createApiReference("#mount",{url:{{ url | tojson }}})')
    swagger = page("https://cdn.jsdelivr.net/npm/swagger-ui-dist/swagger-ui-bundle.js",
                   'SwaggerUIBundle({dom_id:"#mount",url:{{ url | tojson }}})')
    return {
        1: ("Scalar HTML, escaped title and spec URL", "Jinja2 Scalar template", "A & B", scalar),
        2: ("Swagger HTML, escaped title and spec URL", "Jinja2 Swagger template", "A & B", swagger),
        3: ("Decode JSON and count tree nodes", "Python json + recursive walk", obj, lambda s: str(visit(json.loads(s)))),
        4: ("Resolve escaped pointer against a one-key object", "jsonpointer", "/a~1b/0",
            lambda s: compact(jsonpointer.resolve_pointer({"a/b": ["hit"]}, s))),
        5: ("Select first element by path", "JMESPath search (warm cache)", "body[0]",
            lambda s: compact(jmespath.search(s, {"body": ["hit"]}))),
        6: ("JSON decode and compact encode", "Python json", obj, lambda s: compact(json.loads(s))),
        7: ("Check valid JSON", "Python json.loads", obj, validate_json),
        8: ("JSON with block comment and trailing comma to JSON", "json5 + json", '{"id":7,/* ok */}',
            lambda s: compact(json5.loads(s))),
        9: ("TOML to JSON", "tomllib + json", 'id = 7\nname = "hello"\n', lambda s: compact(tomllib.loads(s))),
        10: ("XML round trip", "ElementTree", xml, lambda s: ElementTree.tostring(ElementTree.fromstring(s), encoding="unicode")),
        11: ("YAML to JSON", "ruamel.yaml safe + json", "id: 7\nname: hello\n", lambda s: compact(yaml.load(s))),
        12: ("Build string example from explicit schema example", "Python json + example selection",
             '{"type":"string","example":"hello"}', lambda s: compact(json.loads(s)["example"])),
        13: ("Decode and print one-leaf JSON tree", "Python json + tree formatting", '{"id":7}', tree),
        14: ("JSON array to NDJSON", "Python json", '[{"id":7},{"id":9}]',
             lambda s: "".join(compact(v) + "\n" for v in json.loads(s))),
        15: ("One-property JSON to gron", "Python json + assignment formatting", '{"id":7}', gron),
        16: ("Tokenise JSON and reconstruct source", "Pygments JsonLexer", obj,
             lambda s: "".join(v for _, v in lexer.get_tokens(s))),
        17: ("Tokenise XML and reconstruct source", "Pygments XmlLexer", xml,
             lambda s: "".join(v for _, v in xml_lexer.get_tokens(s))),
        18: ("Colour policy for a TTY, NO_COLOR unset", "Python TERM policy", "xterm-256color",
             lambda s: str(int(s not in ("", "dumb")))),
        19: ("Base64 encode 3072 ASCII bytes", "Python base64", "abc" * 1024, lambda s: b64(s.encode())),
        26: ("Decode two arrow keys", "prompt_toolkit VT100", "\033[A\033[B", keys),
        27: ("Insert text and filter ASCII controls", "Python re.sub", "word\nwith\tbreaks",
             lambda s: re.sub(r"[\x00-\x1f\x7f-\x9f]", "", s)),
        28: ("Clip two printable rows to four cells", "Python str slices", "abcdef",
             lambda s: "\n".join(row[:4] for row in [s, s])),
        29: ("Render red ANSI span, 12 columns", "Python ANSI formatting", "red",
             lambda s: "\033[0;31;49m" + s[:12] + "\033[0m"),
        30: ("Decode SGR mouse coordinates", "Python re + bounds", "0;12;23M", mouse),
        31: ("Parse FTP multiline reply code", "ftplib.FTP.getresp", "220-hello\r\n220 ready\r\n", ftp_reply),
        32: ("Decode PASV host and port", "ftplib.parse227", "227 Entering Passive Mode (10,0,0,1,156,64)",
             lambda s: "%s:%d" % ftplib.parse227(s)),
        33: ("Encode two form fields", "urllib.parse.urlencode", "a b&c",
             lambda s: urllib.parse.urlencode([("name", s), ("n", "42")])),
        34: ("Extract two Link targets", "requests.parse_header_links", '<https://a.test>; rel="next", <https://b.test>; rel="last"',
             lambda s: ",".join(v["url"] for v in requests.utils.parse_header_links(s))),
        35: ("Parse and cap Retry-After in milliseconds", "urllib3 Retry", "13",
             lambda s: str(min(60000, retry.get_retry_after(HeaderResponse(s)) * 1000))),
        36: ("Repeated tag cookie encoding", "urllib.parse.urlencode doseq", "one two",
             lambda s: urllib.parse.urlencode({"tag": [s, "two"]}, doseq=True)),
        37: ("Parse and format IRC PRIVMSG", "irctokens", line, lambda s: irctokens.tokenise(s).format()),
        38: ("Parse and re-emit alternating status modes", "Python mode iterator", "+o-v", parse_modes),
        39: ("Parse PRIVMSG and select latest 5 of 32", "irctokens + list", line,
             lambda s: str(len(([irctokens.tokenise(s)] * 32)[-5:]))),
        40: ("Encode SASL PLAIN payload", "Python base64", "test-token", lambda s: b64(b"\0guest\0" + s.encode())),
        41: ("Decode CTCP ACTION arguments", "Python re", "\x01ACTION waves\x01",
             lambda s: re.fullmatch("\x01ACTION (.*)\x01", s).group(1)),
        42: ("Format XDCC pack request", "Python int + format", "42", lambda s: f"XDCC SEND #{int(s)}"),
        43: ("Build NICK and USER lines", "irctokens", "guest", register),
        44: ("Parse USER and capture username", "irctokens", "USER user 0 * :Real Name",
             lambda s: irctokens.tokenise(s).params[0]),
        45: ("Attach first account and resolve nick", "Python re + session dictionaries", "guest", attach),
        46: ("Initialise proxy state and build upstream registration lines", "irctokens + deque", "guest", start_proxy),
        47: ("Decode one-message session snapshot", "Python splitlines + irctokens",
             "roc-irc-v1\naccount\n6667\nguest\n0\n1\n:bob!u@host PRIVMSG guest :hey there\n", load_snapshot),
        49: ("Parse multiline SMTP reply code", "smtplib.SMTP.getreply", "250-hi\r\n250 ready\r\n", smtp_reply),
        50: ("Parse positive POP3 status text", "poplib.POP3", "+OK ready\r\n", pop_reply),
        51: ("Parse mail and count headers", "email.parser.BytesParser", "From: a@b.test\r\nSubject: hi\r\n\r\nhello\r\n",
             lambda s: str(len(email.parser.BytesParser().parsebytes(s.encode())))),
        52: ("Frame SFTP payload then Base64", "Python struct + base64", "payload",
             lambda s: b64(struct.pack(">IB", len(s)+1, 103) + s.encode())),
        53: ("Encode SFTP file size then Base64", "Paramiko SFTPAttributes", "1234", attributes),
        54: ("Encode STAT request payload then Base64", "Paramiko Message", "/tmp/file",
             lambda s: b64(paramiko.Message().add_int(7).add_string(s).asbytes())),
        55: ("Encode DATA reply payload then Base64", "Paramiko Message", "hello",
             lambda s: b64(paramiko.Message().add_int(7).add_string(s).asbytes())),
        56: ("Bencode round trip", "libtorrent", "d4:infod6:lengthi3e4:name1:aee",
             lambda s: lt.bencode(lt.bdecode(s.encode())).decode()),
        57: ("Parse torrent and return v1 info hash", "libtorrent torrent_info", torrent,
             lambda s: str(lt.torrent_info(s.encode()).info_hash())),
        58: ("Count piece availability bits in 256 bytes", "Python int.bit_count", "ab" * 128,
             lambda s: str(int.from_bytes(s.encode()).bit_count())),
        59: ("Base64 peer handshake", "Python struct + base64", "12345678901234567890",
             lambda s: b64(struct.pack(">B19s8x20s20s", 19, b"BitTorrent protocol", s.encode(), s.encode()))),
        60: ("Decode tracker interval from empty peer list", "libtorrent bdecode", "d8:intervali60e5:peers0:e",
             lambda s: str(lt.bdecode(s.encode())[b"interval"])),
        61: ("Verify one three-byte piece", "hashlib SHA-1", "abc", piece),
    }


class HeaderResponse:
    def __init__(self, value):
        self.headers = {"Retry-After": value}
