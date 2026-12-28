"""Fresh test-only certificate authority, verified mutual TLS and SASL EXTERNAL."""

from contextlib import closing, ExitStack
import json
from pathlib import Path
import socket
import ssl
import subprocess
import sys
import tempfile
import time

from apps import Daemon, Peer, TOKEN
from runtime import write_config


def certificates(root):
    def openssl(*args):
        subprocess.run(["openssl", *args], cwd=root, check=True, timeout=10,
                       stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)

    key = ["-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1", "-nodes"]
    openssl("req", "-new", "-x509", *key, "-keyout", "ca.key", "-out", "ca.pem",
            "-days", "2", "-subj", "/CN=IRC fixture CA", "-addext", "basicConstraints=critical,CA:TRUE",
            "-addext", "keyUsage=critical,keyCertSign,cRLSign")
    for name in ("server", "client"):
        openssl("req", "-new", *key, "-keyout", name + ".key", "-out", name + ".csr",
                "-subj", "/CN=" + name)
        extensions = f"basicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage={name}Auth\n"
        if name == "server":
            extensions += "subjectAltName=DNS:example.test,IP:127.0.0.1\n"
        (root / "extensions").write_text(extensions)
        openssl("x509", "-req", "-in", name + ".csr", "-CA", "ca.pem", "-CAkey", "ca.key",
                "-CAcreateserial", "-out", name + ".pem", "-days", "2", "-extfile", "extensions")


def client_settings(root, port):
    return dict(server=f"127.0.0.1:{port}", nick="native", user="native",
                ca_file=str(root / "ca.pem"), tls_cert_file=str(root / "client.pem"),
                tls_key_file=str(root / "client.key"))


def authenticate(client, root, settings, accepted):
    config = root / "client.toml"
    write_config(config, "client", settings)
    run = subprocess.run([client, "--config", config, "QUIT"], text=True,
                         capture_output=True, timeout=8)
    assert (run.returncode == 0) == accepted, (run.stdout, run.stderr)
    assert (" 001 " in run.stdout) == accepted, run.stdout
    assert TOKEN not in run.stdout + run.stderr


def mutual_tls(root, server, client, bouncer):
    server_config = root / "server.toml"
    listener = dict(listen="", tls_listen="127.0.0.1:0", client_ca_file=str(root / "ca.pem"))
    cert, key = str(root / "server.pem"), str(root / "server.key")
    write_config(server_config, "server", dict(listener, tls_cert_file=cert, tls_key_file=key, password=TOKEN))
    with ExitStack() as stack:
        upstream = stack.enter_context(closing(Daemon(server, ["--config", server_config])))
        settings = dict(client_settings(root, upstream.port), password=TOKEN)
        authenticate(client, root, settings, True)
        authenticate(client, root, dict(settings, server_name="127.0.0.2"), False)
        authenticate(client, root, dict(settings, tls_key_file=key), False)
        authenticate(client, root, dict(settings, tls_cert_file="", tls_key_file=""), False)
        for version in (ssl.TLSVersion.TLSv1_2, ssl.TLSVersion.TLSv1_3):
            ctx = ssl.create_default_context(cafile=str(root / "ca.pem"))
            ctx.load_cert_chain(root / "client.pem", root / "client.key")
            ctx.minimum_version = ctx.maximum_version = version
            with closing(Peer(upstream.port, ctx)) as peer:
                assert any(" 001 " in line for line in peer.register("test" + str(int(version))))

        proxy_config = root / "bouncer.toml"
        write_config(proxy_config, "bouncer", dict(listener, tls_cert=cert, tls_key=key))
        with proxy_config.open("a") as out:
            out.write(f'\n[[bouncer.user]]\nname="reader"\npassword="{TOKEN}"\n[[bouncer.network]]\n')
            for field, value in dict(settings, name="local", nick="relay", auto_connect=True).items():
                out.write(f"{field}={json.dumps(value)}\n")
        proxy = stack.enter_context(closing(Daemon(bouncer, ["--config", proxy_config])))
        with closing(Peer(upstream.port, ctx)) as observer:
            observer.register("observer")
            deadline = time.monotonic() + 8
            while time.monotonic() < deadline:
                observer.send("ISON relay")
                if any(" 303 " in line and "relay" in line for line in observer.fence()):
                    break
                time.sleep(0.05)
            else:
                raise AssertionError("bouncer did not authenticate upstream")
        settings = dict(client_settings(root, proxy.port), password=f"reader/local:{TOKEN}")
        authenticate(client, root, settings, True)
        authenticate(client, root, dict(settings, tls_cert_file="", tls_key_file=""), False)
    print("PASS OpenSSL TLS 1.2/1.3, IP SAN checks, mutual TLS on server and both bouncer legs")


def external(root, client):
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain(root / "server.pem", root / "server.key")
    ctx.load_verify_locations(root / "ca.pem")
    ctx.verify_mode = ssl.CERT_REQUIRED
    names = []
    ctx.set_servername_callback(lambda _, name, __: names.append(name))
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        listener.settimeout(8)
        listener.listen(1)
        settings = dict(client_settings(root, listener.getsockname()[1]),
                        sasl_mechanism="EXTERNAL", server_name="example.test")
        config = root / "external.toml"
        write_config(config, "client", settings)
        with subprocess.Popen([client, "--config", config, "QUIT"], stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, text=True) as proc:
            try:
                with listener.accept()[0] as raw:
                    raw.settimeout(5)
                    with ctx.wrap_socket(raw, server_side=True) as link, link.makefile("rb") as stream:
                        assert names == ["example.test"] and link.getpeercert()
                        assert stream.readline() == b"CAP LS 302\r\n"
                        assert stream.readline().startswith(b"NICK ") and stream.readline().startswith(b"USER ")
                        link.sendall(b":irc CAP * LS :sasl=EXTERNAL\r\n")
                        assert stream.readline() == b"CAP REQ sasl\r\n"
                        link.sendall(b":irc CAP * ACK :sasl\r\n")
                        assert stream.readline() == b"AUTHENTICATE EXTERNAL\r\n"
                        link.sendall(b"AUTHENTICATE +\r\n")
                        assert stream.readline() == b"AUTHENTICATE +\r\n"
                        link.sendall(b":irc 903 native :Authenticated\r\n")
                        assert stream.readline() == b"CAP END\r\n"
                        link.sendall(b":irc 001 native :Welcome\r\n")
                        assert stream.readline() == b"QUIT\r\n"
                        link.unwrap().close()
                stdout, stderr = proc.communicate(timeout=5)
                assert proc.returncode == 0 and " 001 " in stdout, (stdout, stderr)
            finally:
                if proc.poll() is None:
                    proc.kill()
    print("PASS SNI and SASL EXTERNAL with a verified client certificate")


if __name__ == "__main__":
    server, client, bouncer = map(Path, sys.argv[1:])
    with tempfile.TemporaryDirectory(prefix="irc-openssl-") as directory:
        root = Path(directory)
        certificates(root)
        mutual_tls(root, server, client, bouncer)
        external(root, client)
