# Blood measurements

[Method and limits](../README.md) · [Raw samples](blood.tsv) · [Inventory](../../docs/ecosystem/blood.md)

Each ratio divides the libs median by the alternative median for this operation. Above 1 means libs took longer. For operations labelled `CLI` both times include process launch. Overlap compares the minimum-to-maximum sample ranges. It is descriptive and carries no significance test.

Of 67 medians, 55 were lower, 12 higher and 0 equal. These counts give every fixture one vote irrespective of cost or frequency.

The [second run](../repeat/blood.tsv) rebuilt the suite and repeated all fixtures. On both runs, 55 medians were lower and 11 were higher. Only the last column uses the second run.

## [data](../../docs/ecosystem/blood.md#data)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 01 | JSON, `core` and `codec` | JSON decode and compact encode | Python json | 1.676 µs | 4.258 µs | 0.394× | no | 0.415× |
| 02 | JSONC | JSON with block comment and trailing comma to JSON | json5 + json | 736.1 ns | 250.164 µs | 0.00294× | no | 0.00486× |
| 03 | TOML | TOML to JSON | tomllib + json | 2.701 µs | 11.084 µs | 0.244× | no | 0.0989× |
| 04 | YAML | YAML to JSON | ruamel.yaml safe + json | 3.804 µs | 100.769 µs | 0.0377× | no | 0.029× |
| 05 | XML and `xml_go` | XML round trip | ElementTree | 2.131 µs | 11.586 µs | 0.184× | no | 0.259× |
| 06 | Base64 | Base64 encode 3072 ASCII bytes | Python base64 | 329.4 ns | 4.249 µs | 0.0775× | no | 0.0609× |
| 07 | `pointer` and `path` | Decode object and resolve JSON Pointer | json + jsonpointer | 762.3 ns | 4.194 µs | 0.182× | no | 0.149× |
| 08 | `traversal`, `walk` and `transform` | Decode JSON and count tree nodes | Python json + recursive walk | 1.510 µs | 2.536 µs | 0.596× | no | 0.602× |
| 09 | Compiled `query` selectors | Decode object and select first item | json + JMESPath search | 1.199 µs | 7.255 µs | 0.165× | no | 0.182× |
| 10 | `schema_example` | Build string example from explicit schema example | Python json + example selection | 989.8 ns | 2.686 µs | 0.369× | no | 0.564× |
| 11 | `pretty` and `json_prettifier` | Decode and print one-leaf JSON tree | Python json + tree formatting | 732.0 ns | 5.258 µs | 0.139× | no | 0.234× |
| 12 | `highlight`, `terminal_color` and JSON, TOML, YAML, XML highlighters | Tokenise JSON and reconstruct source | Pygments JsonLexer | 1.280 µs | 8.178 µs | 0.157× | no | 0.0969× |

## [data/anonymize](../../docs/ecosystem/blood.md#dataanonymize)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 13 | `anonymize` identifier masking | Decode and mask one ID, verify changed | json + secrets.token_hex | 7.112 µs | 1.888 µs | 3.77× | no | 3.03× |

## [data/barcode](../../docs/ecosystem/blood.md#databarcode)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 14 | Barcode reading | QR encode then read back text | zxing-cpp Python | 727.326 µs | 238.446 µs | 3.05× | no | 1.79× |
| 15 | Barcode writing | QR render, verify minimum image size | zxing-cpp Python | 91.972 µs | 213.465 µs | 0.431× | yes | 0.367× |

## [media](../../docs/ecosystem/blood.md#media)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 16 | `info`, `frame` and image previews | CLI PNG to 256x192 RGB24 | FFmpeg | 157.614 ms | 68.034 ms | 2.32× | no | 2.22× |
| 17 | Video frames | CLI FFV1 Matroska to 256x192 RGB24 | FFmpeg | 160.599 ms | 84.632 ms | 1.9× | yes | 2.42× |
| 18 | `audio` previews | CLI one second stereo WAV to PCM16 | FFmpeg | 173.584 ms | 85.692 ms | 2.03× | yes | 2.03× |
| 19 | `entries` and `read` | CLI read only ZIP member (144 KiB) | bsdtar | 4.355 ms | 3.215 ms | 1.35× | yes | 1.28× |
| 20 | Raw compressed streams | CLI decompress gzip (144 KiB) | gzip -dc | 3.989 ms | 1.523 ms | 2.62× | no | 2.33× |

## [sql](../../docs/ecosystem/blood.md#sql)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 21 | `typed_sql.scan` | Bind one integer column | Python dict + int | 52.1 ns | 523.5 ns | 0.0995× | no | 0.125× |
| 22 | `typed_sql.query` | In-memory SQLite fetch one integer | sqlite3 | 4.594 µs | 970.0 ns | 4.74× | no | 4.05× |
| 23 | Transactions | SQLite transaction, read one integer and commit | sqlite3 | 10.127 µs | 3.112 µs | 3.25× | no | 4.04× |

## [functionalish](../../docs/ecosystem/blood.md#functionalish)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 24 | `option`, `result` and `pipe` | Combine two present integers | Python pair + sum | 24.3 ns | 207.4 ns | 0.117× | no | 0.157× |
| 25 | `validation` | Accumulate two validation failures | Python list comprehension | 85.4 ns | 381.6 ns | 0.224× | no | 0.222× |
| 26 | `list`, `vec` and `set` | Prefix sums of four integers to JSON | itertools.accumulate | 70.3 ns | 2.714 µs | 0.0259× | no | 0.0234× |
| 27 | `kv` and `kv.lazy` | Project keys preserving duplicates | Python itemgetter | 71.6 ns | 507.0 ns | 0.141× | no | 0.175× |
| 28 | `seq` adapters and terminals | First eight integers of lazy range to JSON | itertools.islice | 107.7 ns | 2.700 µs | 0.0399× | no | 0.0273× |
| 29 | `pseq` | Two-worker double eight integers to JSON | ThreadPoolExecutor | 3.016 µs | 280.067 µs | 0.0108× | no | 0.0179× |
| 30 | `taskseq` | Collect eight successive values without errors | Python range + list | 224.5 ns | 2.195 µs | 0.102× | no | 0.113× |

## [api-docs](../../docs/ecosystem/blood.md#api-docs)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 31 | `api_docs.scalar`, `json` and `escape` | Scalar HTML, escaped title and spec URL | Jinja2 Scalar template | 3.939 µs | 9.315 µs | 0.423× | no | 0.5× |
| 32 | `api_docs.swagger` and asset serving | Swagger HTML, escaped title and spec URL | Jinja2 Swagger template | 5.867 µs | 8.770 µs | 0.669× | yes | 0.432× |
| 33 | Schemas, references and OpenAPI 3.1 | Encode string schema with description | Python json | 580.0 ns | 2.008 µs | 0.289× | no | 0.207× |
| 34 | Typed router, parameter binding and tasks example | Bind string query parameter from JSON | Python json | 496.9 ns | 927.0 ns | 0.536× | yes | 0.641× |

## [tui](../../docs/ecosystem/blood.md#tui)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 35 | `keys`, `mouse` and `clicks` | Decode two arrow keys | prompt_toolkit VT100 | 151.6 ns | 5.364 µs | 0.0283× | no | 0.0269× |
| 36 | `editor`, `text` and `style` | Insert text and filter ASCII controls | Python re.sub | 268.0 ns | 656.1 ns | 0.408× | no | 0.466× |
| 37 | `screen`, `table`, `demo` and `tui_demo` | Clip two printable rows to four cells | Python str slices | 88.1 ns | 432.7 ns | 0.204× | no | 0.197× |

## [protocols/http](../../docs/ecosystem/blood.md#protocolshttp)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 38 | `http_helpers.form` and `links` | Encode two form fields | urllib.parse.urlencode | 300.9 ns | 2.703 µs | 0.111× | no | 0.0786× |
| 39 | `retry` | Parse and cap Retry-After in milliseconds | urllib3 Retry | 48.2 ns | 1.074 µs | 0.0448× | no | 0.0436× |
| 40 | OpenAPI `parameters` | Repeated tag cookie encoding | urllib.parse.urlencode doseq | 310.9 ns | 2.234 µs | 0.139× | no | 0.136× |

## [protocols/mail](../../docs/ecosystem/blood.md#protocolsmail)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 41 | SMTP, `wire` and `dots` | Parse multiline SMTP reply code | smtplib.SMTP.getreply | 111.9 ns | 1.869 µs | 0.0599× | no | 0.0762× |
| 42 | POP3 | Parse positive POP3 status text | poplib.POP3 | 58.9 ns | 878.1 ns | 0.0671× | no | 0.13× |
| 43 | Message headers and MIME | Parse mail and count headers | email.parser.BytesParser | 402.0 ns | 154.111 µs | 0.00261× | no | 0.0275× |

## [protocols/ftp](../../docs/ecosystem/blood.md#protocolsftp)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 44 | Commands, replies, `ascii`, addresses and `passive` | Parse FTP multiline reply code | ftplib.FTP.getresp | 117.0 ns | 1.717 µs | 0.0681× | no | 0.0685× |
| 45 | `client` and `io` | Extract quoted FTP working directory | ftplib.parse257 | 41.7 ns | 753.3 ns | 0.0554× | no | 0.0461× |
| 46 | FTPS | Loopback verified FTP AUTH TLS and login | pyftpdlib + OpenSSL | 48.272 ms | 5.747 ms | 8.4× | no | 17.1× |
| 47 | Server, authentication, supervision and `ftpd` | Loopback FTP login and NOOP | pyftpdlib | 845.922 µs | 634.046 µs | 1.33× | yes | 0.403× |
| 48 | `fs` and `store` | Resolve relative virtual FTP path | posixpath | 158.2 ns | 506.0 ns | 0.313× | no | 0.325× |

## [protocols/sftp](../../docs/ecosystem/blood.md#protocolssftp)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 49 | Packets, attributes, requests and responses | Frame SFTP payload then Base64 | Python struct + base64 | 84.6 ns | 448.7 ns | 0.189× | no | 0.151× |
| 50 | Client, server and stream handling | Accept SFTP v3 and prepare first STAT payload | Paramiko Message | 275.6 ns | 1.583 µs | 0.174× | no | 0.0616× |
| 51 | Filesystem backends and `sftp_stdio` client and server | Confine path and drop dot segments | Python segment validation | 91.1 ns | 1.205 µs | 0.0756× | no | 0.0559× |

## [protocols/torrent](../../docs/ecosystem/blood.md#protocolstorrent)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 52 | `bencode` and `metainfo` | Bencode round trip | libtorrent | 475.5 ns | 5.127 µs | 0.0927× | no | 0.0505× |
| 53 | HTTP `tracker` | Decode tracker interval from empty peer list | libtorrent bdecode | 274.1 ns | 1.475 µs | 0.186× | no | 0.104× |
| 54 | `peer`, `wire` and `bitfield` | Count piece availability bits in 256 bytes | Python int.bit_count | 175.5 ns | 465.5 ns | 0.377× | no | 0.359× |
| 55 | `piece` and `download` | Verify one three-byte piece | hashlib SHA-1 | 144.5 ns | 533.2 ns | 0.271× | no | 0.253× |
| 56 | `torrent.cli` output | Validate single output path component | Python segment validation | 216.8 ns | 409.9 ns | 0.529× | no | 0.436× |

## [protocols/irc](../../docs/ecosystem/blood.md#protocolsirc)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 57 | Messages, `tags`, `modes` and framing | Parse and format IRC PRIVMSG | irctokens | 589.5 ns | 2.141 µs | 0.275× | no | 0.128× |
| 58 | `client` and interactive CLI | Build NICK and USER lines | irctokens | 1.083 µs | 1.580 µs | 0.686× | yes | 0.512× |
| 59 | `transport` and TLS fixtures | Split and parse CRLF IRC frame | irctokens StatefulDecoder | 432.0 ns | 3.533 µs | 0.122× | no | 0.0659× |
| 60 | `sasl`, `config` and `settings` | Encode SASL PLAIN payload | Python base64 | 124.2 ns | 344.8 ns | 0.36× | no | 0.277× |
| 61 | `server`, `room`, `network` and `ircd` | Parse USER and capture username | irctokens | 625.8 ns | 1.408 µs | 0.445× | no | 0.286× |
| 62 | `bouncer`, `sessions` and multi-network proxy | Initialise proxy state and build upstream registration lines | irctokens + deque | 1.211 µs | 2.109 µs | 0.575× | no | 0.967× |
| 63 | `history`, file store and SQLite archive | Parse PRIVMSG and select latest 5 of 32 | irctokens + list | 2.710 µs | 1.836 µs | 1.48× | no | 2.02× |
| 64 | CTCP and DCC | Decode CTCP ACTION arguments | Python re | 67.8 ns | 439.9 ns | 0.154× | no | 0.216× |
| 65 | XDCC bot and `ircx` | Format XDCC pack request | Python int + format | 24.1 ns | 171.8 ns | 0.14× | no | 0.106× |

## [git](../../docs/ecosystem/blood.md#git)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 66 | Bare repositories, commits and branches | CLI create a local branch at HEAD | git branch | 1.570 ms | 1.717 ms | 0.914× | yes | 0.744× |

## [git/cli](../../docs/ecosystem/blood.md#gitcli)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 67 | Local Git commands | CLI print a 64 KiB binary blob | git show | 1.589 ms | 1.646 ms | 0.966× | yes | 0.834× |
