# Roc measurements

[Method and limits](../README.md) · [Raw samples](roc.tsv) · [Inventory](../../docs/ecosystem/roc.md)

Each ratio divides the libs median by the alternative median for this operation. Above 1 means libs took longer. For operations labelled `CLI` both times include process launch. Overlap compares the minimum-to-maximum sample ranges. It is descriptive and carries no significance test.

Of 61 medians, 50 were lower, 11 higher and 0 equal. These counts give every fixture one vote irrespective of cost or frequency.

The [second run](../repeat/roc.tsv) rebuilt the suite and repeated all fixtures. On both runs, 49 medians were lower and 10 were higher. Only the last column uses the second run.

## [api-docs](../../docs/ecosystem/roc.md#api-docs)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 01 | `ApiDocs.scalar_page` | Scalar HTML, escaped title and spec URL | Jinja2 Scalar template | 2.758 µs | 20.788 µs | 0.133× | no | 0.316× |
| 02 | `ApiDocs.swagger_page` | Swagger HTML, escaped title and spec URL | Jinja2 Swagger template | 1.943 µs | 10.110 µs | 0.192× | yes | 0.181× |

## [data](../../docs/ecosystem/roc.md#data)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 03 | `Data` walk and transform | Decode JSON and count tree nodes | Python json + recursive walk | 3.896 µs | 17.970 µs | 0.217× | yes | 0.757× |
| 04 | `DataPath` | Resolve escaped pointer against a one-key object | jsonpointer | 448.5 ns | 7.293 µs | 0.0615× | no | 0.155× |
| 05 | `DataQuery` | Select first element by path | JMESPath search (warm cache) | 1.233 µs | 7.235 µs | 0.17× | no | 0.328× |
| 06 | `JsonCodec` | JSON decode and compact encode | Python json | 2.087 µs | 3.828 µs | 0.545× | yes | 0.66× |
| 07 | `JsonValidator`, `JsonPrettifier` | Check valid JSON | Python json.loads | 243.3 ns | 1.096 µs | 0.222× | no | 0.162× |
| 08 | `JsonC` | JSON with block comment and trailing comma to JSON | json5 + json | 1.221 µs | 218.524 µs | 0.00559× | no | 0.00578× |
| 09 | `TomlCodec` | TOML to JSON | tomllib + json | 1.499 µs | 7.932 µs | 0.189× | no | 0.169× |
| 10 | `XmlCodec` | XML round trip | ElementTree | 1.965 µs | 10.147 µs | 0.194× | no | 0.244× |
| 11 | `YamlCodec` | YAML to JSON | ruamel.yaml safe + json | 3.716 µs | 80.650 µs | 0.0461× | no | 0.039× |
| 12 | `SchemaExample.request` | Build string example from explicit schema example | Python json + example selection | 2.470 µs | 1.932 µs | 1.28× | no | 1.09× |
| 13 | `Pretty.render`, `tree`, `table` | Decode and print one-leaf JSON tree | Python json + tree formatting | 1.213 µs | 3.694 µs | 0.328× | no | 0.274× |
| 14 | `Pretty.ndjson`, `lines`, `csv` | JSON array to NDJSON | Python json | 1.573 µs | 5.432 µs | 0.29× | no | 0.216× |
| 15 | `Pretty.gron` | One-property JSON to gron | Python json + assignment formatting | 850.0 ns | 3.559 µs | 0.239× | no | 0.212× |
| 16 | `JsonHighlight` | Tokenise JSON and reconstruct source | Pygments JsonLexer | 2.612 µs | 7.399 µs | 0.353× | no | 0.382× |
| 17 | `TomlHighlight`, `XmlHighlight`, `YamlHighlight` | Tokenise XML and reconstruct source | Pygments XmlLexer | 3.580 µs | 10.815 µs | 0.331× | no | 0.392× |
| 18 | `SyntaxHighlight`, `TerminalColor` | Colour policy for a TTY, NO_COLOR unset | Python TERM policy | 12.5 ns | 130.8 ns | 0.0955× | no | 0.103× |
| 19 | `Base64` | Base64 encode 3072 ASCII bytes | Python base64 | 4.641 µs | 4.055 µs | 1.14× | yes | 0.978× |

## [media](../../docs/ecosystem/roc.md#media)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 20 | `Media.open!` and `info` | CLI PNG codec and dimensions | ffprobe | 87.214 ms | 71.356 ms | 1.22× | yes | 1.05× |
| 21 | Images via `frame!` | CLI PNG to 256x192 RGB24 | FFmpeg | 162.615 ms | 73.495 ms | 2.21× | no | 1.84× |
| 22 | Audio via `audio!` | CLI one second stereo WAV to PCM16 | FFmpeg | 154.562 ms | 81.885 ms | 1.89× | yes | 2.17× |
| 23 | Video via `frame!` | CLI FFV1 Matroska to 256x192 RGB24 | FFmpeg | 147.798 ms | 80.935 ms | 1.83× | yes | 1.9× |
| 24 | `Archive.entries!` and `read!` | CLI read only ZIP member (144 KiB) | bsdtar | 5.116 ms | 2.428 ms | 2.11× | no | 1.9× |
| 25 | Compressed streams | CLI decompress gzip (144 KiB) | gzip -dc | 5.820 ms | 1.654 ms | 3.52× | no | 3.13× |

## [tui](../../docs/ecosystem/roc.md#tui)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 26 | `Keys` | Decode two arrow keys | prompt_toolkit VT100 | 325.1 ns | 5.149 µs | 0.0631× | no | 0.0693× |
| 27 | `Editor` | Insert text and filter ASCII controls | Python re.sub | 101.0 ns | 755.8 ns | 0.134× | no | 0.122× |
| 28 | `Screen` | Clip two printable rows to four cells | Python str slices | 147.4 ns | 502.3 ns | 0.293× | no | 0.332× |
| 29 | `Style`, `Table` | Render red ANSI span, 12 columns | Python ANSI formatting | 93.7 ns | 147.4 ns | 0.636× | yes | 0.605× |
| 30 | `Mouse`, `Clicks` | Decode SGR mouse coordinates | Python re + bounds | 238.0 ns | 1.047 µs | 0.227× | no | 0.22× |

## [protocols/ftp](../../docs/ecosystem/roc.md#protocolsftp)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 31 | `Ftp.Command`, `Reply` | Parse FTP multiline reply code | ftplib.FTP.getresp | 367.9 ns | 1.469 µs | 0.25× | no | 0.194× |
| 32 | `Ftp.Passive` | Decode PASV host and port | ftplib.parse227 | 796.7 ns | 2.081 µs | 0.383× | yes | 0.459× |

## [protocols/http](../../docs/ecosystem/roc.md#protocolshttp)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 33 | `Http.Form` | Encode two form fields | urllib.parse.urlencode | 463.7 ns | 2.590 µs | 0.179× | no | 0.179× |
| 34 | `Http.Links` | Extract two Link targets | requests.parse_header_links | 1.186 µs | 2.192 µs | 0.541× | no | 0.715× |
| 35 | `Http.Retry` | Parse and cap Retry-After in milliseconds | urllib3 Retry | 104.3 ns | 1.074 µs | 0.0972× | no | 0.0942× |
| 36 | `Http.Parameters` | Repeated tag cookie encoding | urllib.parse.urlencode doseq | 733.2 ns | 2.900 µs | 0.253× | no | 0.289× |

## [protocols/irc](../../docs/ecosystem/roc.md#protocolsirc)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 37 | `Irc` messages, tags, prefixes and limits | Parse and format IRC PRIVMSG | irctokens | 675.7 ns | 3.329 µs | 0.203× | no | 0.253× |
| 38 | `Modes` | Parse and re-emit alternating status modes | Python mode iterator | 336.9 ns | 639.5 ns | 0.527× | yes | 0.14× |
| 39 | `History` | Parse PRIVMSG and select latest 5 of 32 | irctokens + list | 1.488 µs | 5.138 µs | 0.29× | yes | 0.483× |
| 40 | `Sasl` | Encode SASL PLAIN payload | Python base64 | 120.5 ns | 307.5 ns | 0.392× | yes | 0.348× |
| 41 | `Ctcp`, `Dcc` | Decode CTCP ACTION arguments | Python re | 137.7 ns | 696.5 ns | 0.198× | yes | 0.239× |
| 42 | `Xdcc` | Format XDCC pack request | Python int + format | 57.0 ns | 191.9 ns | 0.297× | no | 0.274× |
| 43 | `Client` and `irc-client` | Build NICK and USER lines | irctokens | 1.346 µs | 1.896 µs | 0.71× | yes | 0.838× |
| 44 | `Server`, `Room` and `irc-server` | Parse USER and capture username | irctokens | 508.2 ns | 1.178 µs | 0.431× | no | 0.374× |
| 45 | `ServerSessions` | Attach first account and resolve nick | Python re + session dictionaries | 521.1 ns | 706.4 ns | 0.738× | yes | 0.75× |
| 46 | `Bouncer` and `irc-bouncer` | Initialise proxy state and build upstream registration lines | irctokens + deque | 1.417 µs | 1.855 µs | 0.764× | yes | 0.64× |
| 47 | `Snapshot` and device replay | Decode one-message session snapshot | Python splitlines + irctokens | 1.195 µs | 2.922 µs | 0.409× | no | 0.412× |
| 48 | Native TLS for all three apps | Verified fresh TCP and TLS 1.3 handshake, loopback | Python ssl + OpenSSL | 1.517 ms | 1.681 ms | 0.902× | yes | 1.2× |

## [protocols/mail](../../docs/ecosystem/roc.md#protocolsmail)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 49 | `Mail.Smtp` | Parse multiline SMTP reply code | smtplib.SMTP.getreply | 355.7 ns | 1.280 µs | 0.278× | no | 0.254× |
| 50 | `Mail.Pop3` | Parse positive POP3 status text | poplib.POP3 | 110.0 ns | 593.4 ns | 0.185× | no | 0.17× |
| 51 | `Mail.Message` | Parse mail and count headers | email.parser.BytesParser | 294.7 ns | 10.420 µs | 0.0283× | no | 0.0239× |

## [protocols/sftp](../../docs/ecosystem/roc.md#protocolssftp)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 52 | `Sftp` packet framing, version, extensions and status | Frame SFTP payload then Base64 | Python struct + base64 | 134.8 ns | 340.6 ns | 0.396× | no | 0.388× |
| 53 | `Attributes` | Encode SFTP file size then Base64 | Paramiko SFTPAttributes | 173.5 ns | 1.363 µs | 0.127× | no | 0.0999× |
| 54 | `Request` | Encode STAT request payload then Base64 | Paramiko Message | 194.1 ns | 946.2 ns | 0.205× | no | 0.195× |
| 55 | `Response` | Encode DATA reply payload then Base64 | Paramiko Message | 168.3 ns | 930.8 ns | 0.181× | no | 0.169× |

## [protocols/torrent](../../docs/ecosystem/roc.md#protocolstorrent)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 56 | `Torrent.Value`, bencode decode and encode | Bencode round trip | libtorrent | 1.226 µs | 2.747 µs | 0.446× | no | 0.457× |
| 57 | Metainfo, file lengths, tracker list and info hash | Parse torrent and return v1 info hash | libtorrent torrent_info | 6.024 µs | 4.250 µs | 1.42× | yes | 1.8× |
| 58 | Bitfield | Count piece availability bits in 256 bytes | Python int.bit_count | 244.7 ns | 399.8 ns | 0.612× | no | 0.622× |
| 59 | Handshake and peer messages | Base64 peer handshake | Python struct + base64 | 225.0 ns | 407.6 ns | 0.552× | no | 0.449× |
| 60 | HTTP announce and tracker replies | Decode tracker interval from empty peer list | libtorrent bdecode | 2.393 µs | 839.5 ns | 2.85× | no | 2.67× |
| 61 | Piece assembly and verification | Verify one three-byte piece | hashlib SHA-1 | 958.7 ns | 488.5 ns | 1.96× | yes | 1.58× |
