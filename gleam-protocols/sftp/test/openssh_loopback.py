"""Check the real OTP SFTP listener with OpenSSH on loopback only."""

import os
import selectors
import signal
import socket
import subprocess
import tempfile
from pathlib import Path


def main():
    with tempfile.TemporaryDirectory(prefix="sftp-loopback-") as directory:
        base = Path(directory).resolve()
        root, host, user = (base / name for name in ("root", "host", "user"))
        for path in (root, host, user):
            path.mkdir(mode=0o700)
        for key in (host / "ssh_host_ed25519_key", user / "id_ed25519"):
            subprocess.run(
                ["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", key],
                check=True,
                timeout=15,
            )
        (user / "authorized_keys").write_bytes((user / "id_ed25519.pub").read_bytes())
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            port = str(sock.getsockname()[1])
        (user / "known_hosts").write_text(
            f"[127.0.0.1]:{port} " + (host / "ssh_host_ed25519_key.pub").read_text()
        )
        payload = bytes(range(256)) * 300
        (base / "input.bin").write_bytes(payload)
        server = subprocess.Popen(
            ["gleam", "run", "-m", "gleam_sftp/cli", "--", root, host, user,
             "test", "127.0.0.1", port],
            start_new_session=True,
            stdout=subprocess.PIPE,
            text=True,
        )
        try:
            with selectors.DefaultSelector() as selector:
                selector.register(server.stdout, selectors.EVENT_READ)
                assert selector.select(timeout=30), "listener did not start"
                assert "listener started" in server.stdout.readline()
            result = subprocess.run(
                ["sftp", "-F", "/dev/null", "-P", port, "-oBatchMode=yes",
                 "-oIdentitiesOnly=yes", "-oIdentityAgent=none",
                 "-oStrictHostKeyChecking=yes", "-oGlobalKnownHostsFile=/dev/null",
                 f"-oUserKnownHostsFile={user / 'known_hosts'}", "-i", user / "id_ed25519",
                 "-b", "-", "test@127.0.0.1"],
                cwd=base,
                input="put input.bin sample.bin\nls -l\nget sample.bin output.bin\nquit\n",
                stdout=subprocess.PIPE,
                text=True,
                timeout=20,
                check=True,
            )
            assert any(line.startswith("-rw") and line.endswith(" sample.bin")
                       for line in result.stdout.splitlines()), result.stdout
            assert (base / "output.bin").read_bytes() == payload
            subprocess.run(
                ["gleam", "run", "-m", "otp_loopback_client", "--", port, user],
                timeout=20,
                check=True,
            )
            assert (root / "reply.bin").read_bytes() == bytes([255, 0, 17])
        finally:
            if server.poll() is None:
                os.killpg(server.pid, signal.SIGTERM)
            try:
                server.communicate(timeout=6)
            except subprocess.TimeoutExpired:
                os.killpg(server.pid, signal.SIGKILL)
                server.communicate(timeout=3)
        print("OpenSSH and OTP loopback passed with verified host, put, ls -l and get")


if __name__ == "__main__":
    main()
