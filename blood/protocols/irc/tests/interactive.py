"""Loopback acceptance checks for all three native roles and the XDCC tool."""

import base64
import json
import os
from pathlib import Path
import selectors
import socket
import ssl
import subprocess
import sys
import tempfile

from apps import Daemon, Peer, TOKEN
from runtime import FIXTURES, write_config


def wait_line(process, fragment):
    pending = b""
    with selectors.DefaultSelector() as selector:
        selector.register(process.stdout, selectors.EVENT_READ)
        while True:
            assert selector.select(5), (fragment, pending)
            data = os.read(process.stdout.fileno(), 4096)
            assert data, (fragment, pending)
            pending += data
            while b"\n" in pending:
                raw, pending = pending.split(b"\n", 1)
                if fragment in json.loads(raw):
                    return


def interactive_chain(server, client, bouncer):
    daemon = Daemon(server, [0])
    proxy = proc = writer = None
    try:
        writer = Peer(daemon.port)
        writer.register("writer")
        writer.send("JOIN #roc")
        writer.fence()
        proxy = Daemon(bouncer, [0, daemon.port, "persistent"])
        # Wait for the upstream registration before attaching the downstream.
        for _ in range(100):
            writer.send("ISON persistent")
            seen = writer.fence()
            if any(" 303 " in line and "persistent" in line for line in seen):
                break
        else:
            raise AssertionError("bouncer did not register upstream")
        proc = subprocess.Popen(
            [client, "--interactive", str(proxy.port), "frontend"],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            env=dict(os.environ, IRC_PASSWORD=TOKEN),
        )
        wait_line(proc, " 001 persistent ")
        proc.stdin.write(b"/join #roc\r\n/invalid\n/msg #roc caf\xc3")
        proc.stdin.flush()
        writer.until(lambda line: line.startswith(":persistent!") and " JOIN #roc" in line)
        # A partial multibyte character on stdin must not block incoming traffic.
        writer.send("PRIVMSG #roc :while typing")
        wait_line(proc, " PRIVMSG #roc :while typing")
        proc.stdin.write(b"\xa9 from the terminal\n")
        proc.stdin.flush()
        writer.until(lambda line: line.endswith(" PRIVMSG #roc :café from the terminal"))
        stdout, stderr = proc.communicate(input=b"/msg writer private\n/quit bye\n", timeout=5)
        assert proc.returncode == 0 and b"Invalid input" in stderr, (stdout, stderr)
        writer.until(lambda line: line.endswith(" PRIVMSG writer private"))
        # Closing stdin sends a QUIT even without a trailing newline.
        done = subprocess.run(
            [client, "-i", str(daemon.port), "eofuser"],
            input=b"/msg writer eof", capture_output=True, timeout=5,
            env=dict(os.environ, IRC_PASSWORD=TOKEN),
        )
        assert done.returncode == 0, (done.stdout, done.stderr)
        writer.until(lambda line: line.endswith(" PRIVMSG writer eof"))
    finally:
        if proc and proc.poll() is None:
            proc.kill()
            proc.communicate()
        if writer:
            writer.close()
        if proxy:
            proxy.close()
        daemon.close()
    print("PASS interactive client through bouncer and server, partial UTF-8, direct messages, EOF")


def sasl_client(client, directory, port, user, secret, success):
    config = directory / "client.toml"
    write_config(config, "client", {
        "server": f"127.0.0.1:{port}", "server_name": "example.test", "tls": True,
        "ca_file": str(FIXTURES / "root.pem"), "nick": "native", "user": "native",
        "sasl_user": user, "sasl_pass": secret,
    })
    run = subprocess.run([client, "--config", config, "QUIT"], capture_output=True, text=True, timeout=8)
    assert (run.returncode == 0) == success, (run.stdout, run.stderr)
    assert (" 001 " in run.stdout) == success and (" 903 " in run.stdout) == success, run.stdout
    assert secret not in run.stdout + run.stderr


def tls_accounts(server, client, bouncer, directory):
    config = directory / "server.toml"
    write_config(config, "server", {
        "listen": "", "tls_listen": "127.0.0.1:0", "tls_cert_file": str(FIXTURES / "cert.pem"),
        "tls_key_file": str(FIXTURES / "key.pem"),
    })
    daemon = Daemon(server, ["--config", config], "alice=alice-test-token\nbob=bob-test-token-long",
                    operators="alice=separate-operator-token")
    proxy = peer = None
    try:
        sasl_client(client, directory, daemon.port, "alice", "alice-test-token", True)
        sasl_client(client, directory, daemon.port, "alice", "bob-test-token-long", False)
        context = ssl.create_default_context(cafile=str(FIXTURES / "root.pem"))
        peer = Peer(daemon.port, context)
        peer.send("CAP LS 302", "CAP REQ sasl", "AUTHENTICATE PLAIN")
        peer.until(lambda line: line == "AUTHENTICATE +")
        payload = base64.b64encode(b"bob\0alice\0alice-test-token").decode()
        peer.send("AUTHENTICATE " + payload)
        denied = peer.until(lambda line: " 904 " in line)
        assert not any(" 903 " in line or " 001 " in line for line in denied)
        # A fresh challenge binds the canonical account. OPER needs its separate token.
        peer.send("NICK operator", "USER operator 0 * :Operator", "AUTHENTICATE PLAIN")
        peer.until(lambda line: line == "AUTHENTICATE +")
        payload = base64.b64encode(b"\0alice\0alice-test-token").decode()
        peer.send("AUTHENTICATE " + payload, "CAP END")
        peer.until(lambda line: " 376 " in line)
        peer.send("OPER alice alice-test-token")
        peer.until(lambda line: " 464 " in line)
        peer.send("OPER alice separate-operator-token")
        peer.until(lambda line: " 381 " in line)
        config = directory / "bouncer.toml"
        write_config(config, "bouncer", {
            "listen": "", "tls_listen": "127.0.0.1:0", "tls_cert": str(FIXTURES / "cert.pem"),
            "tls_key": str(FIXTURES / "key.pem"),
        })
        with config.open("a") as out:
            out.write('\n[[bouncer.user]]\nname="reader"\npassword="frontend-private-token"\n')
            out.write('\n[[bouncer.network]]\nname="sample"\nnick="persistent"\nuser="alice"\n')
            out.write('sasl_user="alice"\nsasl_pass="alice-test-token"\ntls=true\nserver_name="example.test"\n')
            out.write(f'server="127.0.0.1:{daemon.port}"\nca_file={json.dumps(str(FIXTURES / "root.pem"))}\n')
        proxy = Daemon(bouncer, ["--config", config])
        sasl_client(client, directory, proxy.port, "reader/sample", "frontend-private-token", True)
        sasl_client(client, directory, proxy.port, "reader/wrong", "frontend-private-token", False)
        sasl_client(client, directory, proxy.port, "reader/sample", "wrong-private-token", False)
    finally:
        if proxy:
            proxy.close()
        if peer:
            peer.close()
        daemon.close()
    print("PASS TLS-only SASL PLAIN, account binding, bouncer network selection and refusals")


def packs(binary):
    with socket.socket() as irc:
        irc.bind(("127.0.0.1", 0))
        irc.listen(1)
        irc.settimeout(4)
        endpoint = "127.0.0.1:" + str(irc.getsockname()[1])
        cmd = [binary, "--server", endpoint, "--nick", "reader", "--channel", "#archive", "--bot", "bot", "--list"]
        with subprocess.Popen(cmd, env=dict(os.environ, IRC_PASSWORD=TOKEN), stdout=subprocess.PIPE, stderr=subprocess.PIPE) as proc:
            try:
                with irc.accept()[0] as peer:
                    peer.settimeout(4)
                    with peer.makefile("rb") as stream:
                        for _ in range(3):
                            assert stream.readline()
                        peer.sendall(b":irc 001 reader :Welcome\r\n")
                        assert stream.readline() == b"JOIN #archive\r\n"
                        peer.sendall(b":reader!u@host JOIN #archive\r\n")
                        assert stream.readline() == b"PRIVMSG bot :XDCC LIST\r\n"
                        peer.sendall(
                            b":other!u@h NOTICE reader :#2 1x [1K] foreign\r\n"
                            b":bot!u@h NOTICE someone :#2 1x [1K] wrong-recipient\r\n"
                            b":bot!u@h NOTICE reader :#3 4x [1K] pack \x1b[2J.bin\r\n"
                            b":bot!u@h NOTICE reader :#3 4x [1K] duplicate\r\n"
                        )
                stdout, stderr = proc.communicate(timeout=4)
                assert proc.returncode == 0 and stdout.startswith(b"#3 4x "), (stdout, stderr)
                assert stdout.count(b"\n") == 1 and b"\x1b" not in stdout and b"duplicate" not in stdout
            finally:
                if proc.poll() is None:
                    proc.kill()
    print("PASS XDCC listing, channel confirmation, sender/target filtering and safe output")


if __name__ == "__main__":
    server, client, bouncer, ircx = (Path(arg).resolve() for arg in sys.argv[1:])
    interactive_chain(server, client, bouncer)
    with tempfile.TemporaryDirectory(prefix="irc-accounts-", dir=Path.cwd()) as temp:
        tls_accounts(server, client, bouncer, Path(temp))
    packs(ircx)
