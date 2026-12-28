# go-sftp

[![Go Reference](https://pkg.go.dev/badge/github.com/natalie-o-perret/libs/go/protocols/sftp.svg)](https://pkg.go.dev/github.com/natalie-o-perret/libs/go/protocols/sftp)

An embeddable [SFTP version 3](https://www.ietf.org/archive/id/draft-ietf-secsh-filexfer-02.txt)
client and server for Go. The `sftp` package handles wire messages, `client`
provides file operations and `server` accepts a filesystem backend.

[Ecosystem comparison](../../../docs/ecosystem/go.md#protocolssftp)

## Library client

Provide an SSH username, a configured authentication method and a known_hosts
file with an independently verified entry for the address. The example uses
`host:port` and waits for the server to accept the SFTP subsystem.

```go
package example

import (
    "context"
    "errors"
    "time"

    "github.com/natalie-o-perret/libs/go/protocols/sftp/client"
    "golang.org/x/crypto/ssh"
    "golang.org/x/crypto/ssh/knownhosts"
)

func List(ctx context.Context, address, user, hosts string, auth ssh.AuthMethod) ([]client.DirEntry, error) {
    verify, err := knownhosts.New(hosts)
    if err != nil {
        return nil, err
    }
    conn, err := ssh.Dial("tcp", address, &ssh.ClientConfig{
        User: user, Auth: []ssh.AuthMethod{auth}, HostKeyCallback: verify,
        Timeout: 10 * time.Second,
    })
    if err != nil {
        return nil, err
    }
    defer conn.Close()
    ch, requests, err := conn.OpenChannel("session", nil)
    if err != nil {
        return nil, err
    }
    go ssh.DiscardRequests(requests)
    ok, err := ch.SendRequest("subsystem", true, ssh.Marshal(struct{ Name string }{"sftp"}))
    if err != nil {
        return nil, err
    }
    if !ok {
        return nil, errors.New("SFTP subsystem rejected")
    }
    c, err := client.New(ch)
    if err != nil {
        return nil, err
    }
    defer c.Close()
    return c.ReadDir(ctx, "/")
}
```

## Embedding the server

Pass an authenticated SSH channel to `server.New(osfs.New(root)).Serve(ch)`
after accepting the `sftp` subsystem request. The import paths are
`github.com/natalie-o-perret/libs/go/protocols/sftp/server` and
`github.com/natalie-o-perret/libs/go/protocols/sftp/server/backend/osfs`.

The OS backend resolves paths through Go's `os.Root`. Use a dedicated directory
controlled by the server owner. Keep private keys, credentials, special files
and unrelated mounts outside it. RMDIR removes empty directories only.
The backend reports modification time. When only one timestamp is known,
the v3 encoder uses it for both access and modification times.

## CLI

The server requires an existing root, an unencrypted SSH host key and both
`SFTP_USER` and `SFTP_PASSWORD` in its environment. Provision the password
through your secret manager. The default listener is `127.0.0.1:2022`.

`SFTP_PASSWORD` must be 1 to 72 bytes long. A UTF-8 character can take several
bytes. The server hashes the password once with bcrypt at startup and rejects
longer passwords at both startup and login without truncating them.

```sh
mkdir -p files
ssh-keygen -t ed25519 -N '' -f hostkey
go build ./cmd/sftpd
SFTP_USER=alice ./sftpd -root ./files -hostkey ./hostkey
```

Use `ssh-keygen -lf hostkey.pub` to check the fingerprint before connecting
from another terminal with `sftp -P 2022 alice@127.0.0.1`.

## Tests

Run `go test -race ./...`. The interoperability test starts OpenSSH's
`sftp-server` directly over pipes in read-only mode. Set `SFTP_SERVER` to its
path if installed outside `/usr/lib/openssh`. This check skips if the default
binary is absent. A separate local SSH test exercises authentication and
subsystem negotiation.

## Licence

MIT.
