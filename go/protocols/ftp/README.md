# go-ftp

[![Go Reference](https://pkg.go.dev/badge/github.com/natalie-o-perret/libs/go/protocols/ftp.svg)](https://pkg.go.dev/github.com/natalie-o-perret/libs/go/protocols/ftp)

A focused, embeddable FTP + FTPS library and server in pure Go.

> RFC 959 control channel, RFC 4217 explicit FTPS, implicit FTPS,
> RFC 2389 FEAT, RFC 2428 EPSV/EPRT, RFC 2640 UTF-8, RFC 3659 SIZE/MDTM/MLSx.
> No CGo. No reflection. Cleanly composable.

[Ecosystem comparison](../../../docs/ecosystem/go.md#protocolsftp)

## Packages

| Package | Import path | Purpose |
| --- | --- | --- |
| `ftp` | `.../protocols/ftp/ftp` | Wire protocol: reply codes, command parsing |
| `client` | `.../protocols/ftp/client` | FTP control-channel client |
| `client/ftps` | `.../protocols/ftp/client/ftps` | Explicit and implicit FTPS client |
| `server` | `.../protocols/ftp/server` | FTP server |
| `server/auth` | `.../protocols/ftp/server/auth` | Authenticator backends |
| `server/fs` | `.../protocols/ftp/server/fs` | Filesystem backends |
| `config` | `.../protocols/ftp/config` | TOML config loader |
| `internal/*` | `.../protocols/ftp/internal/*` | Shared internals |

## Quick start

### Library

The plaintext example connects to the loopback server below. Set `FTP_PASSWORD` in both terminals.

```go
package main

import (
    "errors"
    "io"
    "log"
    "os"

    "github.com/natalie-o-perret/libs/go/protocols/ftp/client"
)

func main() {
    c, err := client.New(client.Config{
        Addr: "127.0.0.1:2121",
    })
    if err != nil {
        log.Fatal(err)
    }
    defer c.Close()

    if err := c.Login("alice", os.Getenv("FTP_PASSWORD"), ""); err != nil {
        log.Fatal(err)
    }

    if err := c.Type("I"); err != nil {
        log.Fatal(err)
    }
    rc, done, err := c.Retr("pub/readme.txt")
    if err != nil {
        log.Fatal(err)
    }
    _, readErr := io.Copy(os.Stdout, rc)
    closeErr := rc.Close()
    _, finishErr := done()
    if err := errors.Join(readErr, closeErr, finishErr); err != nil {
        log.Fatal(err)
    }
}
```

Use explicit FTPS for a remote server that supports AUTH TLS.

```go
package main

import (
    "github.com/natalie-o-perret/libs/go/protocols/ftp/client"
    "github.com/natalie-o-perret/libs/go/protocols/ftp/client/ftps"
    "log"
    "os"
)

func main() {
    c, err := ftps.Connect(ftps.Config{
        Config: client.Config{
            Addr: "ftp.example.com:21", User: "alice", Password: os.Getenv("FTP_PASSWORD"),
            TLSConfig: ftps.DefaultTLSConfig("ftp.example.com"),
        },
        Explicit:           true,
        ProtectDataChannel: true,
    })
    if err != nil {
        log.Fatal(err)
    }
    defer c.Close()
}
```

### Server

```go
package main

import (
    "log"
    "os"

    "github.com/natalie-o-perret/libs/go/protocols/ftp/server"
    "github.com/natalie-o-perret/libs/go/protocols/ftp/server/auth"
    "github.com/natalie-o-perret/libs/go/protocols/ftp/server/fs"
)

func main() {
    users := auth.NewStatic()
    password := os.Getenv("FTP_PASSWORD")
    if password == "" {
        log.Fatal("set FTP_PASSWORD")
    }
    users.Add("alice", password)
    srv, err := server.New(server.Config{
        Name:          "my-ftp",
        Listen:        "127.0.0.1:2121",
        Authenticator: users,
        Filesystem:    fs.NewOS("/srv/ftp"),
    })
    if err != nil {
        log.Fatal(err)
    }
    log.Fatal(srv.ListenAndServe())
}
```

Set `server.Config.TLS` to a TLS configuration with a certificate for implicit FTPS
on `ListenAndServe`. Set `ExplicitTLS: true` as well to require AUTH TLS before login.
When supplying your own listener to `Serve`, wrap it in `tls.NewListener` for implicit
FTPS. The data connection uses TLS after a successful PROT P.

## CLI

```sh
go build ./cmd/ftpd
./ftpd -config config/ftpd.example.toml
```

## Licence

MIT.
