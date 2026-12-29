# Gleam comparison notes

IDs match [all measurements](cases.md). The [Gleam runner](../../benchmarks/gleam/src/bench_runner.erl)
checks output equality, calibrates each implementation and alternates
execution order on one Erlang VM. The [CLI tests](../../benchmarks/media.py)
launch fresh processes.

- **01, 02 and 07, data handling.** The [Erlang helpers](../../gleam/gleam-data/src/gleam_data_ffi.erl)
  share the reference's key sort. A final byte check skips the identifier
  regex for impossible ASCII endings. Tables reuse each cell's grapheme width.
  The [reference table](../../benchmarks/gleam/src/bench_data.erl)
  assumes two known columns. Include combining marks when profiling the Unicode path.
- **03 to 06, parsing.** JSON compaction now validates depth and node limits
  without building a Gleam value tree. It preserves duplicate fields, order
  and number spelling. OTP decodes and re-encodes the fixture. YAML skips a
  separate anchor check when no ampersand occurs. Both sides use yamerl
  for YAML and tom for TOML. Gleam converts results to its data model.
  The XML reader builds a document. The xmerl reference collects character
  events only. Measure tree construction separately from parsing.
- **08, EAN-8.** The [encoder](../../gleam/gleam-data/src/gleam_data/barcode.gleam)
  accumulates digit pairs for the checksum, looks up patterns and converts
  the resulting string to Boolean modules. The Erlang recipe packs patterns
  directly into bits.
- **10 to 15, CLI.** The [dispatcher](../../gleam/gleam-media/src/gleam_media_cli.gleam)
  starts the optional [libav helper](../../tools/preview/main.c) for PNG inspection,
  PNG and FFV1 frames and WAV samples. References invoke ffprobe or FFmpeg.
  ZIP and gzip reads launch [libs-archive](../../tools/archive/main.c), which checks
  the full input before releasing bytes. Their references invoke bsdtar and
  gzip. The [usage probe](startup.md) includes VM launch, argument handling
  and exit. Time the helpers independently to measure their contribution.
- **16 to 19, SQLite.** Case 16 uses a prebuilt [named decoder](../../benchmarks/gleam/src/gleam_bench.gleam)
  on an existing map. The [reference](../../benchmarks/gleam/src/bench_sql.erl)
  matches two fields with type guards. Cases 17 and 18 include
  [cursor ownership checks and row mapping](../../gleam/gleam-sql/src/gleam_sql_ffi.erl).
  The reference reads positional rows from esqlite3. Both paths finalise
  after one row in 18. Writes in 19 skip cursor allocation.
  Both sides recorded their highest medians for 17 to 19 in [PR 16's middle run](first/gleam-2.tsv).
- **21 and 22, FTP.** The [loopback test](../../benchmarks/gleam/src/bench_ftp.erl)
  reuses authenticated control streams in 21. Both medians stayed near
  41 ms in PR 16. Trace data connection setup, EOF and the final reply
  separately. Case 22 measures a fresh verified TLS handshake and greeting.
  Sample ranges overlapped throughout PR 16.
- **23 to 25, files and configuration.** [Virtual writes](../../gleam/gleam-protocols/ftp/src/gleam_ftp/server.gleam)
  track quota incrementally and locate the parent by scanning backwards.
  The reference handles root files. In 24, both sides lock the root and
  check each path component. Both warm disk medians fell across PR 16 runs.
  [Configuration parsing](../../gleam/gleam-protocols/ftp/src/gleam_ftp/config.gleam)
  also checks duplicate users and passive port ranges in 25.
- **26 to 28, 32 and 33, IRC.** The [fixtures](../../benchmarks/gleam/src/bench_irc.erl)
  separate prefix parsing from PING over an established socket. Gleam checks
  message limits and splits the prefix into nick, user and host. Case 28
  encodes a short SASL reply without counting graphemes. Test the
  400-character boundary separately.
  [DCC](../../gleam/gleam-protocols/irc/src/gleam_irc/dcc.gleam) splits arguments
  with OTP and validates filenames. XDCC parses unit suffixes directly. Its
  reference uses a compiled expression.
- **34, 36 and 37, SFTP.** [The tests](../../benchmarks/gleam/src/bench_sftp.erl)
  compare decoding with OTP `ssh_xfer`, handle reads with `ram_file`
  and a warm stat with OTP file operations. Gleam matches a full v3 record
  directly, reuses the handle's resolved path and retains metadata from
  link checks. These operations exclude SSH setup.
- **39 to 42, BitTorrent.** [Bencode](../../gleam/gleam-protocols/torrent/src/gleam_torrent/bencode.gleam)
  handles short integers directly and retains the original info bytes for
  hashing. Bitfield validation checks length and padding together. The
  [reference](../../benchmarks/gleam/src/bench_torrent.erl) reads selected
  metadata and fixed request frames. Gleam validates paths and piece counts.
  The [frame decoder](../../gleam/gleam-protocols/torrent/src/gleam_torrent/peer.gleam)
  shares request and cancel length checks and returns unconsumed bytes.
- **43 and 44, assembly and peers.** Both sides reassemble out-of-order
  blocks and verify the digest. The faster side changed in 43 during
  PR 16. Medians differed by less than 0.2 µs per run. Measure hashing
  alone on the same bytes and compare ordered and reversed arrivals. The
  [tracker](../../gleam/gleam-protocols/torrent/src/gleam_torrent/tracker.gleam)
  checks peer ports and skips missing-field diagnostics for optional keys.
  Both sides format IPv4 addresses with OTP. See [order and CPU affinity](variation.md)
  for 22, 24 and 43.
