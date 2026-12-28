"""Simultaneous devices on one native Roc bouncer. All ports are loopback."""

import select
import socket
import subprocess
import sys
import tempfile
from contextlib import ExitStack, contextmanager
from pathlib import Path

SERVER, BOUNCER = sys.argv[1:]
UP = "local-server-token"
DOWN = "private-bouncer-token"


@contextmanager
def service(*args, **env):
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


class Device:
    def __init__(self, stack, port):
        sock = stack.enter_context(socket.create_connection(("127.0.0.1", int(port)), 10))
        self.stream = stack.enter_context(sock.makefile("rwb"))

    def send(self, *lines):
        self.stream.write(("".join(line + "\r\n" for line in lines)).encode())
        self.stream.flush()

    def until(self, text):
        received = []
        for _ in range(160):
            line = self.stream.readline().decode().strip()
            assert line, f"disconnected before {text!r}"
            received.append(line)
            if text in line:
                return received
        raise AssertionError(text)

    def login(self, name, accepted, password=DOWN):
        self.send(f"PASS {password}", f"NICK {name}", f"USER {name} 0 * Device")
        assert len(self.until(f" 001 {accepted} ")) == 1
        self.until(f" 376 {accepted} ")
        return self

    def quit(self):
        self.send("QUIT")
        assert self.stream.read() == b""


def exercise(stack, upstream, port):
    bob = Device(stack, upstream).login("bob", "bob", UP)
    bob.send("JOIN #room")
    bob.until(" 366 bob ")
    first = Device(stack, port).login("phone", "alice")
    second = Device(stack, port).login("laptop", "alice")
    pending = Device(stack, port)
    pending.send("NICK pending", "USER pending 0 * Pending")
    first.send("JOIN #room")
    for device in [first, second]:
        device.until(" 366 alice ")
    bob.until("alice!roc@localhost JOIN #room")

    bob.send("PRIVMSG #room :both devices")
    for device in [first, second]:
        device.until("PRIVMSG #room :both devices")
    first.send("PRIVMSG #room :from phone")
    assert second.until("from phone") == [":alice PRIVMSG #room :from phone"]
    bob.until("alice!roc@localhost PRIVMSG #room :from phone")
    second.send("NOTICE bob :from laptop")
    assert first.until("from laptop") == [":alice NOTICE bob :from laptop"]
    bob.until("alice!roc@localhost NOTICE bob :from laptop")

    # A pending socket sees neither replay nor live or sibling traffic.
    pending.send("PING pending", f"PASS {UP}")
    assert pending.until("Access denied") == ["PONG pending", "ERROR :Access denied"]
    assert pending.stream.read() == b""
    second.send("NICK retained")
    for device in [first, second]:
        device.until("NICK retained")
    first.quit()
    bob.send("PRIVMSG retained :only one left")
    second.until("only one left")
    returning = Device(stack, port).login("tablet", "retained")
    replay = returning.until("only one left")
    assert sum("both devices" in line for line in replay) == 1
    assert any(" JOIN #room" in line for line in replay)
    returning.until(" 366 retained ")
    return second, returning


def check_reconnect(stack, upstream, devices):
    for device in devices:
        device.until("retained!roc@localhost JOIN #room")
    bob = Device(stack, upstream).login("bob", "bob", UP)
    bob.send("JOIN #room")
    bob.until(" 366 bob ")
    devices[0].send("PRIVMSG bob :after reconnect")
    devices[1].until(":retained PRIVMSG bob :after reconnect")
    bob.until("retained!roc@localhost PRIVMSG bob :after reconnect")

    # The single shared log must retain exactly 100 messages, once each.
    messages = [f"PRIVMSG retained item-{index:03d}" for index in range(102)]
    bob.send(*messages)
    for device in devices:
        received = device.until(messages[-1])
        assert [line.split(" ", 1)[1] for line in received if " item-" in line] == messages
    return bob, messages[-100:]


def memory_only():
    for limit in ["0", "65", "many"]:
        failed = subprocess.run([BOUNCER, "0", "1", "alice"], timeout=3, capture_output=True,
                                env={"IRC_PASSWORD": DOWN, "IRC_CLIENT_LIMIT": limit})
        assert failed.returncode and b"InvalidClientLimit" in failed.stderr, failed
    with ExitStack() as stack:
        upstream = stack.enter_context(service(SERVER, "0", IRC_PASSWORD=UP))
        port = stack.enter_context(service(BOUNCER, "0", upstream, "alice",
                                           IRC_PASSWORD=DOWN, IRC_UPSTREAM_PASSWORD=UP, IRC_CLIENT_LIMIT="8"))
        peers = [Device(stack, port).login(f"user{i}", "alice") for i in range(8)]
        full = Device(stack, port)
        assert full.stream.read() == b"ERROR :Bouncer full\r\n"
        peers[0].send(":forged PRIVMSG bob invalid")
        assert peers[0].stream.read() == b""
        replacement = Device(stack, port).login("new", "alice")
        replacement.send("DETACH")
        assert replacement.stream.read() == b""
        replacement = Device(stack, port).login("rejoined", "alice")
        bob = Device(stack, upstream).login("bob", "bob", UP)
        bob.send("PRIVMSG alice :all eight")
        for peer in [*peers[1:], replacement]:
            assert peer.until("all eight") == [":bob!roc@localhost PRIVMSG alice :all eight"]


memory_only()
with tempfile.TemporaryDirectory() as directory, ExitStack() as stack:
    options = dict(IRC_PASSWORD=DOWN, IRC_UPSTREAM_PASSWORD=UP,
                   IRC_HISTORY_FILE=str(Path(directory) / "history"))
    server = stack.enter_context(ExitStack())
    upstream = server.enter_context(service(SERVER, "0", IRC_PASSWORD=UP))
    with service(BOUNCER, "0", upstream, "alice", **options) as port:
        devices = exercise(stack, upstream, port)
        server.close()
        stack.enter_context(service(SERVER, upstream, IRC_PASSWORD=UP))
        observer, expected = check_reconnect(stack, upstream, devices)

    # Confirm the server released the old nickname before restarting.
    observer.until("retained!roc@localhost QUIT Disconnected")
    for device in devices:
        assert device.stream.read() == b""
    with service(BOUNCER, "0", upstream, "alice", **options) as resumed:
        for name in ["phone", "laptop"]:
            peer = Device(stack, resumed).login(name, "retained")
            replay = peer.until(expected[-1])
            assert [line.split(" ", 1)[1] for line in replay if " item-" in line] == expected
    print("Independent logins, sibling chat, detach, two-device reconnect and bounded restart replay passed.")
