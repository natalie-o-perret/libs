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


def shared_devices(first, proxy, local, observer, ca):
    # Both interactive clients must see one confirmed upstream identity.
    with run("ircx", **terminal(local, ca, "laptop", "terminal-secret")) as other:
        greeting = until(other, "Replay complete")
        assert "001 first" in greeting and "JOIN #room" in greeting, greeting
        send(first, "CAP REQ :echo-message")
        until(first, "CAP first ACK echo-message")
        send(other, "CAP LIST", "PING laptop")
        listed = until(other, "PONG laptop")
        assert "CAP first LIST :" in listed and "echo-message" not in listed, listed

        context = ssl.create_default_context(cafile=ca)
        with socket.create_connection(("127.0.0.1", int(local)), timeout=5) as raw:
            with context.wrap_socket(raw, server_hostname="127.0.0.1") as peer:
                peer.sendall(b"CAP LS 302\r\nCAP REQ :echo-message\r\nPASS wrong\r\n")
                with peer.makefile("rb") as reader:
                    assert reader.readline() == b"CAP * LS echo-message\r\n"
                    assert reader.readline() == b"CAP * ACK echo-message\r\n"
                    assert reader.readline() == b"ERROR :Registration failed\r\n"

        # CAP negotiation during registration is independent too. Closing this
        # third device abruptly must not invalidate either existing session.
        with socket.create_connection(("127.0.0.1", int(local)), timeout=5) as raw:
            with context.wrap_socket(raw, server_hostname="127.0.0.1") as peer:
                peer.sendall(b"CAP LS 302\r\nCAP REQ :echo-message\r\nPASS terminal-secret\r\n"
                             b"NICK tablet\r\nUSER tablet 0 * :tablet\r\nCAP END\r\n")
                with peer.makefile("rb") as reader:
                    assert reader.readline() == b"CAP * LS echo-message\r\n"
                    assert reader.readline() == b"CAP * ACK echo-message\r\n"
                    assert b" 001 first " in reader.readline()
                    assert b" JOIN #room" in reader.readline()
                    assert b"Replay complete" in reader.readline()
                    peer.sendall(b"PRIVMSG observer :third device\r\n")
                    assert b"PRIVMSG observer :third device" in reader.readline()
        for client in (first, other, observer):
            until(client, "PRIVMSG observer :third device")

        send(other, "NICK retained", "JOIN #left")
        for client in (first, other):
            output = until(client, "JOIN #left")
            assert " NICK retained" in output, output
        send(first, "PART #left", "PRIVMSG ReTaInEd :self message", "NOTICE retained :self notice")
        for client in (first, other):
            output = until(client, "self notice")
            assert output.count("self message") == 1, output
        send(first, "@spoof=yes :fake PRIVMSG #room :first chat")
        for client in (first, other, observer):
            output = until(client, "PRIVMSG #room :first chat")
            assert ":retained!ircb@localhost PRIVMSG" in output, output
            assert "fake" not in output and "spoof" not in output
            assert "self notice" not in output and "self message" not in output, output

        send(other, "NOTICE observer :second chat", "PING only-laptop")
        until(observer, "NOTICE observer :second chat")
        reply = until(other, "PONG only-laptop")
        assert "second chat" not in reply, reply
        send(first, "PING only-first")
        reply = until(first, "PONG only-first")
        assert "second chat" in reply and "only-laptop" not in reply, reply

        send(observer, "PRIVMSG retained :direct fanout", "PRIVMSG #room :channel fanout")
        for client in (first, other):
            output = until(client, "channel fanout")
            assert output.count("direct fanout") == output.count("channel fanout") == 1, output

        # A forced transport failure must keep both TLS connections attached.
        send(observer, "KILL retained :exercise reconnect")
        until(proxy, "IRC upstream unavailable")
        until(proxy, "IRC upstream registered")
        until(observer, "retained!ircb@localhost JOIN #room")
        for client in (first, other):
            output = until(client, "JOIN #room")
            assert "Upstream reconnected" in output and " 001 " not in output, output
        send(other, "PRIVMSG #room :after reconnect")
        until(first, "after reconnect")
        until(observer, "after reconnect")
        send(other, "QUIT")
        assert other.wait(timeout=8) == 0
    send(observer, "PRIVMSG retained :surviving terminal")
    until(first, "surviving terminal")
    print("Two authenticated TLS clients shared chat, JOIN, NICK, reconnect and isolated detach")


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
            send(first, "JOIN #room")
            until(first, "JOIN #room")
            until(observer, "first!ircb@localhost JOIN #room")
            shared_devices(first, proxy, local, observer, ca)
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
            with run("ircx", **terminal(local, ca, "sibling", "terminal-secret")) as sibling:
                greeting = until(sibling, "Replay complete")
                assert "stored " not in greeting and "JOIN #room" in greeting, greeting
                send(sibling, "DETACH")
                assert sibling.wait(timeout=8) == 0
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
