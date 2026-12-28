# Clojure measurements

[Method and limits](../README.md) · [Raw samples](clojure.tsv) · [Inventory](../../docs/ecosystem/clojure.md)

Each ratio divides the libs median by the alternative median for this operation. Above 1 means libs took longer. For operations labelled `CLI` both times include process launch. Overlap compares the minimum-to-maximum sample ranges. It is descriptive and carries no significance test.

Of 61 medians, 11 were lower, 50 higher and 0 equal. These counts give every fixture one vote irrespective of cost or frequency.

The [second run](../repeat/clojure.tsv) rebuilt the suite and repeated all fixtures. On both runs, 7 medians were lower and 47 were higher. Only the last column uses the second run.

## [data](../../docs/ecosystem/clojure.md#data)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 01 | Traversal (`walk`, `transform`, `sorted-keys`) | Increment numeric leaves in 32 records | clojure.walk/postwalk | 12.146 µs | 11.849 µs | 1.03× | yes | 1.16× |
| 02 | JSON values (`json`) | Decode 32 JSON records | clojure.data.json | 105.565 µs | 31.766 µs | 3.32× | yes | 3.16× |
| 03 | JSON streams and shared codec I/O | Decode 32 consecutive JSON objects from reader | clojure.data.json | 16.630 µs | 16.604 µs | 1× | yes | 1.05× |
| 04 | YAML (`yaml`) | Parse YAML with 12 string fields | SnakeYAML SafeConstructor | 253.209 µs | 36.623 µs | 6.91× | no | 7.14× |
| 05 | TOML (`toml`) | Parse TOML with 12 integer fields | TomlJ | 13.850 µs | 365.795 µs | 0.0379× | no | 0.0911× |
| 06 | XML (`xml`) | Parse XML and collect 16 child texts | clojure.xml | 322.750 µs | 155.780 µs | 2.07× | yes | 1.91× |
| 07 | Identifier replacement (`anonymize`) | Consistently remap 16 UUIDs (8 distinct) | JDK UUID + Clojure map | 17.108 µs | 4.616 µs | 3.71× | no | 4.42× |
| 08 | Barcodes (`barcode`) | Encode one 96x96 QR image | ZXing | 269.732 µs | 208.120 µs | 1.3× | yes | 1.37× |
| 09 | Rendering (`pretty`) | Render four snake_case column headings | clojure.string | 5.139 µs | 2.730 µs | 1.88× | no | 1.66× |
| 10 | Image inspection and first frame (`media`) | CLI PNG to 256x192 RGB24 | FFmpeg | 907.164 ms | 78.843 ms | 11.5× | no | 10.9× |
| 11 | Audio previews (`media`) | CLI one second stereo WAV to PCM16 | FFmpeg | 922.671 ms | 91.305 ms | 10.1× | no | 10.3× |
| 12 | Video previews (`media`) | CLI FFV1 Matroska to 256x192 RGB24 | FFmpeg | 871.526 ms | 95.094 ms | 9.16× | no | 10.2× |
| 13 | Archive listing and reads (`media`) | CLI read only ZIP member (144 KiB) | bsdtar | 692.130 ms | 3.983 ms | 174× | no | 204× |
| 14 | Compressed streams (`media`) | CLI decompress gzip (144 KiB) | gzip -dc | 636.686 ms | 1.815 ms | 351× | no | 298× |

## [functionalish](../../docs/ecosystem/clojure.md#functionalish)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 15 | Presence (`option`) | Map and unwrap 128 present integers | JDK Optional | 2.587 µs | 1.816 µs | 1.42× | yes | 1.43× |
| 16 | Errors (`result`) | Stop at first invalid integer in 128 values | Clojure reduced | 3.272 µs | 2.797 µs | 1.17× | yes | 1.47× |
| 17 | Validation (`validation`) | Collect 28 validation errors in input order | Clojure reduce | 8.124 µs | 3.901 µs | 2.08× | no | 2.25× |
| 18 | Sequence helpers (`seq`) | Linear search for a match at index 999 | Clojure some | 14.478 µs | 15.271 µs | 0.948× | yes | 1.02× |
| 19 | Ordered tasks (`taskseq`) | Filter, map and realise 128 values | Clojure transducers | 22.543 µs | 5.244 µs | 4.3× | no | 4.48× |
| 20 | Parallel operations (`pseq`) | Parallel bit counts over 1024 integers in order | JDK parallelStream | 101.760 µs | 24.564 µs | 4.14× | no | 3.42× |
| 21 | Deadlines (`taskseq`, `pseq`) | Check a live monotonic deadline at each of 1024 additions | JDK nanoTime | 60.535 µs | 32.557 µs | 1.86× | no | 2.38× |

## [sql](../../docs/ecosystem/clojure.md#sql)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 22 | JDBC mapping (`scan`) | Map two columns of the current H2 row | JDBC indexed getObject | 105.5 ns | 27.5 ns | 3.84× | no | 5.08× |
| 23 | Queries and updates (`query`) | Prepare and fetch 64 H2 rows into maps | JDBC | 12.245 µs | 13.377 µs | 0.915× | yes | 2.65× |
| 24 | Reducible cursors (`query`) | Prepare and consume first 8 of 64 H2 rows | JDBC | 3.316 µs | 1.220 µs | 2.72× | no | 2.82× |
| 25 | Transactions (`query`) | Commit a single read on a borrowed H2 connection | JDBC | 2.005 µs | 1.762 µs | 1.14× | yes | 1.52× |

## [api-docs](../../docs/ecosystem/clojure.md#api-docs)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 26 | OpenAPI documents (`openapi`) | Build and serialise eight OpenAPI GET paths | Clojure maps + data.json | 85.593 µs | 55.468 µs | 1.54× | no | 2.41× |
| 27 | Synchronous Ring routing (`openapi/router`) | Ring GET with one integer path parameter and JSON reply | Clojure regex + data.json | 3.888 µs | 578.0 ns | 6.73× | no | 5.01× |
| 28 | Static export (`cli`) | Generate eight OpenAPI paths and atomically replace file | data.json + JDK NIO | 700.672 µs | 1.133 ms | 0.618× | yes | 1.02× |
| 29 | Shared Ring UI (`ui`) | Escape a title containing HTML delimiters | clojure.string/replace | 719.5 ns | 269.0 ns | 2.67× | no | 4.42× |
| 30 | Scalar (`ui.scalar`) | Read bundled Scalar JS via warm handler | JDK classpath URL stream | 670.843 µs | 1.623 ms | 0.413× | yes | 0.051× |
| 31 | Swagger UI (`ui.swagger`) | Read bundled Swagger CSS via warm handler | JDK classpath URL stream | 17.070 µs | 48.912 µs | 0.349× | no | 0.305× |

## [protocols/ftp](../../docs/ecosystem/clojure.md#protocolsftp)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 32 | Commands and replies (`ftp`) | Read port from a pipe-delimited EPSV reply | Clojure regex | 1.002 µs | 207.5 ns | 4.83× | no | 4.55× |
| 33 | FTP transfers (`client`) | Download 4 KiB via passive loopback FTP | Commons Net FTPClient | 45.979 ms | 45.583 ms | 1.01× | yes | 0.995× |
| 34 | FTPS (`client.ftps`) | Explicit FTPS loopback login, binary mode and logout | Commons Net FTPSClient | 97.667 ms | 96.310 ms | 1.01× | yes | 0.975× |
| 35 | Embedded service (`server`) | Start and stop rooted FTP listener on loopback | Apache FtpServer | 1.155 ms | 818.062 µs | 1.41× | yes | 1.26× |
| 36 | Accounts and roots (`server.auth`, `server.fs`) | Resolve FTP user home by case-insensitive name | Clojure map + Locale.ROOT | 36.5 ns | 18.0 ns | 2.03× | no | 1.74× |
| 37 | Configuration and daemon (`config`, `ftpd`) | Parse FTP TOML and read listener fields | TomlJ | 31.183 µs | 17.252 µs | 1.81× | no | 1.59× |

## [protocols/irc](../../docs/ecosystem/clojure.md#protocolsirc)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 38 | Messages and modes (`message`, `mode`) | Parse prefixed PRIVMSG into prefix, command and parameters | Clojure regex | 2.526 µs | 481.5 ns | 5.25× | no | 6.14× |
| 39 | TCP and TLS (`transport`) | Read one UTF-8 CRLF frame from a byte stream | JDK BufferedReader | 322.5 ns | 676.5 ns | 0.477× | no | 0.424× |
| 40 | Client (`client`) | IRC PING round trip over established loopback TCP | JDK Socket | 227.163 µs | 104.673 µs | 2.17× | yes | 1.92× |
| 41 | Authentication (`sasl`) | Frame a short SASL PLAIN response in Base64 | JDK Base64 | 1.159 µs | 231.5 ns | 5.01× | no | 5.63× |
| 42 | Routing (`router`, `server.state`, `server.commands`, `server.capabilities`) | Resolve final ASCII nick among 128 reservations | Clojure some + JDK equalsIgnoreCase | 25.148 µs | 13.257 µs | 1.9× | no | 2.05× |
| 43 | Listener and policy (`server`, `server.configuration`) | Bind and stop an idle loopback TCP listener | JDK ServerSocket | 291.033 µs | 6.509 µs | 44.7× | no | 35.9× |
| 44 | Conversation history (`history`, `server.history`) | Append 96 items to a bounded 64-item history and snapshot | JDK synchronised ArrayDeque | 10.268 µs | 1.657 µs | 6.2× | no | 5.91× |
| 45 | Bouncer and persistence (`bouncer`, `bouncer-state`) | Lock and load 16 bouncer cursors from an EDN file | JDK FileChannel + clojure.edn | 82.602 µs | 37.575 µs | 2.2× | yes | 1.41× |
| 46 | Direct transfers (`dcc`) | Decode a four-field DCC RESUME with an unquoted name | clojure.string/split | 1.528 µs | 525.5 ns | 2.91× | no | 3.19× |
| 47 | Pack transfers (`xdcc`, `ircx`) | Parse XDCC pack listing with integer byte size | Clojure regex | 3.557 µs | 619.0 ns | 5.75× | no | 4.39× |
| 48 | Configuration and commands (`config`, `cli`) | Read one IRC client EDN configuration | clojure.edn/read-string | 5.012 µs | 4.888 µs | 1.03× | yes | 1.05× |

## [protocols/sftp](../../docs/ecosystem/clojure.md#protocolssftp)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 49 | Packet codec (`wire`) | Frame 1024 payload bytes with SFTP type and length | JDK ByteBuffer | 378.5 ns | 113.0 ns | 3.35× | no | 2.76× |
| 50 | Remote files (`client`) | Client STAT size over established SSH, same SFTP v3 daemon | MINA SFTP client | 1.542 ms | 2.003 ms | 0.77× | yes | 1.14× |
| 51 | Subsystem (`server`, `main`) | Server STAT size over established SSH, same MINA v3 client | MINA SFTP subsystem | 360.661 µs | 791.912 µs | 0.455× | yes | 0.569× |
| 52 | Filesystem (`backend`) | Read file size from POSIX attributes below a fixed root | JDK NIO NOFOLLOW_LINKS | 2.528 µs | 6.023 µs | 0.42× | no | 0.561× |
| 53 | SSH service (`daemon`, `daemon-main`) | Start and stop SSH listener with password auth and SFTP | MINA SSHD | 1.081 ms | 790.235 µs | 1.37× | yes | 1.74× |

## [protocols/torrent](../../docs/ecosystem/clojure.md#protocolstorrent)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 54 | Binary values (`bencode`) | Decode bencoded count and 1 KiB binary payload | ttorrent BDecoder | 5.603 µs | 944.0 ns | 5.93× | no | 4.82× |
| 55 | Torrent metadata (`metainfo`) | Read torrent name, length and info hash from bytes | ttorrent Torrent | 14.862 µs | 13.889 µs | 1.07× | yes | 0.989× |
| 56 | Availability maps (`bitfield`) | Count available pieces in a 1,024-bit field | JDK BitSet.valueOf and cardinality | 50.5 ns | 73.0 ns | 0.692× | yes | 0.673× |
| 57 | Announces (`tracker`) | Parse tracker counts, interval and 8 compact IPv4 peers | ttorrent HTTPAnnounceResponseMessage | 12.372 µs | 7.565 µs | 1.64× | yes | 2.96× |
| 58 | Peer protocol (`peer`) | Encode a 68-byte BitTorrent handshake | ttorrent Handshake.craft | 125.5 ns | 87.5 ns | 1.43× | no | 1.39× |
| 59 | Block assembly (`piece`) | Assemble two 16 KiB blocks in reverse order and verify SHA-1 | JDK arraycopy and MessageDigest | 26.575 µs | 24.649 µs | 1.08× | yes | 1.11× |
| 60 | Download and storage (`download`, `output`) | Stage, publish, stat and remove 8 empty torrent files | JDK Files atomic move | 3.997 ms | 230.238 µs | 17.4× | no | 11.3× |
| 61 | Command line (`cli`) | Read single-file torrent and render the info command | ttorrent Torrent and BDecoder | 85.771 µs | 35.436 µs | 2.42× | yes | 1.96× |
