# Go measurements

[Method and limits](../README.md) · [Raw samples](go.tsv) · [Inventory](../../docs/ecosystem/go.md)

Each ratio divides the libs median by the alternative median for this operation. Above 1 means libs took longer. For operations labelled `CLI` both times include process launch. Overlap compares the minimum-to-maximum sample ranges. It is descriptive and carries no significance test.

Of 60 medians, 22 were lower, 38 higher and 0 equal. These counts give every fixture one vote irrespective of cost or frequency.

The [second run](../repeat/go.tsv) rebuilt the suite and repeated all fixtures. On both runs, 12 medians were lower and 32 were higher. Only the last column uses the second run.

## [api-docs](../../docs/ecosystem/go.md#api-docs)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 01 | Typed routing and OpenAPI 3.1 | GET path and three query fields to JSON | net/http ServeMux | 2.777 µs | 2.060 µs | 1.35× | yes | 1.18× |
| 02 | Static snapshot and `goapi-gen` | CLI generate and read one GET spec (3.1 vs 2.0) | swag | 115.816 ms | 63.343 ms | 1.83× | yes | 2.32× |
| 03 | Scalar UI and assets | Serve embedded Scalar JS in memory | net/http ServeMux | 656.552 µs | 1.118 ms | 0.587× | yes | 0.626× |
| 04 | Swagger UI and assets | Serve embedded Swagger CSS in memory | net/http ServeMux | 43.714 µs | 45.599 µs | 0.959× | yes | 1.03× |

## [data](../../docs/ecosystem/go.md#data)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 05 | Walk and transform | Clone 16 ordered maps and increment integers | Go sorted recursion | 8.837 µs | 6.837 µs | 1.29× | yes | 1.4× |
| 06 | JSON | Decode 16 JSON objects | encoding/json | 17.975 µs | 19.323 µs | 0.93× | yes | 0.954× |
| 07 | YAML | Decode 16 YAML mappings | yaml/v3 | 76.097 µs | 86.092 µs | 0.884× | yes | 1× |
| 08 | TOML | Reformat 16 TOML tables | go-toml/v2 | 21.993 µs | 21.624 µs | 1.02× | yes | 0.926× |
| 09 | XML | Decode 16 XML records | encoding/xml | 35.579 µs | 38.708 µs | 0.919× | yes | 1× |
| 10 | Identifier anonymisation | Randomise 16 hex IDs (8 distinct) | crypto/rand + hex map | 4.092 µs | 1.610 µs | 2.54× | no | 2.32× |
| 11 | Pretty printing | Render 16 rows as a two-column table | go-pretty fixed schema | 66.950 µs | 27.048 µs | 2.48× | no | 1.97× |
| 12 | Barcodes | Encode a 192x192 QR image | gozxing | 155.415 µs | 167.424 µs | 0.928× | yes | 0.96× |
| 13 | Media probe and CLI | CLI PNG codec and dimensions | ffprobe | 80.006 ms | 78.941 ms | 1.01× | yes | 1.13× |
| 14 | Images | CLI PNG to 256x192 RGB24 | FFmpeg | 143.562 ms | 66.558 ms | 2.16× | no | 2.23× |
| 15 | Audio | CLI one second stereo WAV to PCM16 | FFmpeg | 179.871 ms | 79.806 ms | 2.25× | no | 2.22× |
| 16 | Video | CLI FFV1 Matroska to 256x192 RGB24 | FFmpeg | 134.872 ms | 77.035 ms | 1.75× | no | 2.19× |
| 17 | Archive listing and ordinal reads | CLI read only ZIP member (144 KiB) | bsdtar | 5.389 ms | 2.774 ms | 1.94× | no | 2.12× |
| 18 | Compressed streams | CLI decompress gzip (144 KiB) | gzip -dc | 4.335 ms | 1.625 ms | 2.67× | no | 3.02× |

## [functionalish](../../docs/ecosystem/go.md#functionalish)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 19 | Lazy sequences, `seq` | Lazy filter and square 1024 ints to slice | lo/it | 4.592 µs | 4.410 µs | 1.04× | yes | 0.951× |
| 20 | Fallible sequences, `taskseq` | Cancellable fallible map of 1024 ints, success | Go context loop | 38.143 µs | 12.245 µs | 3.12× | no | 2.81× |
| 21 | Chunked parallel sequences, `pseq` | Ordered parallel square of 1024 ints | lo/parallel | 44.263 µs | 331.167 µs | 0.134× | no | 0.114× |
| 22 | Eager slices, `slice` | Eager square of 1024 ints | lo | 3.614 µs | 3.834 µs | 0.943× | yes | 1.03× |
| 23 | Immutable lists, `list` | Immutable append to 1024 ints and read last | immutable.List | 2.376 µs | 1.633 µs | 1.45× | yes | 1.36× |
| 24 | Sets, `set` | Intersect two sets of 768 ints into a slice | golang-set unsynchronised | 40.966 µs | 43.080 µs | 0.951× | yes | 0.953× |
| 25 | Key-value sequences, `kv` | Square 1024 map values into a new map | maps.All loop | 47.533 µs | 43.047 µs | 1.1× | yes | 1.13× |
| 26 | Optional values, `option` | Sum 1024 mapped options, half absent | mo.Option | 1.064 µs | 1.033 µs | 1.03× | yes | 1× |
| 27 | Typed results, `result` | Sum 1024 mapped results, half errors | mo.Result | 1.054 µs | 956.3 ns | 1.1× | yes | 1.04× |
| 28 | Accumulating validation | Validate 1024 ints and collect all 64 failures | Go error slice | 2.744 µs | 1.303 µs | 2.11× | no | 1.78× |
| 29 | Tuples | Sum products of 1024 pairs | lo.T2 | 733.0 ns | 630.8 ns | 1.16× | yes | 1.01× |
| 30 | Pipe and compose | Sum 1024 add, square and halve pipelines | Go nested calls | 616.1 ns | 671.6 ns | 0.917× | yes | 1.04× |

## [sql](../../docs/ecosystem/go.md#sql)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 31 | Explicit field mapping, `scan` | Map reordered columns of one SQLite row | sqlx.StructScan | 5.456 µs | 5.950 µs | 0.917× | yes | 0.933× |
| 32 | Query, QueryAll and QueryOne | Select 32 SQLite rows to typed slice | sqlx.SelectContext | 17.108 µs | 19.155 µs | 0.893× | yes | 1.03× |
| 33 | QueryEach and lazy cursors | Stream 32 SQLite rows and sum IDs | database/sql | 15.297 µs | 14.082 µs | 1.09× | yes | 1.2× |
| 34 | Exec and WithTx | Commit one SQLite update and count affected rows | database/sql | 9.172 µs | 8.069 µs | 1.14× | yes | 1.03× |

## [protocols/ftp](../../docs/ecosystem/go.md#protocolsftp)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 35 | Wire codec, `ftp` | Parse one FTP completion reply | net/textproto | 1.258 µs | 1.289 µs | 0.976× | yes | 1.02× |
| 36 | Control and data client | FTP RETR 4 KiB over loopback | jlaffaye/ftp | 125.428 µs | 86.599 µs | 1.45× | no | 1.15× |
| 37 | Explicit and implicit FTPS, `client/ftps` | Implicit FTPS RETR 4 KiB with PROT P | jlaffaye/ftp | 2.367 ms | 2.397 ms | 0.987× | yes | 1.14× |
| 38 | Server and dispatch | Dispatch NOOP and read reply over loopback | net/textproto NOOP loop | 6.602 µs | 6.085 µs | 1.09× | yes | 1.16× |
| 39 | Authentication and filesystems | Authenticate one mixed-case static username | Go locked map | 43.7 ns | 86.7 ns | 0.505× | no | 0.496× |
| 40 | TOML configuration and `ftpd` | Decode ftpd TOML with one user and defaults | BurntSushi/toml | 10.964 µs | 12.886 µs | 0.851× | yes | 0.999× |

## [protocols/irc](../../docs/ecosystem/go.md#protocolsirc)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 41 | Messages, tags and modes | Parse a tagged PRIVMSG with prefix | ergochat/ircmsg | 718.2 ns | 442.0 ns | 1.62× | yes | 1.67× |
| 42 | Client and `irc` | Send and read a PRIVMSG over loopback | net/textproto | 6.731 µs | 6.709 µs | 1× | yes | 1.01× |
| 43 | SASL | Construct one SASL PLAIN response | go-sasl | 45.4 ns | 38.0 ns | 1.19× | no | 1.34× |
| 44 | DCC | Parse passive DCC SEND with IPv4 and token | strings.Fields + strconv | 255.1 ns | 233.8 ns | 1.09× | yes | 1.3× |
| 45 | XDCC and `ircx` | Parse one iroffer XDCC pack notice in MiB | strings.Fields + strconv | 156.9 ns | 220.3 ns | 0.712× | yes | 0.91× |
| 46 | Server, modes and `ircd` | Apply channel mode flags and return active set | Go rune map | 574.2 ns | 139.6 ns | 4.11× | no | 4.12× |
| 47 | Bouncer and `ircb` | Forward one untagged PRIVMSG over two TCP hops | Go io.Copy relay | 30.711 µs | 9.107 µs | 3.37× | no | 3.82× |
| 48 | History and replay positions | Read 8 unread messages from 500 for one device | Go locked slice + cursor | 206.6 ns | 109.3 ns | 1.89× | no | 1.82× |
| 49 | Configuration | Read ircd TOML file with explicit server values | BurntSushi/toml | 16.042 µs | 19.138 µs | 0.838× | yes | 1.04× |

## [protocols/sftp](../../docs/ecosystem/go.md#protocolssftp)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 50 | SFTP v3 framing and attributes | Encode a full SFTP v3 ATTRS reply | encoding/binary | 197.6 ns | 378.4 ns | 0.522× | no | 0.548× |
| 51 | Client and SSH integration | Client STAT over net.Pipe to pkg/sftp | pkg/sftp client | 9.697 µs | 9.478 µs | 1.02× | yes | 0.967× |
| 52 | Server and directory backend | Server STAT of a local file over net.Pipe | pkg/sftp server | 9.286 µs | 9.375 µs | 0.991× | yes | 0.961× |
| 53 | `sftpd` | Open, read and close 4 KiB via SSH on loopback | x/crypto/ssh + pkg/sftp | 236.764 µs | 224.584 µs | 1.05× | yes | 0.82× |

## [protocols/torrent](../../docs/ecosystem/go.md#protocolstorrent)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 54 | Bencode | Decode a nested bencoded dictionary | anacrolix/bencode | 3.693 µs | 3.163 µs | 1.17× | yes | 1.04× |
| 55 | Bitfields | Count set bits in 32768 piece positions | bits-and-blooms/bitset | 408.3 ns | 227.4 ns | 1.8× | yes | 1.47× |
| 56 | Metainfo | Decode single-file v1 metainfo and hash info | anacrolix/metainfo | 5.668 µs | 5.219 µs | 1.09× | yes | 1.06× |
| 57 | HTTP trackers | HTTP announce and decode one compact peer | net/http + anacrolix/bencode | 78.137 µs | 75.433 µs | 1.04× | yes | 0.935× |
| 58 | Peer wire | Encode a length-prefixed block request | anacrolix/peer_protocol | 122.8 ns | 427.6 ns | 0.287× | no | 0.282× |
| 59 | Piece assembly | Assemble four reordered 16 KiB blocks and verify | Go copy + crypto/sha1 | 56.988 µs | 56.543 µs | 1.01× | yes | 0.979× |
| 60 | Downloader and `gotorrent` | Announce twice, download and verify 16 KiB locally | Go + anacrolix single peer | 512.761 µs | 528.460 µs | 0.97× | yes | 1.07× |
