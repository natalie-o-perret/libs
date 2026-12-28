"""Verify TLS on all three programmes and restart with real SQLite state."""
import ctypes
import os
import signal
import socket
import sqlite3
import ssl
import subprocess
import tempfile
from pathlib import Path

from cli_loopback import run, send, until


def certificate(directory):
    def openssl(*args):
        subprocess.run(["openssl", *args], cwd=directory, check=True,
                       stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, timeout=15)

    common = ["-newkey", "rsa:2048", "-nodes", "-sha256"]
    openssl("req", "-x509", *common, "-days", "1", "-subj", "/CN=Test CA",
            "-keyout", "ca.key", "-out", "ca.pem")
    openssl("req", "-x509", *common, "-days", "1", "-subj", "/CN=Wrong CA",
            "-keyout", "other.key", "-out", "other.pem")
    openssl("req", "-new", *common, "-subj", "/CN=test.invalid",
            "-keyout", "leaf.key", "-out", "leaf.csr")
    (directory / "ext").write_text(
        "subjectAltName=IP:127.0.0.1\nextendedKeyUsage=serverAuth\n")
    openssl("x509", "-req", "-days", "1", "-in", "leaf.csr", "-CA", "ca.pem",
            "-CAkey", "ca.key", "-CAcreateserial", "-extfile", "ext", "-out", "leaf.pem")


def denied(module, **settings):
    with run(module, **settings) as process:
        assert process.wait(timeout=35) != 0, "unsafe configuration accepted"


def port(process, role):
    return until(process, f"IRC TLS {role} started on ").strip().rsplit(":", 1)[1]


def terminal(port, ca, nick, password):
    return dict(IRC_HOST="127.0.0.1", IRC_PORT=port, IRC_NICK=nick,
                IRC_CA_FILE=ca, IRC_PASSWORD=password)


def exercise(directory):
    certificate(directory)
    ca = str(directory / "ca.pem")
    tls = dict(IRC_TLS_CERT=str(directory / "leaf.pem"), IRC_TLS_KEY=str(directory / "leaf.key"))
    config = directory / "irc.toml"
    config.write_text("name = 'test'\nport = 0\npassword_env = 'IRC_SECRET'\n"
                      "[operators]\nadmin = 'IRC_SECRET'\n")
    daemon = dict(IRC_CONFIG=str(config), IRC_SECRET="server-secret")
    denied("ircd", **daemon, IRC_LISTEN_HOST="0.0.0.0")
    denied("ircd", **daemon, IRC_TLS_CERT=tls["IRC_TLS_CERT"])
    with run("ircd", **daemon, **tls) as server:
        upstream = port(server, "listener")
        # A non-TLS client cannot authenticate or interrupt subsequent accepts.
        with socket.create_connection(("127.0.0.1", int(upstream)), timeout=5) as raw:
            raw.sendall(b"PASS server-secret\r\nNICK incomplete\r\n")
        settings = terminal(upstream, ca, "observer", "server-secret")
        denied("ircx", **dict(settings, IRC_HOST="localhost"))
        denied("ircx", **dict(settings, IRC_CA_FILE=str(directory / "other.pem")))
        with run("ircx", **settings) as observer:
            until(observer, "001 observer")
            send(observer, "OPER admin server-secret", "JOIN #room")
            until(observer, "JOIN #room")
            check_restart(directory, observer, upstream, ca, tls)
            send(observer, "QUIT")
            assert observer.wait(timeout=8) == 0


def check_restart(directory, observer, upstream, ca, tls):
    state = directory / "session.db"
    bouncer = dict(IRC_LISTEN_PORT="0", IRC_PASSWORD="terminal-secret",
                   IRC_STATE_FILE=str(state), IRC_HISTORY_LIMIT="3",
                   IRC_UPSTREAM_HOST="127.0.0.1", IRC_UPSTREAM_PORT=upstream,
                   IRC_UPSTREAM_NICK="first", IRC_UPSTREAM_PASSWORD="server-secret",
                   IRC_UPSTREAM_CA_FILE=ca)
    denied("ircb", **bouncer, IRC_LISTEN_HOST="0.0.0.0")
    with run("ircb", **bouncer, **tls) as proxy:
        local = port(proxy, "bouncer")
        until(proxy, "IRC upstream registered")
        assert state.stat().st_mode & 0o777 == 0o600
        denied("ircb", **bouncer, **tls)  # A second writer must fail.
        with run("ircx", **terminal(local, ca, "a", "terminal-secret")) as first:
            until(first, "001 first")
            send(first, "NICK retained", "JOIN #room", "JOIN #left", "PART #left")
            until(first, "PART #left")
            until(observer, "retained!ircb@localhost JOIN #room")
            send(first, "DETACH")
            assert first.wait(timeout=8) == 0
        # The KILL is an ordered barrier, so both messages have committed.
        send(observer, "PRIVMSG retained :no longer wanted",
             "PRIVMSG #room :stored channel text", "NOTICE retained :stored private text",
             "KILL retained :restart")
        until(proxy, "IRC upstream unavailable")
        os.killpg(proxy.pid, signal.SIGKILL)

    raw = state.read_bytes()
    for secret in (b"terminal-secret", b"server-secret", b"stored channel text", b"stored private text"):
        assert secret not in raw
    for change in (dict(IRC_UPSTREAM_NICK="other"), dict(IRC_PASSWORD="wrong")):
        denied("ircb", **dict(bouncer, **change), **tls)
        assert state.read_bytes() == raw

    bouncer["IRC_HISTORY_LIMIT"] = "2"
    with run("ircb", **bouncer, **tls) as proxy:
        local = port(proxy, "bouncer")
        until(observer, "retained!ircb@localhost JOIN #room")
        context = ssl.create_default_context(cafile=ca)
        with socket.create_connection(("127.0.0.1", int(local)), timeout=5) as raw_socket:
            with context.wrap_socket(raw_socket, server_hostname="127.0.0.1") as peer:
                peer.sendall(b"PASS invalid\r\n")
                assert peer.recv(512) == b"ERROR :Registration failed\r\n"
        with run("ircx", **terminal(local, ca, "b", "terminal-secret")) as second:
            output = until(second, "Replay complete")
            assert "001 retained" in output and "JOIN #room" in output, output
            assert "#left" not in output and "no longer wanted" not in output, output
            assert output.index("stored channel text") < output.index("stored private text")
            send(second, "PRIVMSG #room :chat resumed", "DETACH")
            until(observer, "chat resumed")
            assert second.wait(timeout=8) == 0
    until(observer, "QUIT")
    with run("ircb", **bouncer, **tls) as proxy:
        local = port(proxy, "bouncer")
        until(observer, "retained!ircb@localhost JOIN #room")
        with run("ircx", **terminal(local, ca, "c", "terminal-secret")) as third:
            assert "stored " not in until(third, "Replay complete")
            send(third, "QUIT")
            assert third.wait(timeout=8) == 0

    with sqlite3.connect(state) as db:
        data, = db.execute("SELECT payload FROM ircb").fetchone()
        db.execute("UPDATE ircb SET payload = ?", (data[:-1] + bytes([data[-1] ^ 1]),))
    raw = state.read_bytes()
    denied("ircb", **bouncer, **tls)
    assert state.read_bytes() == raw
    link = directory / "link"
    link.symlink_to(state)
    denied("ircb", **dict(bouncer, IRC_STATE_FILE=str(link)), **tls)
    print("Verified TLS, exclusive encrypted state, restart, rejoin, replay and corruption rejection")


if __name__ == "__main__":
    assert ctypes.CDLL(None).prctl(36, 1, 0, 0, 0) == 0
    with tempfile.TemporaryDirectory(prefix="irc-tls-") as tmp:
        exercise(Path(tmp).resolve())
