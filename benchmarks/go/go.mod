module github.com/natalie-o-perret/libs/benchmarks/go

go 1.27

replace github.com/natalie-o-perret/libs/go/api-docs => ../../go/api-docs

require (
	github.com/BurntSushi/toml v1.6.0
	github.com/anacrolix/torrent v1.61.0
	github.com/benbjohnson/immutable v0.4.3
	github.com/bits-and-blooms/bitset v1.30.3
	github.com/deckarep/golang-set/v2 v2.9.0
	github.com/emersion/go-sasl v0.0.0-20241020182733-b788ff22d5a6
	github.com/ergochat/irc-go v0.7.0
	github.com/jedib0t/go-pretty/v6 v6.10.0
	github.com/jlaffaye/ftp v0.2.0
	github.com/jmoiron/sqlx v1.4.0
	github.com/makiuchi-d/gozxing v0.1.1
	github.com/natalie-o-perret/libs/go/api-docs v0.0.0
	github.com/natalie-o-perret/libs/go/data v0.0.0
	github.com/natalie-o-perret/libs/go/functionalish v1.10.0
	github.com/natalie-o-perret/libs/go/protocols/ftp v0.0.0
	github.com/natalie-o-perret/libs/go/protocols/irc v0.0.0
	github.com/natalie-o-perret/libs/go/protocols/sftp v0.0.0
	github.com/natalie-o-perret/libs/go/protocols/torrent v0.0.0
	github.com/natalie-o-perret/libs/go/sql v0.0.0
	github.com/pelletier/go-toml/v2 v2.4.3
	github.com/pkg/sftp v1.13.10
	github.com/samber/lo v1.53.0
	github.com/samber/mo v1.17.0
	go.yaml.in/yaml/v3 v3.0.6
	golang.org/x/crypto v0.62.0
	modernc.org/sqlite v1.64.0
)

require (
	github.com/KyleBanks/depth v1.2.1 // indirect
	github.com/PuerkitoBio/purell v1.1.1 // indirect
	github.com/PuerkitoBio/urlesc v0.0.0-20170810143723-de5bf2ad4578 // indirect
	github.com/anacrolix/dht/v2 v2.23.0 // indirect
	github.com/anacrolix/generics v0.1.1-0.20251125230353-15d98d46693b // indirect
	github.com/anacrolix/missinggo v1.3.0 // indirect
	github.com/anacrolix/missinggo/v2 v2.10.0 // indirect
	github.com/anacrolix/multiless v0.4.0 // indirect
	github.com/bradfitz/iter v0.0.0-20191230175014-e8f45d346db8 // indirect
	github.com/clipperhouse/uax29/v2 v2.2.0 // indirect
	github.com/cpuguy83/go-md2man/v2 v2.0.0-20190314233015-f79a8a8ca69d // indirect
	github.com/dustin/go-humanize v1.1.0 // indirect
	github.com/go-openapi/jsonpointer v0.19.5 // indirect
	github.com/go-openapi/jsonreference v0.19.6 // indirect
	github.com/go-openapi/spec v0.20.4 // indirect
	github.com/go-openapi/swag v0.19.15 // indirect
	github.com/google/uuid v1.6.0 // indirect
	github.com/hashicorp/errwrap v1.0.0 // indirect
	github.com/hashicorp/go-multierror v1.1.1 // indirect
	github.com/huandu/xstrings v1.3.2 // indirect
	github.com/josharian/intern v1.0.0 // indirect
	github.com/klauspost/cpuid/v2 v2.2.3 // indirect
	github.com/kr/fs v0.1.0 // indirect
	github.com/mailru/easyjson v0.7.6 // indirect
	github.com/mattn/go-isatty v0.0.24 // indirect
	github.com/mattn/go-runewidth v0.0.25 // indirect
	github.com/minio/sha256-simd v1.0.0 // indirect
	github.com/mr-tron/base58 v1.2.0 // indirect
	github.com/multiformats/go-multihash v0.2.3 // indirect
	github.com/multiformats/go-varint v0.0.6 // indirect
	github.com/ncruces/go-strftime v1.1.0 // indirect
	github.com/pkg/errors v0.9.1 // indirect
	github.com/remyoudompheng/bigfft v0.0.0-20230129092748-24d4a6f8daec // indirect
	github.com/rivo/uniseg v0.4.7 // indirect
	github.com/russross/blackfriday/v2 v2.0.1 // indirect
	github.com/shurcooL/sanitized_anchor_name v1.0.0 // indirect
	github.com/spaolacci/murmur3 v1.1.0 // indirect
	github.com/swaggo/swag v1.16.6 // indirect
	github.com/urfave/cli/v2 v2.3.0 // indirect
	go.mongodb.org/mongo-driver v1.17.4 // indirect
	golang.org/x/exp v0.0.0-20251113190631-e25ba8c21ef6 // indirect
	golang.org/x/mod v0.44.0 // indirect
	golang.org/x/net v0.65.0 // indirect
	golang.org/x/sync v0.25.0 // indirect
	golang.org/x/sys v0.51.0 // indirect
	golang.org/x/text v0.45.0 // indirect
	golang.org/x/tools v0.54.0 // indirect
	golang.org/x/xerrors v0.0.0-20220609144429-65e65417b02f // indirect
	gopkg.in/yaml.v2 v2.4.0 // indirect
	lukechampine.com/blake3 v1.1.6 // indirect
	modernc.org/libc v1.80.1 // indirect
	modernc.org/mathutil v1.7.1 // indirect
	modernc.org/memory v1.12.1 // indirect
	sigs.k8s.io/yaml v1.3.0 // indirect
)

replace github.com/natalie-o-perret/libs/go/data => ../../go/data

replace github.com/natalie-o-perret/libs/go/functionalish => ../../go/functionalish

replace github.com/natalie-o-perret/libs/go/sql => ../../go/sql

replace github.com/natalie-o-perret/libs/go/protocols/ftp => ../../go/protocols/ftp

replace github.com/natalie-o-perret/libs/go/protocols/irc => ../../go/protocols/irc

replace github.com/natalie-o-perret/libs/go/protocols/sftp => ../../go/protocols/sftp

replace github.com/natalie-o-perret/libs/go/protocols/torrent => ../../go/protocols/torrent

tool (
	github.com/natalie-o-perret/libs/go/api-docs/cmd/goapi-gen
	github.com/natalie-o-perret/libs/go/protocols/irc/cmd/ircb
	github.com/natalie-o-perret/libs/go/protocols/sftp/cmd/sftpd
	github.com/swaggo/swag/cmd/swag
)
