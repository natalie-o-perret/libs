# Roc comparison notes

The [native harness](../../benchmarks/native.py) verifies outputs against
[Python references](../../benchmarks/reference.py). CLI and listener
measurements have separate process boundaries. IDs match [all measurements](cases.md).

- **12, schema examples.** The [builder](../../roc/data/ExampleBuild.roc) now
  visits example sources in priority order, stopping at the first valid
  candidate and reusing the resolved schema. The reference reads a known
  JSON field. Roc still resolves schema types and enforces the password,
  depth and size rules. Later candidates and references can cost more.
- **19, Base64.** [Encoding](../../roc/data/Base64.roc) reserves output
  space and reads complete three-byte groups before handling padding.
  The 3072-byte input divides evenly by three. Correctness tests cover
  both shorter endings. See [CPU affinity and order](variation.md) for the
  repeatability checks against Python's standard encoder.
- **20 to 25, CLI.** Each [command](../../roc/media/apps/media.roc) starts
  Roc and resolves a regular local file. The optional helper combines
  inspection and decoding on the tested streams. A read from a compressed
  file still includes the full validation scan. See [startup](startup.md).
- **39, IRC.** The [parser](../../roc/protocols/irc/Line.roc) keeps commands
  out of parameter lists. [History](../../roc/protocols/irc/History.roc)
  skips the unused side of a one-sided reference query and filters in one
  pass. The measured wildcard request bypasses that reference filtering.
  It includes constructing 32 records and selecting the latest five.
- **48, TLS.** Both sides use a fresh, verified TCP and TLS 1.3 connection.
  [The harness](../../benchmarks/listeners.py) rejects a resumed session.
  The reference runs Python ssl with OpenSSL. The measured time includes
  loopback scheduling and certificate verification. The order and range
  checks use all six runs. No connection pool or session reuse is involved.
- **57, metainfo.** The [decoder](../../roc/protocols/torrent/Decode.roc)
  records the exact input range of the top-level info dictionary. Hashing
  uses those bytes without constructing a second encoding. Parsing still
  rejects unordered keys and trailing bytes.
- **60, tracker.** The [reader](../../roc/protocols/torrent/TrackerReply.roc)
  handles an empty compact peer list directly. For longer lists it validates
  the length before limiting conversion to 50 peers. The reference only
  accesses the interval in a decoded dictionary. Roc also decodes tracker
  fields and checks failure replies.
- **61, pieces.** [Verification](../../roc/protocols/torrent/Piece.roc)
  reuses the bytes for a single stored block. Completion and digest checks
  still run. The reference directly computes and compares one digest.
  Three bytes cannot establish throughput for a full torrent piece.

## Same-host check

Case 39 switched from faster than the Python reference to slower in the first PR 17 series. The
[paired check](roc-pairs.md) ran the old and new Roc binaries on the
same CPU. They took 1264 and 1242 ns respectively, with overlapping ranges.
The first reference measurement had substantial dispersion. The latest
cross-implementation result alone does not demonstrate a parser regression.
Case 60 was 2.2% slower in this extra comparison, also with overlapping ranges.

To reproduce, build the comparison drivers in separate checkouts at
`c3462b4` and PR 17 with Roc 0.1.0 and the same platform dependencies.
Use `roc build benchmarks/roc/main.roc --opt=speed --output=/tmp/current`
and change the output path to `/tmp/previous` for the older tree. With the
[Python dependencies](../../benchmarks/requirements.txt) installed, run

```sh
taskset -c 3 python3 -B docs/performance/roc_pairs.py /tmp/previous /tmp/current
```

The [driver](roc_pairs.py) alternates which executable runs first, skips
two warm-up pairs and checks 20 pairs of 12000 operations per side on the
same host as the CPU affinity experiment. The timer runs inside Roc.
Use a CPU in the allowed mask. No diagnostic samples enter the main score.
