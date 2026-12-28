"""Loopback-only benchmarks. Listener setup and key generation are untimed."""
import contextlib
import ftplib
import logging
import os
from pathlib import Path
import runpy
import selectors
import socket
import socketserver
import ssl
import subprocess
import sys
import tempfile
import threading

from paired import compare


@contextlib.contextmanager
def alternative_ftp(root, cert, key):
    from pyftpdlib.authorizers import DummyAuthorizer
    from pyftpdlib.handlers import TLS_FTPHandler
    from pyftpdlib.servers import FTPServer

    class Service(TLS_FTPHandler):
        authorizer = DummyAuthorizer()
        certfile = str(cert)
        keyfile = str(key)

    Service.authorizer.add_user("alice", "local-test-secret", str(root / "one"))
    listener = FTPServer(("127.0.0.1", 0), Service)
    stop = threading.Event()

    def loop():
        while not stop.is_set():
            listener.serve_forever(timeout=0.1, blocking=False, handle_exit=False)

    thread = threading.Thread(target=loop, daemon=True)
    thread.start()
    try:
        yield listener.socket.getsockname()[1]
    finally:
        stop.set()
        thread.join(timeout=3)
        listener.close_all()


def ftp(binary, base):
    helpers = runpy.run_path(str(Path(__file__).resolve().parents[1] / "blood/protocols/ftp/e2e.py"))
    root = base / "root"
    (root / "one").mkdir(parents=True)
    (root / "two").mkdir()
    cert, key, ca = helpers["identity_fixture"](base)
    context = ssl.create_default_context(cadata=ca)
    context.minimum_version = ssl.TLSVersion.TLSv1_3
    config = base / "server.toml"

    def session(port):
        with ftplib.FTP_TLS(context=context, timeout=5) as client:
            client.connect("127.0.0.1", port)
            client.host = "example.test"
            status = client.login("alice", "local-test-secret")
            return client.sock.version(), status[:3]

    def plain(port):
        with ftplib.FTP(timeout=5) as client:
            client.connect("127.0.0.1", port)
            return client.login("alice", "local-test-secret")[:3], client.voidcmd("NOOP")[:3]

    logging.disable(logging.INFO)
    with alternative_ftp(root, cert, key) as other:
        helpers["configure"](config, cert, key)
        with helpers["daemon"](binary, config, root) as (_, port):
            compare(46, "Loopback verified FTP AUTH TLS and login", "pyftpdlib + OpenSSL",
                    lambda: session(port), lambda: session(other), ("TLSv1.3", "230"))
        helpers["configure"](config)
        with helpers["daemon"](binary, config, root) as (_, port):
            compare(47, "Loopback FTP login and NOOP", "pyftpdlib",
                    lambda: plain(port), lambda: plain(other), ("230", "200"))


def tls(binary, base):
    cert, key = base / "cert.pem", base / "key.pem"
    subprocess.run(["openssl", "req", "-x509", "-nodes", "-newkey", "rsa:2048",
                    "-subj", "/CN=localhost", "-addext", "subjectAltName=DNS:localhost",
                    "-addext", "basicConstraints=critical,CA:FALSE", "-days", "1",
                    "-keyout", key, "-out", cert], capture_output=True, check=True, timeout=30)
    context = ssl.create_default_context(cafile=str(cert))
    context.minimum_version = ssl.TLSVersion.TLSv1_3
    server = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    server.load_cert_chain(cert, key)

    class Handler(socketserver.BaseRequestHandler):
        def handle(self):
            self.request.settimeout(5)
            with server.wrap_socket(self.request, server_side=True) as conn:
                if conn.version() != "TLSv1.3":
                    raise RuntimeError(conn.version())

    def handshake(port):
        with socket.create_connection(("127.0.0.1", port), timeout=5) as raw:
            with context.wrap_socket(raw, server_hostname="localhost") as conn:
                return conn.version(), conn.session_reused

    env = {k: v for k, v in os.environ.items() if not k.startswith("IRC_")}
    env.update(IRC_TLS_CERT=str(cert), IRC_TLS_KEY=str(key), IRC_PASSWORD="benchmark-credential")
    with socketserver.TCPServer(("127.0.0.1", 0), Handler) as other, subprocess.Popen(
            [binary, "0"], env=env, stdout=subprocess.PIPE, text=True) as proc:
        worker = threading.Thread(target=other.serve_forever, daemon=True)
        worker.start()
        try:
            with selectors.DefaultSelector() as selector:
                selector.register(proc.stdout, selectors.EVENT_READ)
                if not selector.select(timeout=20):
                    raise TimeoutError("IRC server did not start")
            ready = proc.stdout.readline().split()
            if len(ready) != 2 or ready[0] != "LISTEN":
                raise RuntimeError(ready)
            port = int(ready[1])
            compare(48, "Verified fresh TCP and TLS 1.3 handshake, loopback", "Python ssl + OpenSSL",
                    lambda: handshake(port), lambda: handshake(other.server_address[1]), ("TLSv1.3", False))
        finally:
            proc.terminate()
            other.shutdown()
            worker.join(timeout=5)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder:
        {"blood": ftp, "roc": tls}[sys.argv[1]](Path(sys.argv[2]).resolve(strict=True), Path(folder))
