"""Run three native IRC programmes on loopback with isolated test secrets."""

import ctypes
import os
import socket
from contextlib import contextmanager
import queue
import signal
import subprocess
import tempfile
import threading
import time
from pathlib import Path


def until(process, expected, timeout=35):
    if not hasattr(process, "output_lines"):
        process.output_lines = queue.Queue()

        def read_output():
            for line in process.stdout:
                process.output_lines.put(line)
            process.output_lines.put(None)

        threading.Thread(target=read_output, daemon=True).start()
    deadline = time.monotonic() + timeout
    lines = []
    while time.monotonic() < deadline:
        try:
            line = process.output_lines.get(timeout=max(0, deadline - time.monotonic()))
        except queue.Empty:
            break
        if line is None:
            break
        lines.append(line)
        if expected in line:
            return "".join(lines)
    raise AssertionError(f"Missing {expected!r}: {lines!r}")


def group_alive(pgid):
    try:
        os.killpg(pgid, 0)
        return True
    except ProcessLookupError:
        return False


def signal_group(pgid, sig):
    try:
        os.killpg(pgid, sig)
    except ProcessLookupError:
        pass


def stop(process):
    # The wrapper may exit before Erlang, so always clean its private process group.
    signal_group(process.pid, signal.SIGTERM)
    try:
        process.wait(timeout=5)
    except subprocess.TimeoutExpired:
        signal_group(process.pid, signal.SIGKILL)
        process.wait(timeout=5)
    for force in (False, True):
        if force:
            signal_group(process.pid, signal.SIGKILL)
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline:
            try:
                while os.waitpid(-process.pid, os.WNOHANG)[0]:
                    pass
            except ChildProcessError:
                pass
            if not group_alive(process.pid):
                return
            time.sleep(0.05)
    raise AssertionError("CLI process group survived cleanup")


@contextmanager
def run(module, **settings):
    env = {k: v for k, v in os.environ.items() if not k.startswith("IRC_")}
    process = subprocess.Popen(
        ["gleam", "run", "-m", "gleam_irc/" + module],
        env=dict(env, **settings),
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        text=True,
        start_new_session=True,
    )
    try:
        yield process
    finally:
        stop(process)


def client(port, nick, password):
    return run(
        "ircx",
        IRC_HOST="127.0.0.1",
        IRC_PORT=port,
        IRC_NICK=nick,
        IRC_TLS="false",
        IRC_PASSWORD=password,
    )


def send(process, *lines):
    process.stdin.write("\n".join(lines) + "\n")
    process.stdin.flush()


def check_bouncer(observer, upstream_port):
    with run(
        "ircb",
        IRC_LISTEN_PORT="0",
        IRC_PASSWORD="local-secret",
        IRC_UPSTREAM_HOST="127.0.0.1",
        IRC_UPSTREAM_PORT=upstream_port,
        IRC_UPSTREAM_TLS="false",
        IRC_UPSTREAM_NICK="persistent",
        IRC_UPSTREAM_PASSWORD="secret",
        IRC_HISTORY_LIMIT="2",
        IRC_CLIENT_LIMIT="1",
    ) as bouncer:
        line = until(bouncer, "IRC loopback bouncer started on 127.0.0.1:")
        local = line.strip().rsplit(":", 1)[1]
        until(bouncer, "IRC upstream registered")
        send(observer, "JOIN #room")
        until(observer, "JOIN #room")
        with client(local, "terminal", "local-secret") as first:
            until(first, "001 persistent")
            send(first, "JOIN #room")
            until(observer, "persistent!ircb@localhost JOIN #room")
            until(first, "JOIN #room")
            send(first, "@spoof=yes :fake PRIVMSG #room :online message")
            line = until(observer, "online message")
            assert ":persistent!ircb@localhost PRIVMSG #room" in line
            assert "spoof" not in line and "fake" not in line
            send(first, "PING local-check")
            until(first, "PONG local-check")
            with socket.create_connection(("127.0.0.1", int(local)), timeout=5) as busy:
                busy.sendall(b"PASS local-secret\r\nNICK busy\r\nUSER busy 0 * :busy\r\n")
                assert busy.makefile("rb").readline(512) == b"ERROR :Terminal limit reached\r\n"
            send(first, "DETACH")
            assert first.wait(timeout=5) == 0

        send(observer, "PRIVMSG #room expired", "PRIVMSG #room retained",
             "PRIVMSG persistent private", "PING sent")
        until(observer, "PONG sent")
        # No upstream registration or missed lines go to a failed login.
        with socket.create_connection(("127.0.0.1", int(local)), timeout=5) as bad:
            bad.sendall(b"PASS wrong\r\n")
            assert bad.makefile("rb").readline(512) == b"ERROR :Registration failed\r\n"

        with client(local, "other", "local-secret") as second:
            replay = until(second, "Replay complete")
            assert "001 persistent" in replay and "JOIN #room" in replay, replay
            assert "expired" not in replay, replay
            assert replay.index("retained") < replay.index("private"), replay
            send(second, "QUIT :close terminal")
            assert second.wait(timeout=5) == 0

        with client(local, "third", "local-secret") as third:
            replay = until(third, "Replay complete")
            assert "retained" not in replay and "private" not in replay, replay
            assert "JOIN #room" in replay
            send(third, "QUIT")
            assert third.wait(timeout=5) == 0

        # Only a genuine upstream failure should reconnect and rejoin.
        send(observer, "KILL persistent :reconnect test")
        until(bouncer, "IRC upstream unavailable")
        until(bouncer, "IRC upstream registered")
        until(observer, "persistent!ircb@localhost JOIN #room")
        print("Bouncer: detached session, authentication, bounded replay and rejoin passed")


def main():
    # Linux subreaping lets this test adopt and reap launcher descendants.
    libc = ctypes.CDLL(None, use_errno=True)
    if libc.prctl(36, 1, 0, 0, 0) != 0:
        raise OSError(ctypes.get_errno(), "Cannot enable child subreaping")
    with tempfile.TemporaryDirectory(prefix="irc-cli-") as directory:
        config = Path(directory) / "irc.toml"
        config.write_text(
            "name = 'test'\nport = 0\npassword_env = 'IRC_TEST_PASSWORD'\n"
            "[accounts]\naccount = 'IRC_TEST_PASSWORD'\n"
            "[operators]\nadmin = 'IRC_TEST_PASSWORD'\n"
        )
        with run("ircd", IRC_CONFIG=str(config), IRC_TEST_PASSWORD="secret") as daemon:
            line = until(daemon, "IRC loopback listener started on 127.0.0.1:")
            port = line.strip().rsplit(":", 1)[1]
            with client(port, "cli", "secret") as observer:
                until(observer, "001 cli")
                send(observer, "PING cli-token")
                until(observer, "PONG cli-token")
                send(observer, "OPER admin secret")
                until(observer, "381 cli")
                send(observer, "STATS u")
                until(observer, "242 cli")
                check_bouncer(observer, port)
                send(observer, "QUIT :done")
                assert observer.wait(timeout=5) == 0
        print("CLI loopback: registration, PING, OPER, STATS, QUIT and cleanup passed")


if __name__ == "__main__":
    main()
