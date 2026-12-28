#!/usr/bin/env python3
"""Check device replay across 25 IRC server and bouncer pairings on Linux.

Requires Python 3.11+, OpenSSL and the pinned compilers in the language workflows.
Run these commands from the repository root.

    (cd blood && blood pkg fetch && bash protocols/irc/build.sh)
    (cd clojure/protocols/irc && clojure -P -M:ircd)
    (cd go/protocols/irc && GOWORK=off make bins)
    (cd gleam/gleam-protocols/irc && gleam build)
    (cd roc && bash protocols/irc/native/build.sh)

    python3 conformance/irc/devices.py .
    python3 conformance/irc/devices.py . --server gleam --bouncer roc

BLOOD_BIN, GO_BIN and ROC_BIN override binary directories. Use Blood's ircd
for multi-channel chat. GLEAM_IRC overrides the Gleam project directory.
Set individual executable paths with e.g. BLOOD_SERVER, ROC_BOUNCER or
GLEAM_SERVER. Otherwise Gleam runs via gleam run -m gleam_irc/ircd or ircb.
Clojure uses its own ircd and ircb aliases from CLOJURE_IRC. The Clojure
pairs need the JDK keytool and the Python bcrypt package for test fixtures.

Each pairing runs two independent TLS servers and one bouncer on loopback.
It uses fresh credentials, a private test CA and a temporary history store.
Two device labels are reused on both networks under the same upstream nick.
The test checks duplicate refusal, concurrent traffic, selective replay,
channel rejoin and a restart with different outstanding messages per device.
"""
import argparse
import ctypes
import json
import os
import queue
import secrets
import shutil
import signal
import socket
import ssl
import subprocess
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack, contextmanager
from pathlib import Path

HOST = "127.0.0.1"
NETWORKS = ("alpha", "beta")
LANGUAGES = ("blood", "go", "roc", "gleam", "clojure")
DESK = "Desk_2"
PHONE = "Phone_1-A"


def path(variable, default):
    return Path(os.environ.get(variable, default)).expanduser().resolve()


def commands(root, servers, bouncers):
    defaults = {
        "blood": "blood/target/irc",
        "go": "go/protocols/irc/bin",
        "roc": "roc",
    }
    gleam = path("GLEAM_IRC", root / "gleam/gleam-protocols/irc")
    clojure = path("CLOJURE_IRC", root / "clojure/protocols/irc")
    programs = {}
    for role, languages in (("server", servers), ("bouncer", bouncers)):
        for lang in languages:
            variable = f"{lang}_{role}".upper()
            name = "ircd" if role == "server" else "ircb"
            if lang == "clojure" and variable not in os.environ:
                if not (clojure / "deps.edn").is_file() or not shutil.which("clojure"):
                    raise SystemExit(f"Need clojure on PATH and a project at {clojure}")
                programs[lang, role] = (["clojure", "-M:" + name], clojure)
                continue
            if lang == "gleam" and variable not in os.environ:
                if not (gleam / "gleam.toml").is_file() or not shutil.which("gleam"):
                    raise SystemExit(f"Need gleam on PATH and a project at {gleam}")
                programs[lang, role] = (["gleam", "run", "-m", "gleam_irc/" + name], gleam)
                continue
            if lang == "roc" or (lang == "blood" and role == "bouncer"):
                name = "irc-" + role
            directory = path(lang.upper() + "_BIN", root / defaults.get(lang, ""))
            exe = path(variable, directory / name)
            if not exe.is_file() or not os.access(exe, os.X_OK):
                raise SystemExit(f"Cannot execute {exe}. Set {variable} or build the binary.")
            programs[lang, role] = ([exe], None)
    return programs


def certificates(folder):
    def openssl(*args):
        subprocess.run(["openssl", *args], cwd=folder, check=True, timeout=30,
                       stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)

    ec = ("-new", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1", "-nodes")
    openssl("req", *ec, "-x509", "-days", "1", "-subj", "/CN=IRC-Test-Authority",
            "-keyout", "ca.key", "-out", "ca.pem",
            "-addext", "basicConstraints=critical,CA:TRUE",
            "-addext", "keyUsage=critical,keyCertSign,cRLSign",
            "-addext", "subjectKeyIdentifier=hash",
            "-addext", "authorityKeyIdentifier=keyid:always")
    (folder / "extensions").write_text(
        "basicConstraints=critical,CA:FALSE\nsubjectAltName=IP:127.0.0.1,DNS:localhost\n"
        "extendedKeyUsage=serverAuth\nkeyUsage=critical,digitalSignature\n"
        "subjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid:always\n")
    openssl("req", *ec, "-subj", "/CN=localhost", "-keyout", "server.key", "-out", "server.csr")
    openssl("x509", "-req", "-in", "server.csr", "-CA", "ca.pem", "-CAkey", "ca.key",
            "-CAcreateserial", "-days", "1", "-out", "server.pem", "-extfile", "extensions")
    openssl("verify", "-x509_strict", "-CAfile", "ca.pem", "-purpose", "sslserver", "server.pem")
    return folder / "ca.pem", folder / "server.pem", folder / "server.key"


def jvm_stores(folder):
    """Use exactly the same server key and CA as the other four implementations."""
    password = secrets.token_hex(16)
    env = dict(os.environ, STOREPASS=password)
    subprocess.run(["openssl", "pkcs12", "-export", "-in", "server.pem", "-inkey", "server.key",
                    "-out", "server.p12", "-passout", "env:STOREPASS"],
                   env=env, cwd=folder, check=True, timeout=30)
    subprocess.run(["keytool", "-importcert", "-noprompt", "-alias", "testca", "-file", "ca.pem",
                    "-keystore", "trust.p12", "-storetype", "PKCS12", "-storepass:env", "STOREPASS"],
                   env=env, cwd=folder, check=True, timeout=30)
    return password


def test_hash(password):
    import bcrypt
    return bcrypt.hashpw(password.encode(), bcrypt.gensalt(rounds=4, prefix=b"2a")).decode()


def stop(proc):
    # Gleam can start a separate Erlang VM. Reap the entire private group.
    for sig in (signal.SIGTERM, signal.SIGKILL):
        try:
            os.killpg(proc.pid, sig)
        except ProcessLookupError:
            proc.wait(timeout=5)
            return
        try:
            proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            continue
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline:
            try:
                while os.waitpid(-proc.pid, os.WNOHANG)[0]:
                    pass
            except ChildProcessError:
                return
            time.sleep(0.05)
    raise RuntimeError(f"Process group {proc.pid} survived cleanup")


def start(stack, program, *args, **settings):
    command, cwd = program
    env = {k: v for k, v in os.environ.items() if not k.startswith("IRC_")}
    proc = stack.enter_context(subprocess.Popen(
        [*command, *args], env=dict(env, **settings), cwd=cwd, start_new_session=True,
        text=True, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT))
    stack.callback(stop, proc)
    output = queue.Queue()

    def read():
        for line in proc.stdout:
            output.put(line.rstrip())
        output.put(None)

    threading.Thread(target=read, daemon=True).start()

    def listen(marker):
        deadline = time.monotonic() + 45
        recent = []
        while time.monotonic() < deadline:
            try:
                line = output.get(timeout=max(0, deadline - time.monotonic()))
            except queue.Empty:
                break
            if line is None:
                break
            recent.append(line)
            if marker in line:
                port, *labels = line.rsplit(marker, 1)[1].split()
                if not 0 < int(port) < 65536:
                    raise ValueError(f"Invalid port {port}")
                return port, labels
        raise AssertionError(f"Missing listener {marker!r} from {command}: {recent[-10:]}")

    return listen


class Peer:
    def __init__(self, stack, ctx, port, password, device="", reject=False):
        raw = stack.enter_context(socket.create_connection((HOST, int(port)), timeout=12))
        self.peer = stack.enter_context(ctx.wrap_socket(raw, server_hostname=HOST))
        self.reader = stack.enter_context(self.peer.makefile("rb"))
        nick, user = ("frontend", "device-" + device) if device else ("writer", "writer")
        self.send(f"PASS {password}", f"NICK {nick}", f"USER {user} 0 * Test")
        if reject:
            seen = self.until("ERROR")
            assert " 001 " not in seen and " PRIVMSG " not in seen, seen
        else:
            self.until(" 001 alice " if device else " 001 writer ")

    def send(self, *lines):
        self.peer.sendall(("\r\n".join(lines) + "\r\n").encode())

    def until(self, *tokens):
        seen = ""
        for _ in range(150):
            try:
                line = self.reader.readline(8192).decode()
            except TimeoutError:
                raise AssertionError(("timeout", tokens, seen)) from None
            assert line, ("unexpected EOF", tokens, seen)
            if line.startswith("PING "):
                self.send("PONG " + line[5:].strip())
            seen += line
            if any(text in line for text in tokens):
                return seen
        raise AssertionError(("missing", tokens, seen))

    def join(self):
        # A listener can accept clients before upstream registration finishes.
        for _ in range(100):
            self.send("JOIN #test")
            if " JOIN #test" in self.until(" JOIN #test", "offline"):
                return
            time.sleep(0.05)
        raise AssertionError("upstream stayed offline")

    def check(self, *expected):
        self.send("PING sync")
        seen = self.until("PONG sync")
        messages = [line.split()[-1].lstrip(":") for line in seen.splitlines() if " PRIVMSG " in line]
        assert messages == list(expected), (expected, seen)

    def detach(self):
        self.send("QUIT")
        while self.reader.readline():
            pass


class Scenario:
    def __init__(self, folder, programs, server, bouncer):
        self.folder, self.programs = folder, programs
        self.server, self.bouncer = server, bouncer
        self.ca, self.cert, self.key = certificates(folder)
        if "clojure" in (server, bouncer):
            self.storepass = jvm_stores(folder)
        self.tls = dict(IRC_TLS_CERT=str(self.cert), IRC_TLS_KEY=str(self.key))
        self.ctx = ssl.create_default_context(cafile=str(self.ca))
        self.ctx.verify_flags |= ssl.VERIFY_X509_STRICT
        self.remote = {name: secrets.token_hex(12) for name in NETWORKS}
        self.local = {name: secrets.token_hex(12) for name in NETWORKS}
        self.guest = secrets.token_hex(12)
        self.ports, self.writers = {}, {}

    def configured(self, stack, role, name, text):
        lang = self.server if role == "server" else self.bouncer
        config = self.folder / f"{role}-{name}.toml"
        config.write_text(text)
        if lang == "clojure":
            listen = start(stack, self.programs[lang, role], config)
            return listen(f"listening on {HOST}:")[0]
        flag = "--config" if lang == "blood" else "-config"
        listen = start(stack, self.programs[lang, role], flag, config)
        return listen("TLSLISTEN " if lang == "blood" else f"listening addr={HOST}:")[0]

    def upstream(self, stack, name):
        program = self.programs[self.server, "server"]
        password = self.remote[name]
        if self.server == "clojure":
            return self.configured(stack, "server", name, f'''[server]
name="irc.example.test"
network="{name}"
bind="{HOST}"
port=0
password_hash="{test_hash(password)}"
[server.tls]
key_store={json.dumps(str(self.folder / "server.p12"))}
key_password="{self.storepass}"
''')
        if self.server == "roc":
            listen = start(stack, program, "0", IRC_PASSWORD=password, **self.tls)
            return listen("LISTEN ")[0]
        if self.server == "gleam":
            config = self.folder / f"{name}.toml"
            config.write_text('name="irc.example.test"\nport=0\npassword_env="IRC_SECRET"\n')
            listen = start(stack, program, IRC_CONFIG=str(config), IRC_SECRET=password, **self.tls)
            return listen(f"IRC TLS listener started on {HOST}:")[0]
        return self.configured(stack, "server", name, f'''[server]
name="irc.example.test"
network="{name}"
listen=""
tls_listen="{HOST}:0"
tls_cert_file="{self.cert}"
tls_key_file="{self.key}"
password="{password}"
''')

    def proxy(self, stack):
        program = self.programs[self.bouncer, "bouncer"]
        if self.bouncer == "clojure":
            cfg = f'''[bouncer]
bind="{HOST}"
port=0
history_limit=50
state_file={json.dumps(str(self.folder / "history.edn"))}
[bouncer.tls]
key_store={json.dumps(str(self.folder / "server.p12"))}
key_password="{self.storepass}"
[bouncer.users.guest]
password_hash="{test_hash(self.guest)}"
'''
            for name in NETWORKS:
                cfg += f'''
[bouncer.users.guest.networks.{name}]
host="{HOST}"
port={self.ports[name]}
nick="alice"
user="alice"
password="{self.remote[name]}"
auto_connect=true
[bouncer.users.guest.networks.{name}.tls]
trust_store={json.dumps(str(self.folder / "trust.p12"))}
trust_password="{self.storepass}"
'''
            port = self.configured(stack, "bouncer", "shared", cfg)
            return dict.fromkeys(NETWORKS, port), {n: f"guest/{n}:{self.guest}" for n in NETWORKS}
        if self.bouncer == "roc":
            cfg = "\n".join(f"{n.upper()} 0 {HOST} {self.ports[n]} alice" for n in NETWORKS)
            env = dict(IRC_BOUNCER_CONFIG=cfg, IRC_UPSTREAM_TLS="true",
                       IRC_UPSTREAM_CA_FILE=str(self.ca), **self.tls)
            for name in NETWORKS:
                prefix = "IRC_" + name.upper()
                env[prefix + "_PASSWORD"] = self.local[name]
                env[prefix + "_UPSTREAM_PASSWORD"] = self.remote[name]
                env[prefix + "_HISTORY_FILE"] = str(self.folder / (name + ".history"))
            listen = start(stack, program, "--networks", **env)
            ports = {}
            for _ in NETWORKS:
                port, (label,) = listen("LISTEN ")
                ports[label.lower()] = port
            return ports, self.local
        if self.bouncer == "gleam":
            cfg = self.folder / "networks.toml"
            env = dict(IRC_BOUNCER_CONFIG=str(cfg))
            groups = []
            for name in NETWORKS:
                env["LOCAL_" + name] = self.local[name]
                env["REMOTE_" + name] = self.remote[name]
                groups.append(f'''[[network]]
name="{name}"
password_env="LOCAL_{name}"
upstream_password_env="REMOTE_{name}"
listen_port=0
tls_cert="{self.cert}"
tls_key="{self.key}"
upstream_host="{HOST}"
upstream_port={self.ports[name]}
upstream_nick="alice"
upstream_ca_file="{self.ca}"
history_limit=50
state_file="{self.folder}/{name}.db"
''')
            cfg.write_text("\n".join(groups))
            listen = start(stack, program, **env)
            ports = {n: listen(f"IRC TLS bouncer [{n}] started on {HOST}:")[0] for n in NETWORKS}
            return ports, self.local

        # Go and Blood select the network in PASS on a shared TLS port.
        cfg = f'''[bouncer]
listen=""
tls_listen="{HOST}:0"
tls_cert="{self.cert}"
tls_key="{self.key}"

[[bouncer.user]]
name="guest"
password="{self.guest}"
'''
        trust = 'server_name="localhost"\nca_file' if self.bouncer == "blood" else "tls_ca_file"
        for name in NETWORKS:
            cfg += f'''
[[bouncer.network]]
name="{name}"
nick="alice"
user="alice"
server="{HOST}:{self.ports[name]}"
password="{self.remote[name]}"
tls=true
{trust}="{self.ca}"
auto_connect=true
'''
        cfg += f'''
[bouncer.history]
backend="sqlite"
dsn="{self.folder}/history.db"
limit=50
'''
        port = self.configured(stack, "bouncer", "shared", cfg)
        return dict.fromkeys(NETWORKS, port), {n: f"guest/{n}:{self.guest}" for n in NETWORKS}

    @contextmanager
    def connected(self):
        with ExitStack() as stack:
            ports, logins = self.proxy(stack)

            def attach(name, device, reject=False, wrong=False):
                password = logins[name] + ("wrong" if wrong else "")
                return Peer(stack, self.ctx, ports[name], password, device, reject=reject)

            yield attach, {name: attach(name, DESK) for name in NETWORKS}

    def dispatch(self, desks, suffix):
        def send(name):
            body = f"{name}-{suffix}"
            self.writers[name].send(f"PRIVMSG alice :{body}")
            seen = desks[name].until(body)
            messages = [line for line in seen.splitlines() if " PRIVMSG " in line]
            assert len(messages) == 1 and messages[0].endswith(body), seen

        with ThreadPoolExecutor(max_workers=2) as pool:
            list(pool.map(send, NETWORKS))

    def check(self):
        with ExitStack() as stack:
            for name in NETWORKS:
                self.ports[name] = self.upstream(stack, name)
                writer = Peer(stack, self.ctx, self.ports[name], self.remote[name])
                writer.send("JOIN #test")
                writer.until(" 366 writer ")
                self.writers[name] = writer

            with self.connected() as (attach, desks):
                for name in NETWORKS:
                    desks[name].join()
                    self.writers[name].until(" JOIN #test")
                    desks[name].check()
                    attach(name, DESK, reject=True)
                    attach(name, "unregistered", reject=True, wrong=True)
                phones = {name: attach(name, PHONE) for name in NETWORKS}
                for phone in phones.values():
                    phone.check()
                    phone.detach()

                self.dispatch(desks, "one")
                first = attach("alpha", PHONE)
                first.check("alpha-one")
                self.dispatch(desks, "two")
                first.until("alpha-two")
                first.detach()
                first = attach("alpha", PHONE)
                first.check()
                first.detach()
                for desk in desks.values():
                    desk.check()

            # Wait for the old nick to be released on both servers before restart.
            for writer in self.writers.values():
                writer.until(" QUIT ")
            with self.connected() as (attach, desks):
                for name in NETWORKS:
                    self.writers[name].until(" JOIN #test")
                    desks[name].check()
                phones = {name: attach(name, PHONE) for name in NETWORKS}
                phones["alpha"].check()
                phones["beta"].check("beta-one", "beta-two")
                for phone in phones.values():
                    phone.detach()
                self.dispatch(desks, "three")
                for name in NETWORKS:
                    phone = attach(name, PHONE)
                    phone.check(name + "-three")
                    phone.detach()
                    again = attach(name, PHONE)
                    again.check()
                    again.detach()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("root", nargs="?", type=Path, default=Path(__file__).resolve().parents[2])
    parser.add_argument("--server", choices=LANGUAGES, help="restrict the upstream server")
    parser.add_argument("--bouncer", choices=LANGUAGES, help="restrict the bouncer")
    args = parser.parse_args()
    if not __debug__:
        parser.error("run without -O so test assertions are enabled")
    servers = [args.server] if args.server else LANGUAGES
    bouncers = [args.bouncer] if args.bouncer else LANGUAGES
    programs = commands(args.root.resolve(), servers, bouncers)
    if ctypes.CDLL(None).prctl(36, 1, 0, 0, 0) != 0:
        raise OSError("requires Linux child subreaping")
    for server in servers:
        for bouncer in bouncers:
            label = f"{server} servers, {bouncer} bouncer"
            print("START", label, flush=True)
            with tempfile.TemporaryDirectory(prefix="irc-device-") as directory:
                Scenario(Path(directory).resolve(), programs, server, bouncer).check()
            print("PASS ", label, flush=True)
    print(f"Passed {len(servers) * len(bouncers)} pairings")


if __name__ == "__main__":
    main()
