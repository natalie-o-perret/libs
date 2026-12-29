# Gleam workload comparisons

Run from the repository root on Linux. The recorded runs used Gleam 1.19.0,
Erlang/OTP 29.2.1, rebar3 3.27.0, a C compiler for SQLite and OpenSSH's
`ssh-keygen`. The first build fetches the [locked packages](manifest.toml).
Use OTP 29 for the FTP application and the internal `ftp_response` and
`ssh_xfer` interfaces exercised here.

```sh
bash benchmarks/gleam/run.sh
GLEAM_CASES=02,03,29,30 bash benchmarks/gleam/run.sh
bash benchmarks/gleam/baseline.sh
```

[gleam.tsv](../results/gleam.tsv) combines these 38 workloads from the
[component inventory](../../docs/ecosystem/gleam.md) and the six shared
[media cases](../media.py), IDs 10 to 15. [before.tsv](before.tsv) covers
the 13 workloads touched by performance edits. [baseline.sh](baseline.sh)
uses the current driver and lockfile against the Gleam packages from commit
`6bed53d11aa6cb8d01f25a4e215797e8a65e3753`, extracted with Git and tar into
a temporary directory. Case 21 has no earlier timing. The 4 KiB FTP transfer
failed until the 512-byte control line limit was removed from raw data sockets.

## Timing

The [BEAM driver](src/bench_runner.erl) calls the compiled Gleam modules and
the reference implementations in one VM with two schedulers. Each pair must
return identical normalised values before calibration. Each side warms up
independently, doubling its batch until about 5 ms or 131,072 calls. The
driver records eight samples per side, alternating which goes first. It
forces garbage collection before each batch and checks its last result after
stopping the monotonic timer. Allocations, collection during the batch, I/O
and scheduling delays count towards elapsed time.

TSV columns give the two-digit ID, operation, reference, libs nanoseconds per
operation and reference nanoseconds per operation. Each time column has eight
comma-separated samples. Compare medians on the same host. Small differences,
especially on loopback or at tens of nanoseconds, can vary between runs.

## What the references cover

The comparisons check one shared workload per row. An Erlang or OTP recipe
can specialise to the fixture and omit general validation and error handling.
A shared dependency measures the cost of the surrounding API and conversions.

- [Data](src/bench_data.erl) compares field detection with the same compiled
  Unicode expression. JSON uses arrays of strings, booleans and integers where
  decoding and re-encoding preserves the tokens. YAML, TOML and QR use yamerl
  0.10.0, tom 2.1.0 and glqr 1.2.0 directly. SAX returns the selected XML text.
  The native table has a fixed schema and the barcode recipe takes seven digits.
- [SQL](src/bench_sql.erl) uses independent, identically populated in-memory
  SQLite databases via esqlite 0.10.0. Cursor and transaction cases include
  finalisation and commit respectively.
- [FTP](src/bench_ftp.erl) uses separate authenticated sessions on one loopback
  daemon. TLS measures a verified handshake and greeting with a temporary CA.
  The recorded runs used the local hostname. The fixture now issues the test
  certificate explicitly for localhost so the short hostname and the fully
  qualified runner name cannot disagree. A negative check rejects an unrelated
  DNS name before timing. Both paths still verify the certificate and name.
  The native in-memory store handles one root file with quotas. Configuration
  compares extracting the listed TOML settings.
- [IRC](src/bench_irc.erl) uses irc_parser 0.1.0 for a common message and a
  loopback PING. Baselines for the other cases use OTP primitives for the
  listed inputs. The history page includes channel folding and completeness.
  The bouncer case checks its forwarding policy, excluding persistence.
- [SFTP](src/bench_sftp.erl) uses generated Ed25519 keys and a pinned local
  host key. Case 35 reuses authenticated channels, while 38 opens a session
  each time. The native FTP and SFTP disk recipes support one child under
  a locked root, check every parent and reject symlinks and hard-linked files.
- [BitTorrent](src/bench_torrent.erl) uses beencode 1.0.0 for valid bencode,
  single-file metainfo and compact IPv4 tracker responses. Native recipes
  check bitfield padding, parse request frames and verify assembled blocks.
