"""Run after make bins. Use ephemeral loopback ports and private test data."""
import os
import pathlib
import queue
import socket
import subprocess
import tempfile
import threading
import time
from contextlib import ExitStack

BIN = pathlib.Path(__file__).resolve().parents[1] / 'bin'


def unused_port():
    with socket.socket() as sock:
        sock.bind(('127.0.0.1', 0))
        return sock.getsockname()[1]


def launch(stack, exe, *args, password=''):
    p = stack.enter_context(subprocess.Popen(
        [BIN / exe, *args], env=dict(os.environ, IRC_PASSWORD=password),
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True))
    stack.callback(p.kill)
    return p


def daemon(stack, name, conf, port):
    proc = launch(stack, name, '-config', conf)
    for _ in range(150):
        assert proc.poll() is None, name + ' exited'
        try:
            with socket.create_connection(('127.0.0.1', port), 1):
                return proc
        except ConnectionRefusedError:
            time.sleep(.02)
    raise RuntimeError(name + ' did not listen')


class Chat:
    def __init__(self, stack, port, nick, password=''):
        self.proc = launch(stack, 'irc', '-server', f'127.0.0.1:{port}',
                           '-nick', nick, password=password)
        self.lines = queue.Queue()

        def read():
            for line in self.proc.stdout:
                self.lines.put(line.rstrip())
            self.lines.put(None)

        threading.Thread(target=read, daemon=True).start()

    def send(self, line):
        print(line, file=self.proc.stdin, flush=True)

    def wait(self, needle):
        seen = []
        end = time.monotonic() + 8
        while True:
            try:
                line = self.lines.get(timeout=max(0, end - time.monotonic()))
            except queue.Empty:
                line = None
            if line is None:
                raise AssertionError((needle, seen))
            seen.append(line)
            if needle in line:
                return

    def quit(self):
        self.send('/quit')
        assert self.proc.wait(timeout=4) == 0


def main():
    with ExitStack() as stack:
        tmp = pathlib.Path(stack.enter_context(tempfile.TemporaryDirectory()))
        port = unused_port()
        server = tmp / 'ircd.toml'
        server.write_text(f'[server]\nlisten="127.0.0.1:{port}"\npassword="server-pass"\n')
        daemon(stack, 'ircd', server, port)
        proxy = unused_port()
        config = tmp / 'ircb.toml'
        config.write_text(f'''[bouncer]
listen="127.0.0.1:{proxy}"
[[bouncer.user]]
name="guest"
password="local-only"
[[bouncer.network]]
name="local"
nick="alice"
password="server-pass"
server="127.0.0.1:{port}"
auto_connect=false
[bouncer.history]
backend="sqlite"
dsn="{(tmp / 'chat.sqlite').as_posix()}"
limit=12
''')
        bouncer = daemon(stack, 'ircb', config, proxy)
        denied = Chat(stack, proxy, 'guest', 'guest:wrong')
        denied.wait('Access denied')
        assert denied.proc.wait(timeout=4) != 0
        for password in ('', 'incorrect'):
            rejected = Chat(stack, port, 'reject', password)
            rejected.wait(' 464 ')
            assert rejected.proc.wait(timeout=4) != 0
        invalid = Chat(stack, port, '123', 'server-pass')
        invalid.wait(' 432 ')
        assert invalid.proc.wait(timeout=4) != 0
        bob = Chat(stack, port, 'bob', 'server-pass')
        bob.wait(' 001 bob ')
        bob.send('/join #chat')
        bob.wait(' JOIN #chat')
        password = 'guest/local:local-only'
        alice = Chat(stack, proxy, 'alice', password)
        alice.wait(' 001 alice ')
        alice.send('/join #chat')
        alice.wait(' JOIN #chat')
        alice.send('hello from alice')
        bob.wait('PRIVMSG #chat :hello from alice')
        alice.quit()
        bob.send('while detached')
        bob.send('/msg alice private message')
        bob.send('/nick robert')
        bob.wait(' NICK ')
        again = Chat(stack, proxy, 'alice', password)
        again.wait(' 001 alice ')
        again.wait(' JOIN #chat')
        again.wait('PRIVMSG #chat :while detached')
        again.wait('PRIVMSG alice :private message')
        again.send('/msg robert welcome back')
        bob.wait('PRIVMSG robert :welcome back')
        again.quit()
        bouncer.terminate()
        bouncer.wait(timeout=4)
        bob.wait(' QUIT ')
        config.write_text(config.read_text().replace('auto_connect=false',
                                                     'channels=["#chat"]'))
        daemon(stack, 'ircb', config, proxy)
        restored = Chat(stack, proxy, 'alice', password)
        restored.wait(' 001 alice ')
        # Direct and channel history can be interleaved with the JOIN reply.
        pending = {'PRIVMSG alice :private message', 'PRIVMSG #chat :while detached'}
        while pending:
            line = restored.lines.get(timeout=5)
            assert line is not None, pending
            pending = {key for key in pending if key not in line}
        restored.quit()
        bob.quit()
        print('IRC chat, authentication, detach, replay and restart passed')


if __name__ == '__main__':
    main()
