"""Loopback integration tests for native TLS in the three Roc binaries."""

import os
import select
import socket
import ssl
import stat
import subprocess
import sys
import tempfile
import time
from contextlib import ExitStack, contextmanager
from pathlib import Path

SERVER, CLIENT, BOUNCER = [Path(name).resolve() for name in sys.argv[1:]]
UP = "local-test-token"
DOWN = "private-chat-token"
IDENTITY = {"IRC_TLS_CERT": "server.pem", "IRC_TLS_KEY": "server.key"}
LISTEN = {**IDENTITY, "IRC_CLIENT_CA": "ca.pem"}
TRUST = {"IRC_UPSTREAM_HOST": "localhost", "IRC_UPSTREAM_TLS": "true", "IRC_UPSTREAM_CA_FILE": "ca.pem"}
DIAL = {**TRUST, "IRC_UPSTREAM_CERT": "client.pem", "IRC_UPSTREAM_KEY": "client.key"}
SERVE = {**LISTEN, "IRC_PASSWORD": UP}
CHAT = {**LISTEN, **DIAL, "IRC_PASSWORD": DOWN, "IRC_UPSTREAM_PASSWORD": UP, "IRC_HISTORY_FILE": "state"}


def certificates():
    def openssl(*args):
        subprocess.run(["openssl", *args], check=True, stderr=subprocess.PIPE)

    openssl("req", "-x509", "-nodes", "-newkey", "rsa:2048", "-days", "1",
            "-subj", "/CN=IRC tests", "-keyout", "ca.key", "-out", "ca.pem",
            "-addext", "basicConstraints=critical,CA:TRUE",
            "-addext", "keyUsage=critical,keyCertSign,cRLSign")
    for name, usage in [("server", "serverAuth"), ("client", "clientAuth")]:
        openssl("req", "-new", "-nodes", "-newkey", "rsa:2048", "-subj", f"/CN={name}",
                "-keyout", f"{name}.key", "-out", f"{name}.csr")
        # No IP SAN. Connecting by address must fail hostname verification.
        ext = f"basicConstraints=critical,CA:FALSE\nextendedKeyUsage={usage}\n"
        if name == "server":
            ext += "subjectAltName=DNS:localhost\n"
        Path("ext").write_text(ext)
        openssl("x509", "-req", "-in", f"{name}.csr", "-CA", "ca.pem", "-CAkey", "ca.key",
                "-CAcreateserial", "-out", f"{name}.pem", "-days", "1", "-extfile", "ext")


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


def client(port, password, *args, text=None, tls=DIAL, timeout=7):
    return subprocess.run([CLIENT, port, "frontend", *args], env={**tls, "IRC_PASSWORD": password},
                          input=text, capture_output=True, timeout=timeout, text=True)


def check_configuration():
    for settings, reason in [
        ({"IRC_LISTEN_HOST": "0.0.0.0"}, "TlsRequired"),
        ({"IRC_TLS_CERT": "server.pem"}, "InvalidTlsIdentity"),
        ({"IRC_CLIENT_CA": "ca.pem"}, "InvalidTlsIdentity"),
    ]:
        result = subprocess.run([SERVER, "0"], env={**settings, "IRC_PASSWORD": UP},
                                timeout=3, capture_output=True, text=True)
        assert result.returncode and reason in result.stderr and "LISTEN " not in result.stdout, result
    for settings, reason in [
        ({"IRC_UPSTREAM_HOST": "localhost"}, "TlsRequired"),
        ({"IRC_UPSTREAM_CA_FILE": "ca.pem"}, "InvalidTlsIdentity"),
        ({**TRUST, "IRC_UPSTREAM_CERT": "client.pem"}, "InvalidTlsIdentity"),
    ]:
        result = client("1", UP, "QUIT", tls=settings)
        assert result.returncode and reason in result.stderr, result


def check_no_credential_forwarding():
    # An external network without a configured password gets NICK and USER only.
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain("server.pem", "server.key")
    with socket.create_server(("127.0.0.1", 0)) as listener:
        listener.settimeout(5)
        port = str(listener.getsockname()[1])
        process = subprocess.Popen([BOUNCER, "0", port, "alice"], stdout=subprocess.PIPE,
                                   env={**TRUST, "IRC_PASSWORD": DOWN}, text=True)
        try:
            raw, _ = listener.accept()
            raw.settimeout(5)
            with raw, context.wrap_socket(raw, server_side=True) as secure:
                with secure.makefile("rb") as stream:
                    assert stream.readline() == b"NICK alice\r\n"
                    assert stream.readline().startswith(b"USER roc ")
                    secure.sendall(b":local 001 alice :welcome\r\n")
                    assert select.select([process.stdout], [], [], 5)[0]
                    assert process.stdout.readline().startswith("LISTEN ")
        finally:
            process.terminate()
            process.wait(timeout=5)
            process.stdout.close()


def check_listener(port, password, nick):
    # A TLS-only listener must not answer a plaintext registration in IRC.
    with socket.create_connection(("127.0.0.1", int(port)), 3) as sock:
        sock.sendall(b"NICK plain\r\nUSER plain 0 * Plain\r\n")
        try:
            reply = sock.recv(4096)
            assert not reply or reply.startswith(b"\x15\x03"), reply
        except ConnectionResetError:
            pass

    # Wrong name, missing client certificate, public roots only and wrong EKU.
    for tls in [
        {**DIAL, "IRC_UPSTREAM_HOST": "127.0.0.1"},
        TRUST,
        {k: v for k, v in DIAL.items() if k != "IRC_UPSTREAM_CA_FILE"},
        {**TRUST, "IRC_UPSTREAM_CERT": "server.pem", "IRC_UPSTREAM_KEY": "server.key"},
    ]:
        result = client(port, password, "QUIT", tls=tls)
        assert result.returncode and " 001 " not in result.stdout, result

    # Three stalled handshakes would take 6s if accept did blocking TLS I/O.
    with ExitStack() as pending:
        for _ in range(3):
            pending.enter_context(socket.create_connection(("127.0.0.1", int(port)), 3))
        result = client(port, password, "QUIT", timeout=4)
        assert result.returncode == 0 and f" 001 {nick} " in result.stdout, result


@contextmanager
def terminal(port, password, name, accepted):
    context = ssl.create_default_context(cafile="ca.pem")
    context.load_cert_chain("client.pem", "client.key")
    with socket.create_connection(("127.0.0.1", int(port)), 10) as raw:
        with context.wrap_socket(raw, server_hostname="localhost") as sock:
            with sock.makefile("rw", encoding="utf-8", newline="") as stream:
                send(stream, f"PASS {password}", f"NICK {name}", f"USER {name} 0 * Test")
                until(stream, f" 001 {accepted} ")
                until(stream, f" 376 {accepted} ")
                yield stream


def send(stream, *lines):
    stream.write("".join(line + "\r\n" for line in lines))
    stream.flush()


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
        if "retained!roc@localhost JOIN " in line:
            missing.discard(line.split()[-1])


def wait_history(marker):
    deadline = time.monotonic() + 5
    while time.monotonic() < deadline:
        saved = Path("state").read_bytes()
        if marker in saved:
            assert UP.encode() not in saved and DOWN.encode() not in saved
            assert stat.S_IMODE(Path("state").stat().st_mode) == 0o600
            return saved
        time.sleep(0.02)
    raise AssertionError(f"History never recorded {marker!r}")


def corrupt(upstream, saved):
    path = Path("state")
    for data in [saved[:-1], b"x" * 65537, b"\xff", saved.replace(b"PRIVMSG", b"OPER")]:
        path.write_bytes(data)
        result = subprocess.run([BOUNCER, "0", upstream, "alice"], env=CHAT,
                                timeout=3, capture_output=True)
        assert result.returncode and b"InvalidSnapshot" in result.stderr, result
        assert path.read_bytes() == data
    path.write_bytes(saved)
    result = subprocess.run([BOUNCER, "0", upstream, "alice"], timeout=3,
                            env={**CHAT, "IRC_UPSTREAM_HOST": "127.0.0.1"}, capture_output=True)
    assert result.returncode and b"InvalidSnapshot" in result.stderr, result
    assert path.read_bytes() == saved
    linked = Path("linked")
    linked.symlink_to(path)
    result = subprocess.run([BOUNCER, "0", upstream, "alice"], timeout=3,
                            env={**CHAT, "IRC_HISTORY_FILE": str(linked)}, capture_output=True)
    assert result.returncode and b"InvalidHistoryPath" in result.stderr, result
    assert path.read_bytes() == saved and linked.is_symlink()


def exercise(server, upstream, peer):
    # The bouncer must authenticate its own upstream before accepting users.
    result = subprocess.run([BOUNCER, "0", upstream, "alice"], timeout=7, capture_output=True,
                            env={**CHAT, "IRC_UPSTREAM_HOST": "127.0.0.1"})
    assert result.returncode and b"LISTEN " not in result.stdout and not Path("state").exists(), result
    with service(BOUNCER, "0", upstream, "alice", env=CHAT) as local:
        check_listener(local, DOWN, "alice")
        result = client(local, DOWN, "--interactive", "#Red",
                        text="hello red\n/join #blue\nhello blue\n/nick retained\n/quit\n")
        assert result.returncode == 0, result
        until(peer, "PRIVMSG #red :hello red")
        until(peer, "PRIVMSG #blue :hello blue")
        until(peer, "NICK retained")
        send(peer, "PRIVMSG retained :offline message")
        saved = wait_history(b"offline message")
    until(peer, "QUIT Disconnected")
    corrupt(upstream, saved)
    with service(BOUNCER, "0", upstream, "alice", env=CHAT) as local:
        rejoined(peer)
        # The observer can see both JOINs before the bouncer reads its own.
        # A later message in history proves it processed both confirmations.
        send(peer, "PRIVMSG retained :joins confirmed")
        wait_history(b"joins confirmed")
        denied = client(local, UP, "QUIT")
        assert denied.returncode and "offline message" not in denied.stdout, denied
        result = client(local, DOWN, "QUIT")
        assert result.returncode == 0, result
        for expected in [" 001 retained ", "JOIN #red", "JOIN #blue", "offline message"]:
            assert expected in result.stdout, result
        assert result.stdout.count("offline message") == 1

        # Two mutually authenticated clients survive an actual server restart.
        with terminal(local, DOWN, "laptop", "retained") as active, \
                terminal(local, DOWN, "phone", "retained") as phone:
            for device in [active, phone]:
                until(device, "offline message")
            server.close()
            with service(SERVER, upstream, env=SERVE) as restarted:
                rejoined(active)
                rejoined(phone)
                with terminal(restarted, UP, "bob", "bob") as observer:
                    send(observer, "JOIN #red")
                    until(observer, " 366 bob #red")
                    send(active, "PRIVMSG #red :after reconnect")
                    until(observer, "retained!roc@localhost PRIVMSG #red :after reconnect")
                    until(phone, ":retained PRIVMSG #red :after reconnect")
                    send(observer, "PRIVMSG retained :still connected")
                    for device in [active, phone]:
                        until(device, "bob!roc@localhost PRIVMSG retained :still connected")


with tempfile.TemporaryDirectory() as work, ExitStack() as stack:
    os.chdir(work)
    certificates()
    check_configuration()
    check_no_credential_forwarding()
    with service(SERVER, "0", env={**IDENTITY, "IRC_PASSWORD": UP}) as port:
        result = client(port, UP, "QUIT", tls=TRUST)
        assert result.returncode == 0 and " 001 frontend " in result.stdout, result
    server = stack.enter_context(ExitStack())
    upstream = server.enter_context(service(SERVER, "0", env=SERVE))
    check_listener(upstream, UP, "frontend")
    with terminal(upstream, UP, "bob", "bob") as peer:
        send(peer, "JOIN #red", "JOIN #blue")
        until(peer, " 366 bob #blue")
        exercise(server, upstream, peer)
    print("Native TLS, mTLS, handshake isolation, certificate refusals, replay and TLS reconnect passed.")
