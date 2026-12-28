"""One Roc process, concurrent networks, private device cursors and restart."""

import select
import socket
import subprocess
import sys
import tempfile
from contextlib import ExitStack, contextmanager
from pathlib import Path

SERVER, CLIENT, BOUNCER = sys.argv[1:]
A, B = "first-network-token", "second-network-token"
UP_A, UP_B = "first-upstream-token", "second-upstream-token"


@contextmanager
def service(*args, before_listen=None, **env):
    process = subprocess.Popen(args, env=env, stdout=subprocess.PIPE, bufsize=0)

    def listening():
        assert select.select([process.stdout], [], [], 10)[0], args
        fields = process.stdout.readline().decode().split()
        assert fields and fields[0] == "LISTEN", (args, fields)
        return fields[1:]

    try:
        if before_listen:
            before_listen()
        if "--networks" in args:
            ports = {}
            for _ in range(2):
                port, name = listening()
                ports[name] = port
            yield ports["A"], ports["B"]
        else:
            yield listening()[0]
    finally:
        process.terminate()
        process.wait(timeout=5)
        process.stdout.close()


class Peer:
    def __init__(self, stack, port, password, device="", *, reject=None):
        sock = stack.enter_context(socket.create_connection(("127.0.0.1", int(port)), 10))
        self.wire = stack.enter_context(sock.makefile("rwb"))
        nick, user = ("bob", "observer") if not device else ("ui", "device-" + device)
        self.send(f"NICK {nick}", f"USER {user} 0 * UI", f"PASS {password}")
        if reject:
            assert self.wire.readline().decode().strip() == "ERROR :" + reject
            assert not self.wire.read()
        else:
            accepted = "alice" if device else "bob"
            assert len(self.until(f" 001 {accepted} ")) == 1
            self.until(f" 376 {accepted} ")

    def send(self, *lines):
        self.wire.write("".join(line + "\r\n" for line in lines).encode())
        self.wire.flush()

    def until(self, text):
        lines = []
        for _ in range(160):
            line = self.wire.readline().decode().strip()
            assert line, f"disconnected before {text!r}"
            lines.append(line)
            if text in line:
                return lines
        raise AssertionError(text)

    def replay(self, *expected):
        self.send("PING checkpoint")
        messages = [line.split(" PRIVMSG alice ")[1] for line in self.until("PONG checkpoint")
                    if " PRIVMSG alice " in line]
        assert messages == list(expected), (messages, expected)

    def join(self):
        self.send("JOIN #room")
        self.until(" 366 ")

    def detach(self):
        self.send("DETACH")
        assert not self.wire.read()


def invalid(options, error, **changes):
    result = subprocess.run([BOUNCER, "--networks"], env={**options, **changes},
                            timeout=5, capture_output=True, text=True)
    assert result.returncode and error in result.stderr and not result.stdout, result
    assert not any(token in result.stderr for token in [A, B, UP_A, UP_B])


def cli(port, device, fail=False):
    result = subprocess.run([CLIENT, port, "ui", "QUIT"], timeout=7, capture_output=True,
                            env={"IRC_PASSWORD": A, "IRC_DEVICE_ID": device}, text=True)
    if fail:
        assert result.returncode and "InvalidDevice" in result.stderr, result
    else:
        assert result.returncode == 0 and " 001 alice " in result.stdout, result
    return result.stdout


def exercise(stack, directory):
    server = stack.enter_context(ExitStack())
    a = server.enter_context(service(SERVER, "0", IRC_PASSWORD=UP_A))
    b = stack.enter_context(service(SERVER, "0", IRC_PASSWORD=UP_B))
    first, second = directory / "a", directory / "b"
    config = f"A 0 127.0.0.1 {a} alice\nB 0 127.0.0.1 {b} alice"
    options = dict(IRC_BOUNCER_CONFIG=config, IRC_A_PASSWORD=A, IRC_B_PASSWORD=B,
                   IRC_A_UPSTREAM_PASSWORD=UP_A, IRC_B_UPSTREAM_PASSWORD=UP_B,
                   IRC_A_HISTORY_FILE=str(first), IRC_B_HISTORY_FILE=str(second))
    invalid(options, "DuplicateProfile", IRC_B_PASSWORD=A)
    invalid(options, "DuplicateProfile", IRC_B_HISTORY_FILE=f"{directory}/../{directory.name}/a")
    invalid(options, "InvalidProfile", IRC_BOUNCER_CONFIG="invalid")
    invalid(options, "TlsRequired", IRC_BOUNCER_CONFIG=f"A 0 irc.example.org {a} alice")
    assert not first.exists() and not second.exists()

    # An unresponsive third registration must never stall the other two.
    stalled = stack.enter_context(socket.create_server(("127.0.0.1", 0)))
    stalled.settimeout(4)
    stall = f"WAIT 0 127.0.0.1 {stalled.getsockname()[1]} parked"
    initial = {**options, "IRC_BOUNCER_CONFIG": stall + "\n" + config,
               "IRC_WAIT_PASSWORD": "no-fallback-credential"}
    with service(BOUNCER, "--networks", **initial) as (left, right):
        with stalled.accept()[0] as raw, raw.makefile("rb") as stream:
            raw.settimeout(3)
            assert stream.readline() == b"NICK parked\r\n"
            assert stream.readline().startswith(b"USER roc ")
            phone = Peer(stack, left, A, "phone")
            other = Peer(stack, right, B, "phone")
            raw.sendall(b":remote 464 parked :login refused\r\n")
        laptop = Peer(stack, left, A, "laptop")
        tablet = Peer(stack, right, B, "tablet")
        watcher = Peer(stack, a, UP_A)
        observer = Peer(stack, b, UP_B)
        original = first.read_bytes()
        Peer(stack, left, B, "wrong", reject="Access denied")
        Peer(stack, left, A, "phone", reject="Device already attached")
        Peer(stack, left, A, "bad!", reject="Invalid device ID")
        cli(left, "a" * 33, fail=True)
        assert original == first.read_bytes()

        watcher.send("PRIVMSG alice left-live")
        observer.send("PRIVMSG alice right-live")
        for peer, marker in [(phone, "left-live"), (other, "right-live"),
                             (laptop, "left-live"), (tablet, "right-live")]:
            assert len(peer.until("PRIVMSG alice " + marker)) == 1
        phone.send("PRIVMSG bob left-out")
        other.send("PRIVMSG bob right-out")
        assert laptop.until("left-out") == [":alice PRIVMSG bob left-out"]
        assert tablet.until("right-out") == [":alice PRIVMSG bob right-out"]
        watcher.until("left-out")
        observer.until("right-out")
        phone.detach()
        other.detach()
        laptop.join()
        tablet.join()
        observer.join()
        watcher.send("PRIVMSG alice left-missed")
        laptop.until("left-missed")
        server.close()
        observer.send("PRIVMSG alice right-missed")
        tablet.until("right-missed")

        stack.enter_context(service(SERVER, a, IRC_PASSWORD=UP_A))
        laptop.until("alice!roc@localhost JOIN #room")
        watcher = Peer(stack, a, UP_A)
        watcher.join()
        watcher.send("PRIVMSG alice left-reconnected")
        laptop.until("left-reconnected")
        laptop.replay()
        tablet.replay()

    watcher.until("alice!roc@localhost QUIT")
    observer.until("alice!roc@localhost QUIT")
    saved = first.read_bytes()
    assert b"right-" not in saved and b"left-" not in second.read_bytes()
    for token in [A, B, UP_A, UP_B]:
        assert token.encode() not in saved + second.read_bytes()
    invalid(options, "InvalidSnapshot", IRC_BOUNCER_CONFIG=f"B 0 127.0.0.1 {a} alice",
            IRC_B_HISTORY_FILE=str(first))
    assert b"phone=2" in saved
    first.write_bytes(saved.replace(b"phone=2", b"phone=99"))
    invalid(options, "InvalidSnapshot")
    first.write_bytes(saved)
    with service(BOUNCER, "--networks", **options) as (left, right):
        Peer(stack, left, A, "laptop").replay()
        Peer(stack, right, B, "tablet").replay()
        Peer(stack, right, B, "phone").replay("right-missed")
        missed = cli(left, "phone")
        assert "left-missed" in missed and "left-reconnected" in missed and "left-live" not in missed
        assert "PRIVMSG" not in cli(left, "phone")


def explicit_error(stack):
    listener = stack.enter_context(socket.create_server(("127.0.0.1", 0)))
    listener.settimeout(4)
    a = str(listener.getsockname()[1])
    b = stack.enter_context(service(SERVER, "0", IRC_PASSWORD=UP_B))
    config = f"A 0 127.0.0.1 {a} alice\nB 0 127.0.0.1 {b} alice"
    options = dict(IRC_BOUNCER_CONFIG=config, IRC_A_PASSWORD=A, IRC_B_PASSWORD=B,
                   IRC_A_UPSTREAM_PASSWORD=UP_A, IRC_B_UPSTREAM_PASSWORD=UP_B)
    welcome = b":server 001 alice :welcome\r\n"
    shutdown = b"ERROR :Restarting server\r\n"

    def registration():
        sock = stack.enter_context(listener.accept()[0])
        sock.settimeout(4)
        wire = stack.enter_context(sock.makefile("rwb", buffering=0))
        assert wire.readline() == f"PASS {UP_A}\r\n".encode()
        assert wire.readline() == b"NICK alice\r\n"
        assert wire.readline().startswith(b"USER roc ")
        return wire

    def start():
        nonlocal original
        original = registration()
        original.write(welcome)

    original = None
    with service(BOUNCER, "--networks", before_listen=start, **options) as (left, right):
        active = Peer(stack, left, A, "phone")
        away = Peer(stack, left, A, "laptop")
        other = Peer(stack, right, B, "phone")
        original.write(b":bob PRIVMSG alice seen\r\n")
        active.until("alice seen")
        away.until("alice seen")
        away.detach()
        active.send("JOIN #room")
        assert original.readline() == b"JOIN #room\r\n"
        # Keep the sending socket open. ERROR alone must trigger the retry.
        original.write(b":alice JOIN #room\r\n:bob PRIVMSG alice before\r\n" + shutdown)
        active.until("alice before")
        resumed = registration()
        other.replay()  # Still responsive while the first profile awaits its welcome.
        resumed.write(welcome)
        assert resumed.readline() == b"JOIN #room\r\n"
        resumed.write(b":alice JOIN #room\r\n:bob PRIVMSG alice after\r\n")
        assert active.until("alice after") == [":alice JOIN #room", ":bob PRIVMSG alice after"]
        Peer(stack, left, A, "laptop").replay("before", "after")

    with service(BOUNCER, "0", a, "alice", before_listen=start,
                 IRC_PASSWORD=A, IRC_UPSTREAM_PASSWORD=UP_A) as port:
        legacy = Peer(stack, port, A, "phone")
        original.write(shutdown)
        assert legacy.wire.readline() == b"ERROR :Upstream disconnected\r\n"
        assert not legacy.wire.read()


def bounded(stack):
    upstream = stack.enter_context(service(SERVER, "0", IRC_PASSWORD=UP_A))
    port = stack.enter_context(service(BOUNCER, "0", upstream, "alice",
                                       IRC_PASSWORD=A, IRC_UPSTREAM_PASSWORD=UP_A))
    watcher = Peer(stack, upstream, UP_A)
    active = Peer(stack, port, A, "active")
    Peer(stack, port, A, "away").detach()
    msg = "PRIVMSG alice identical"
    watcher.send(*([msg] * 101))
    for _ in range(101):
        active.until(msg)
    away = Peer(stack, port, A, "away")
    away.replay(*(["identical"] * 100))
    away.detach()
    watcher.send(msg)
    active.until(msg)
    Peer(stack, port, A, "away").replay("identical")


with tempfile.TemporaryDirectory() as work, ExitStack() as stack:
    exercise(stack, Path(work))
    explicit_error(stack)
    bounded(stack)
    print("Network isolation, concurrent traffic, reconnect and durable per-device replay passed.")
