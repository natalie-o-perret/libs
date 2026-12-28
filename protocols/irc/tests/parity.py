"""Loopback integration tests for the three Roc binaries and their TLS bridge."""

import os
import select
import socket
import stat
import subprocess
import sys
import tempfile
import time
from contextlib import ExitStack, contextmanager
from pathlib import Path

SERVER, CLIENT, BOUNCER = [Path(name).resolve() for name in sys.argv[1:]]
TLS = Path(__file__).resolve().parents[1] / "apps" / "tls.py"
UP = "local-test-token"
DOWN = "private-chat-token"
CHAT = {"IRC_PASSWORD": DOWN, "IRC_UPSTREAM_PASSWORD": UP, "IRC_HISTORY_FILE": "state"}
KEY = ["--cert", "peer.pem", "--key", "peer.key"]


def certificates():
    def openssl(*args):
        subprocess.run(["openssl", *args], check=True, stderr=subprocess.PIPE)

    openssl("req", "-x509", "-nodes", "-newkey", "rsa:2048", "-days", "1",
            "-subj", "/CN=IRC tests", "-keyout", "ca.key", "-out", "ca.pem",
            "-addext", "basicConstraints=critical,CA:TRUE",
            "-addext", "keyUsage=critical,keyCertSign,cRLSign")
    openssl("req", "-new", "-nodes", "-newkey", "rsa:2048", "-subj", "/CN=localhost",
            "-keyout", "peer.key", "-out", "peer.csr")
    Path("ext").write_text("subjectAltName=DNS:localhost\nextendedKeyUsage=serverAuth,clientAuth\n")
    openssl("x509", "-req", "-in", "peer.csr", "-CA", "ca.pem", "-CAkey", "ca.key",
            "-CAcreateserial", "-out", "peer.pem", "-days", "1", "-extfile", "ext")


@contextmanager
def service(*args, env=None):
    process = subprocess.Popen(args, env=env, stdout=subprocess.PIPE, text=True)
    try:
        assert select.select([process.stdout], [], [], 10)[0], args
        line = process.stdout.readline()
        assert line.startswith("LISTEN "), (args, line)
        yield line.split()[1]
    finally:
        process.terminate()
        process.wait(timeout=5)
        process.stdout.close()


def listen(local, port="0"):
    return service(sys.executable, TLS, "listen", port, local, *KEY, "--client-ca", "ca.pem")


def connect(port, host="localhost", identity=KEY, trust=("--ca", "ca.pem")):
    return service(sys.executable, TLS, "connect", "0", host, port, *identity, *trust)


def client(port, password, *args, text=None):
    return subprocess.run([CLIENT, port, "frontend", *args], env={"IRC_PASSWORD": password},
                          input=text, capture_output=True, timeout=7, text=True)


def rejected(port):
    result = client(port, UP, "QUIT")
    assert result.returncode and " 001 " not in result.stdout, result


def until(stream, wanted):
    for _ in range(150):
        line = stream.readline()
        assert line, f"server disconnected before {wanted!r}"
        if wanted in line:
            return
    raise AssertionError(wanted)


def rejoined(peer):
    missing = {"#red", "#blue"}
    while missing:
        line = peer.readline()
        assert line, f"server disconnected before rejoining {missing}"
        if " JOIN " in line:
            missing.discard(line.split()[-1])


def wait_history():
    deadline = time.monotonic() + 5
    while time.monotonic() < deadline:
        saved = Path("state").read_bytes()
        if b"offline message" in saved:
            assert UP.encode() not in saved and DOWN.encode() not in saved
            assert stat.S_IMODE(Path("state").stat().st_mode) == 0o600
            return saved
        time.sleep(0.02)
    raise AssertionError("offline message never persisted")


def corrupt(upstream, saved):
    path = Path("state")
    for data in [saved[:-1], b"x" * 65537, b"\xff", saved.replace(b"PRIVMSG", b"OPER")]:
        path.write_bytes(data)
        result = subprocess.run([BOUNCER, "0", upstream, "alice"], env=CHAT,
                                timeout=3, capture_output=True)
        assert result.returncode and b"InvalidSnapshot" in result.stderr, result
        assert path.read_bytes() == data
    path.write_bytes(saved)
    linked = Path("linked")
    linked.symlink_to(path)
    result = subprocess.run([BOUNCER, "0", upstream, "alice"], timeout=3,
                            env={**CHAT, "IRC_HISTORY_FILE": str(linked)}, capture_output=True)
    assert result.returncode and b"InvalidHistoryPath" in result.stderr, result
    assert path.read_bytes() == saved and linked.is_symlink()


def exercise(server, plain, tls_port, upstream, peer):
    with service(BOUNCER, "0", upstream, "alice", env=CHAT) as local:
        with listen(local) as secure, connect(secure) as port:
            result = client(port, DOWN, "--interactive", "#Red",
                            text="hello red\n/join #blue\nhello blue\n/nick retained\n/quit\n")
            assert result.returncode == 0, result
            until(peer, "PRIVMSG #red :hello red")
            until(peer, "PRIVMSG #blue :hello blue")
            until(peer, "NICK retained")
            peer.write("PRIVMSG retained :offline message\r\n")
            peer.flush()
            saved = wait_history()
    until(peer, "QUIT Disconnected")
    corrupt(upstream, saved)
    with service(BOUNCER, "0", upstream, "alice", env=CHAT) as local:
        rejoined(peer)
        with listen(local) as secure, connect(secure) as port:
            denied = client(port, UP, "QUIT")
            assert denied.returncode and "offline message" not in denied.stdout, denied
            result = client(port, DOWN, "QUIT")
            assert result.returncode == 0, result
            for expected in [" 001 retained ", "JOIN #red", "JOIN #blue", "offline message"]:
                assert expected in result.stdout, result
            assert result.stdout.count("offline message") == 1
        # Drop the verified upstream, then rebind its TLS listener on the same port.
        server.close()
        until(peer, "QUIT Disconnected")
        with listen(plain, tls_port):
            rejoined(peer)
            result = client(local, DOWN, "PRIVMSG #red :after reconnect", "QUIT")
            assert result.returncode == 0, result
            until(peer, "PRIVMSG #red :after reconnect")


with tempfile.TemporaryDirectory() as work, ExitStack() as stack:
    os.chdir(work)
    certificates()
    plain = stack.enter_context(service(SERVER, "0", env={"IRC_PASSWORD": UP}))
    server = stack.enter_context(ExitStack())
    tls_port = server.enter_context(listen(plain))
    for options in [dict(host="127.0.0.1"), dict(identity=[]), dict(trust=[])]:
        with connect(tls_port, **options) as refused:
            rejected(refused)
    with service(sys.executable, TLS, "listen", "0", plain, *KEY) as endpoint:
        with connect(endpoint, identity=[]) as verified:
            result = client(verified, UP, "QUIT")
            assert result.returncode == 0 and " 001 frontend " in result.stdout, result
    with connect(tls_port) as upstream, socket.create_connection(("127.0.0.1", int(plain)), 7) as bob:
        with bob.makefile("rw", encoding="utf-8", newline="") as peer:
            peer.write(f"PASS {UP}\r\nNICK bob\r\nUSER bob 0 * Bob\r\nJOIN #red\r\nJOIN #blue\r\n")
            peer.flush()
            until(peer, "366 bob #blue")
            exercise(server, plain, tls_port, upstream, peer)
    print("Mutual TLS, certificate refusals, multiple channels, snapshot recovery and TLS reconnect passed.")
