"""Portable TLS exercise for the native server, client and bouncer binaries."""
import os
import queue
import socket
import ssl
import subprocess
import sys
import tempfile
import threading
from contextlib import contextmanager
from pathlib import Path

SERVER, CLIENT, BOUNCER = [Path(name).resolve(strict=True) for name in sys.argv[1:]]
UP, DOWN = "server-test-credential", "device-test-credential"
BASE = {k: v for k, v in os.environ.items() if not k.startswith("IRC_")}
LISTEN = dict(IRC_TLS_CERT="leaf.pem", IRC_TLS_KEY="leaf.key", IRC_CLIENT_CA="ca.pem")
DIAL = dict(IRC_UPSTREAM_TLS="true", IRC_UPSTREAM_HOST="localhost",
            IRC_UPSTREAM_CA_FILE="ca.pem", IRC_UPSTREAM_CERT="leaf.pem", IRC_UPSTREAM_KEY="leaf.key")


def certificates():
    def openssl(*args):
        subprocess.run(["openssl", *args], check=True, timeout=30, stdout=subprocess.DEVNULL)

    Path("test.cnf").write_text("""[req]
distinguished_name=dn
prompt=no
[dn]
CN=localhost
[ca]
basicConstraints=critical,CA:TRUE
keyUsage=critical,keyCertSign,cRLSign
subjectKeyIdentifier=hash
[leaf]
basicConstraints=critical,CA:FALSE
subjectKeyIdentifier=hash
authorityKeyIdentifier=keyid:always
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth,clientAuth
subjectAltName=DNS:localhost
""")
    req = ("req", "-config", "test.cnf", "-nodes", "-newkey", "rsa:2048")
    openssl(*req, "-x509", "-days", "1", "-subj", "/CN=Test CA",
            "-extensions", "ca", "-keyout", "ca.key", "-out", "ca.pem")
    openssl(*req, "-new", "-keyout", "leaf.key", "-out", "leaf.csr")
    openssl("x509", "-req", "-in", "leaf.csr", "-CA", "ca.pem", "-CAkey", "ca.key",
            "-CAcreateserial", "-out", "leaf.pem", "-days", "1",
            "-extfile", "test.cnf", "-extensions", "leaf")


@contextmanager
def service(binary, *args, **env):
    with subprocess.Popen([binary, "0", *args], env={**BASE, **LISTEN, **env},
                          stdout=subprocess.PIPE, text=True) as proc:
        try:
            # Windows select() cannot monitor a subprocess pipe.
            lines = queue.Queue()
            threading.Thread(target=lambda: lines.put(proc.stdout.readline()), daemon=True).start()
            line = lines.get(timeout=20)
            assert line.startswith("LISTEN "), (binary, line)
            yield line.split()[1]
        finally:
            proc.kill()
            proc.wait(timeout=10)


@contextmanager
def terminal(port, name):
    ctx = ssl.create_default_context(cafile="ca.pem")
    ctx.verify_flags |= ssl.VERIFY_X509_STRICT
    ctx.load_cert_chain("leaf.pem", "leaf.key")
    with socket.create_connection(("127.0.0.1", int(port)), timeout=10) as raw:
        with ctx.wrap_socket(raw, server_hostname="localhost") as conn:
            conn.sendall(f"PASS {DOWN}\r\nNICK {name}\r\nUSER {name} 0 * Test\r\n".encode())
            with conn.makefile("rb") as stream:
                expect(stream, b" 001 alice ")
                yield stream


def expect(stream, token):
    for _ in range(50):
        line = stream.readline(4609)
        if not line:
            break
        if token in line:
            return
    raise AssertionError(f"Missing {token!r}")


def client(port, settings, *commands):
    return subprocess.run([CLIENT, port, "bob", *commands, "QUIT"], timeout=15,
                          env={**BASE, **settings, "IRC_PASSWORD": UP},
                          text=True, capture_output=True)


with tempfile.TemporaryDirectory() as directory:
    original = os.getcwd()
    try:
        os.chdir(directory)
        certificates()
        with service(SERVER, IRC_PASSWORD=UP) as server:
            for omit in [("IRC_UPSTREAM_CA_FILE",), ("IRC_UPSTREAM_CERT", "IRC_UPSTREAM_KEY")]:
                refused = client(server, {k: v for k, v in DIAL.items() if k not in omit})
                assert refused.returncode and " 001 " not in refused.stdout, refused
            wrong_name = client(server, {**DIAL, "IRC_UPSTREAM_HOST": "127.0.0.1"})
            assert wrong_name.returncode and " 001 " not in wrong_name.stdout, wrong_name
            with service(BOUNCER, server, "alice", IRC_PASSWORD=DOWN,
                         IRC_UPSTREAM_PASSWORD=UP, **DIAL) as proxy:
                with terminal(proxy, "one") as first, terminal(proxy, "two") as second:
                    result = client(server, DIAL, "PRIVMSG alice :over native TLS")
                    assert not result.returncode and " 001 bob " in result.stdout, result
                    for device in [first, second]:
                        expect(device, b"PRIVMSG alice :over native TLS")
    finally:
        os.chdir(original)
print("Native mutual TLS, trust, name verification and two connected terminals passed.")
