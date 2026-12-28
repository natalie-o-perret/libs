# Gleam measurements

[Method and limits](../README.md) · [Raw samples](gleam.tsv) · [Inventory](../../docs/ecosystem/gleam.md)

Each ratio divides the libs median by the alternative median for this operation. Above 1 means libs took longer. For operations labelled `CLI` both times include process launch. Overlap compares the minimum-to-maximum sample ranges. It is descriptive and carries no significance test.

Of 44 medians, 9 were lower, 35 higher and 0 equal. These counts give every fixture one vote irrespective of cost or frequency.

The [second run](../repeat/gleam.tsv) rebuilt the suite and repeated all fixtures. On both runs, 7 medians were lower and 34 were higher. Only the last column uses the second run.

## [gleam-data](../../docs/ecosystem/gleam.md#gleam-data)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 01 | Shared values and traversal | Order 64 scalar object children by key | OTP lists:keysort | 12.898 µs | 7.860 µs | 1.64× | no | 1.72× |
| 02 | Identifier anonymisation | Classify 8 field names before anonymisation | OTP re (compiled) | 5.857 µs | 5.372 µs | 1.09× | yes | 1.05× |
| 03 | JSON | Compact JSON array of 64 records | OTP json decode + encode | 57.102 µs | 17.962 µs | 3.18× | no | 2.9× |
| 04 | YAML | Read YAML list of 64 strings | yamerl | 556.178 µs | 451.890 µs | 1.23× | yes | 1.21× |
| 05 | TOML | Read TOML table of 64 string fields | tom | 214.546 µs | 206.645 µs | 1.04× | yes | 1.08× |
| 06 | XML | Read text of 64 XML sibling elements | OTP xmerl SAX | 83.612 µs | 52.632 µs | 1.59× | yes | 1.67× |
| 07 | Pretty printing | Format 64 two-column rows with escaped newlines | OTP string + iolist | 533.525 µs | 111.629 µs | 4.78× | no | 4.56× |
| 08 | Linear barcode modules | EAN-8 check digit and 67 modules | Erlang bit syntax | 2.680 µs | 1.544 µs | 1.74× | yes | 1.86× |
| 09 | QR and Data Matrix | QR medium ECC to Boolean grid | glqr | 2.966 ms | 3.034 ms | 0.978× | yes | 0.969× |

## [gleam-media](../../docs/ecosystem/gleam.md#gleam-media)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 10 | Metadata, CLI and typed errors | CLI PNG codec and dimensions | ffprobe | 244.041 ms | 68.784 ms | 3.55× | no | 3.56× |
| 11 | Images | CLI PNG to 256x192 RGB24 | FFmpeg | 307.589 ms | 75.898 ms | 4.05× | no | 3.85× |
| 12 | Audio | CLI one second stereo WAV to PCM16 | FFmpeg | 362.095 ms | 79.977 ms | 4.53× | no | 4.35× |
| 13 | Video | CLI FFV1 Matroska to 256x192 RGB24 | FFmpeg | 338.669 ms | 85.278 ms | 3.97× | no | 4.61× |
| 14 | ZIP, TAR and 7z | CLI read only ZIP member (144 KiB) | bsdtar | 178.399 ms | 3.074 ms | 58× | no | 65.8× |
| 15 | Compression | CLI decompress gzip (144 KiB) | gzip -dc | 162.572 ms | 1.467 ms | 111× | no | 123× |

## [gleam-sql](../../docs/ecosystem/gleam.md#gleam-sql)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 16 | Column mapping, `scan` | Decode two named columns, ignore one | Erlang map match + guards | 158.0 ns | 29.0 ns | 5.45× | no | 3.94× |
| 17 | Queries and execution | SQLite bound SELECT of 16 rows | esqlite3:q | 249.820 µs | 224.507 µs | 1.11× | yes | 1.03× |
| 18 | Cursor ownership and cancellation | SQLite read first of 64 rows then finalise | esqlite3:step | 12.868 µs | 8.502 µs | 1.51× | no | 2.08× |
| 19 | Transactions | SQLite transaction insert then delete and commit | esqlite3:exec | 15.305 µs | 9.766 µs | 1.57× | no | 1.61× |

## [gleam-protocols/ftp](../../docs/ecosystem/gleam.md#gleam-protocolsftp)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 20 | Commands and replies | Parse FTP greeting code and text | OTP ftp_response | 1.452 µs | 2.417 µs | 0.6× | no | 0.616× |
| 21 | Transfer client | Passive binary RETR 4 KiB on loopback | OTP ftp:recv_bin | 47.720 ms | 44.213 ms | 1.08× | yes | 1× |
| 22 | FTPS transport | FTPS verified TLS handshake and greeting on loopback | OTP ssl | 3.950 ms | 4.882 ms | 0.809× | yes | 1.26× |
| 23 | Server and session state | Put and get a 4 KiB file in memory | OTP maps (root files) | 2.197 µs | 1.023 µs | 2.15× | yes | 2.56× |
| 24 | Filesystem | Read a 4 KiB file from a warmed local directory | OTP global + file:read_file | 111.774 µs | 99.760 µs | 1.12× | yes | 0.878× |
| 25 | Configuration, daemon and `gleam_ftpd` | Read FTP root, loopback port and one user from TOML | tom + Erlang patterns | 21.659 µs | 14.791 µs | 1.46× | no | 1.38× |

## [gleam-protocols/irc](../../docs/ecosystem/gleam.md#gleam-protocolsirc)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 26 | Messages and modes | Parse prefixed IRC PRIVMSG and trailing text | irc_parser | 2.985 µs | 1.143 µs | 2.61× | no | 2.68× |
| 27 | Client, transport and `ircx` | Client PING to PONG on established loopback stream | irc_parser + gen_tcp | 28.587 µs | 26.038 µs | 1.1× | yes | 1.01× |
| 28 | SASL, authentication and configuration | Encode one SASL PLAIN response on trusted transport | OTP base64 | 1.258 µs | 481.0 ns | 2.62× | no | 2.85× |
| 29 | Server, daemon and `ircd` | Server nickname validation for 8 candidates | OTP re (compiled) | 188.0 ns | 3.259 µs | 0.0577× | no | 0.0568× |
| 30 | Channel history | Latest 16 of 256 entries across two IRC channels | OTP lists + string | 7.832 µs | 10.169 µs | 0.77× | no | 0.767× |
| 31 | Bouncer, journal and `ircb` | Bouncer filter 22 commands and strip untrusted tags | OTP sets | 453.5 ns | 1.796 µs | 0.253× | no | 0.274× |
| 32 | DCC | Parse active DCC SEND offer with integer IPv4 | OTP binary:split | 3.352 µs | 1.395 µs | 2.4× | no | 2.01× |
| 33 | XDCC | Decode a decimal-size XDCC pack notice | OTP re (compiled) | 18.377 µs | 4.138 µs | 4.44× | no | 4.47× |

## [gleam-protocols/sftp](../../docs/ecosystem/gleam.md#gleam-protocolssftp)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 34 | Packets, attributes, requests and responses | Decode SFTP v3 size, ownership, permissions and times | OTP ssh_xfer | 445.0 ns | 270.0 ns | 1.65× | no | 1.58× |
| 35 | Sequential client | SFTP open, read 4 KiB and close on established SSH | OTP ssh_sftp | 731.076 µs | 988.397 µs | 0.74× | no | 0.843× |
| 36 | Server and backend interface | Read 1024 bytes at offset 128 on open memory handle | OTP ram_file | 1.537 µs | 753.0 ns | 2.04× | no | 1.64× |
| 37 | Directory backend | Stat file size, owner, mode and times on warm disk | OTP global + file:read_link_info | 126.055 µs | 74.373 µs | 1.69× | yes | 1.96× |
| 38 | SSH and CLI | Authenticate SSH key, start v3 channel, stat file and close | OTP ssh_sftp | 6.573 ms | 14.000 ms | 0.469× | yes | 0.909× |

## [gleam-protocols/torrent](../../docs/ecosystem/gleam.md#gleam-protocolstorrent)

| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap | Repeat ratio |
| --- | --- | --- | --- | ---: | ---: | ---: | --- | ---: |
| 39 | Bencode | Decode a bencoded list of 64 integers | beencode | 6.987 µs | 3.829 µs | 1.82× | yes | 1.61× |
| 40 | Bitfields | Validate 4093-piece bitfield length and padding | Erlang bit syntax | 20.0 ns | 12.0 ns | 1.67× | no | 2.04× |
| 41 | Metainfo and info CLI | Single-file torrent name, length and v1 info hash | beencode + OTP crypto | 8.826 µs | 3.034 µs | 2.91× | no | 3.43× |
| 42 | Peer wire and TCP client | Decode 64 BEP 3 request frames | Erlang bit syntax | 3.051 µs | 916.0 ns | 3.33× | no | 3.29× |
| 43 | Piece assembly | Assemble and verify two reversed 16 KiB blocks | OTP maps + crypto | 22.212 µs | 22.980 µs | 0.967× | yes | 1.09× |
| 44 | Tracker | Read tracker interval and 12 compact peers | beencode + OTP inet | 5.127 µs | 2.417 µs | 2.12× | no | 2.19× |
