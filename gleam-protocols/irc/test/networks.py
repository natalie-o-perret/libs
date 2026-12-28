"""Two independent TLS networks and durable, per-device replay in one ircb VM."""
import ctypes
import os
import signal
import socket
import ssl
import tempfile
from contextlib import ExitStack, contextmanager
from pathlib import Path

from cli_loopback import run, send, until
from tls_restart import certificate, denied, port, terminal


class Peer:
    def __init__(self, stream):
        self.stream = stream

    def send(self, *commands):
        self.stream.write("".join(line + "\r\n" for line in commands).encode())

    def read(self, token):
        lines = []
        while len(lines) < 100:
            line = self.stream.readline()
            assert line, (token, lines)
            lines.append(line.decode())
            if token in lines[-1]:
                return "".join(lines)
        raise AssertionError((token, lines))

    def detach(self):
        self.send("DETACH")
        assert self.stream.readline() == b""


@contextmanager
def peer(context, number, secret, name="desk", expect="Replay complete", observer=False):
    with socket.create_connection(("127.0.0.1", int(number)), timeout=12) as raw:
        with context.wrap_socket(raw, server_hostname="127.0.0.1") as sock:
            with sock.makefile("rwb", buffering=0) as stream:
                p = Peer(stream)
                user = "observer" if observer else "device-" + name
                p.send("PASS " + secret, "NICK observer", f"USER {user} 0 * :local")
                p.greeting = p.read(expect)
                yield p


def profile(directory, name, upstream):
    return f"""
[[network]]
name = "{name}"
listen_port = 0
password_env = "IRC_{name}_LOCAL"
tls_cert = "{directory}/leaf.pem"
tls_key = "{directory}/leaf.key"
upstream_host = "127.0.0.1"
upstream_port = {upstream}
upstream_password_env = "IRC_{name}_REMOTE"
upstream_ca_file = "{directory}/ca.pem"
upstream_nick = "shared"
history_limit = 3
state_file = "{directory}/{name}.db"
"""


def exercise(directory):
    certificate(directory)
    ca = str(directory / "ca.pem")
    tls = ssl.create_default_context(cafile=ca)
    server = directory / "server.toml"
    server.write_text("name = 'test'\nport = 0\npassword_env = 'IRC_SECRET'\n"
                      "[operators]\nadmin = 'IRC_SECRET'\n")
    networks = directory / "networks.toml"
    settings = dict(IRC_BOUNCER_CONFIG=str(networks))
    with ExitStack() as stack:
        observers = {}
        config = ""
        for name in ("alpha", "beta"):
            remote = name + "-upstream-secret"
            settings[f"IRC_{name}_LOCAL"] = name + "-downstream-secret"
            settings[f"IRC_{name}_REMOTE"] = remote
            proc = stack.enter_context(run(
                "ircd", IRC_CONFIG=str(server), IRC_SECRET=remote,
                IRC_TLS_CERT=str(directory / "leaf.pem"), IRC_TLS_KEY=str(directory / "leaf.key")))
            upstream = port(proc, "listener")
            config += profile(directory, name, upstream)
            observer = stack.enter_context(peer(tls, upstream, remote, observer=True, expect="001 observer"))
            observer.send("OPER admin " + remote, "JOIN #room")
            observer.read("JOIN #room")
            observers[name] = observer

        networks.write_text(config)
        a, b = observers.values()
        secret_a, secret_b = settings["IRC_alpha_LOCAL"], settings["IRC_beta_LOCAL"]
        denied("ircb", **dict(settings, IRC_beta_LOCAL=secret_a))
        denied("ircx", **terminal("1", ca, "temp", secret_a), IRC_DEVICE_ID="bad.id")

        with run("ircb", **settings) as proxy:
            alpha, beta = port(proxy, "bouncer [alpha]"), port(proxy, "bouncer [beta]")
            assert alpha != beta
            with peer(tls, alpha, secret_b, expect="Registration failed") as bad:
                assert "001" not in bad.greeting
            with peer(tls, alpha, secret_a, "bad.id", expect="Registration failed") as bad:
                assert "001" not in bad.greeting
            with peer(tls, alpha, secret_a) as desk_a, peer(tls, beta, secret_b) as desk_b:
                for desk, observer in ((desk_a, a), (desk_b, b)):
                    assert "001 shared" in desk.greeting
                    desk.send("JOIN #room")
                    desk.read("JOIN #room")
                    observer.read("shared!ircb@localhost JOIN #room")
                with peer(tls, alpha, secret_a, expect="Device already attached") as duplicate:
                    assert "001" not in duplicate.greeting

                # Register the same label on both accounts. ircx's NICK can change.
                with run("ircx", **terminal(alpha, ca, "tablet", secret_a),
                         IRC_DEVICE_ID="phone") as mobile:
                    until(mobile, "Replay complete")
                    send(mobile, "DETACH")
                    assert mobile.wait(timeout=8) == 0
                with peer(tls, beta, secret_b, "phone") as mobile:
                    mobile.detach()
                with peer(tls, alpha, secret_a, "spare") as spare:
                    spare.detach()

                a.send("PRIVMSG shared :alpha-discard", "PRIVMSG #room :alpha-in")
                b.send("PRIVMSG #room :beta-in")
                assert "beta-" not in desk_a.read("alpha-in")
                assert "alpha-" not in desk_b.read("beta-in")
                desk_a.send("PRIVMSG observer :alpha-out")
                desk_b.send("NOTICE observer :beta-out")
                assert "beta-" not in a.read("alpha-out")
                assert "alpha-" not in b.read("beta-out")

                a.send("KILL shared :exercise independent reconnect")
                desk_a.read("Upstream disconnected")
                b.send("NOTICE shared :beta-only")
                output = desk_b.read("beta-only")
                assert "Upstream disconnected" not in output and "alpha-" not in output
                assert "Upstream reconnected" in desk_a.read("JOIN #room")
                a.read("shared!ircb@localhost JOIN #room")
                a.send("NOTICE shared :alpha-after")
                assert "beta-" not in desk_a.read("alpha-after")
                with peer(tls, alpha, secret_a, "phone") as mobile:
                    verify_alpha(mobile.greeting)
                    mobile.detach()
                # Barrier for the individual device acknowledgements before the crash.
                for desk in (desk_a, desk_b):
                    desk.send("PING sync")
                    desk.read("PONG sync")
                os.killpg(proxy.pid, signal.SIGKILL)

        for observer in (a, b):
            observer.read("QUIT")
        for db in (directory / "alpha.db", directory / "beta.db"):
            raw = db.read_bytes()
            for word in (b"secret", b"alpha-in", b"beta-in", b"phone", b"spare"):
                assert word not in raw
        # A renamed network cannot reuse the state even with the right password.
        networks.write_text(config.replace('name = "alpha"', 'name = "different"'))
        denied("ircb", **settings)
        networks.write_text(config)

        with run("ircb", **settings) as proxy:
            alpha, beta = port(proxy, "bouncer [alpha]"), port(proxy, "bouncer [beta]")
            for observer in (a, b):
                observer.read("shared!ircb@localhost JOIN #room")
            for number, secret, label in ((alpha, secret_a, "phone"), (alpha, secret_a, "desk"),
                                          (beta, secret_b, "desk")):
                with peer(tls, number, secret, label) as device:
                    assert "JOIN #room" in device.greeting
                    assert "alpha-" not in device.greeting and "beta-" not in device.greeting
                    device.detach()
            # First login sees only this account's bounded window. Further
            # logins resume from that device's own successful writes.
            with peer(tls, alpha, secret_a, "brand-new") as device:
                verify_alpha(device.greeting)
                device.detach()
            with peer(tls, alpha, secret_a, "brand-new") as device:
                assert "alpha-" not in device.greeting
                device.detach()
            with peer(tls, beta, secret_b, "phone") as mobile:
                replay = mobile.greeting
                assert "alpha-" not in replay
                assert replay.index("beta-in") < replay.index("beta-out") < replay.index("beta-only")
                mobile.detach()
            with peer(tls, alpha, secret_a, "spare") as spare:
                verify_alpha(spare.greeting)
                spare.detach()
            with peer(tls, alpha, secret_a, "spare") as spare:
                assert "alpha-" not in spare.greeting
    print("Two TLS networks, independent reconnect, bounded device replay and restart passed")


def verify_alpha(replay):
    assert "beta-" not in replay and "alpha-discard" not in replay, replay
    assert replay.index("alpha-in") < replay.index("alpha-out") < replay.index("alpha-after")


if __name__ == "__main__":
    assert ctypes.CDLL(None).prctl(36, 1, 0, 0, 0) == 0
    with tempfile.TemporaryDirectory(prefix="irc-networks-") as tmp:
        exercise(Path(tmp).resolve())
