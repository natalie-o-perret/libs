# Go comparison notes

IDs match [all measurements](cases.md). The [Go driver](../../benchmarks/go/main.go)
checks outputs, calibrates batches and alternates execution order. In the
[PR 16 runs](first/), the sample ranges for 04, 07, 08 and 09 overlapped
in every pass. See [variation](variation.md) for paired observations and
the CPU affinity experiment.

## HTTP and data

- **01, 04.** The [router](../../go/api-docs/openapi/router.go) resolves
  field tags at registration. The [ServeMux handlers](../../benchmarks/go/api.go)
  read known fields directly. Both CSS handlers write the same embedded
  bytes into an in-memory recorder.
- **02.** [goapi-gen](../../go/api-docs/cmd/goapi-gen/load.go) uses one
  Go command to select files and obtain dependency exports for ordinary
  local packages, then checks types. Custom drivers and cgo use go/packages.
  The fixture also carries swag annotations. Both commands write JSON files
  that the harness reads. Compare [usage timings](startup.md) with a separate
  trace of package loading. The output check covers a shared subset of
  OpenAPI 3.1 and Swagger 2.0.
- **05, 07, 08, 09.** [Transform](../../go/data/transform.go) builds callback
  paths and checks cycles. The [recursive reference](../../benchmarks/go/data.go)
  assumes acyclic input. Both sides use yaml/v3, go-toml/v2 and encoding/xml
  for their respective codecs.
- **10, 11.** [Anonymisation](../../go/data/anonymize/string.go) classifies
  identifiers and preserves the case of hex letters. The reference encodes
  two hex digits per random byte. The library takes the low four bits
  of each byte for one digit.
  The table reference knows the columns. PR 17 adds a
  [plain renderer](../../go/data/pretty/plain.go) for short printable ASCII
  and integer columns. Compare allocations on the same rows with Unicode
  or wrapped cells to exercise the general renderer.
- **13, 14, 15, 16.** The [suite](../../benchmarks/run.sh) enables the
  [libav helper](../../tools/preview/main.c) by default. The [CLI tests](../../benchmarks/media.py)
  check PNG metadata, PNG and FFV1 pixels and WAV samples against ffprobe
  or FFmpeg. Repeat with `LIBS_PREVIEW=0` to measure the fallback.
- **17, 18.** Go launches [libs-archive](../../tools/archive/main.c) for
  ZIP and gzip. It stages the selected payload and finishes validating
  the archive before writing output. The references run bsdtar and gzip
  directly. Time the helper alone and through the Go CLI on identical
  files to measure the additional launch and capture work.

## Collections and SQL

- **19, 22, 23, 25.** The [collection cases](../../benchmarks/go/functional.go)
  collect lazy and eager results into slices alongside lo/it and lo.
  The immutable [list](../../go/functionalish/list/list.go)
  shares a prefix for small appends. Reading the last item misses the
  cost of consolidating a full tail. Both map builders reserve capacity.
  [MapValues](../../go/functionalish/kv/kv.go) passes entries through a
  lazy iterator. The maps.All loop writes each entry directly.
- **20, 26, 27, 28.** The [task pipeline](../../go/functionalish/taskseq/taskseq.go)
  checks cancellation across stages. The reference checks inside the task.
  Options and results exercise alternating branches alongside mo.
  Validation collects every failure through a callback. The reference
  appends failed integers directly. Profile allocations across failure
  frequencies.
- **29, 30.** Tuple Apply and Pipe3 are compared with field access and
  nested calls. Inspect compiler inlining decisions on the tested Go version.
- **32, 33, 34.** [SQLite tests](../../benchmarks/go/sql.go) use one
  in-memory connection. QueryAll collects rows through QueryEach.
  The [mapper](../../go/sql/scan/scan.go) resolves scan targets per row.
  The streaming reference supplies field pointers directly. Both update
  paths commit a transaction.

## Protocols

- **35, 36, 37, 38.** The [FTP cases](../../benchmarks/go/ftp.go)
  include constructing a [reply scanner](../../go/protocols/ftp/ftp/reply.go)
  with a 512-byte buffer and parsing one reply. Transfers reuse control
  sessions and open fresh data connections on the same server. Case 37
  also protects the data channel with TLS. The dispatch reference handles
  only NOOP. Repeat transfers with larger payloads.
- **41, 42, 43, 44.** [IRC](../../benchmarks/go/irc.go) measures tagged
  parsing, connected sends, SASL PLAIN construction and DCC parsing
  separately. PR 17 groups message fields in one allocation and writes CRLF through the
  buffered writer. PLAIN uses one response buffer. The DCC test exercises
  a dotted IPv4 address with a passive token.
- **46, 47, 48, 49.** [Modes](../../go/protocols/irc/server/mode/set.go)
  publish letter flags atomically and return applied changes. The reference
  updates a rune map. The bouncer parses and filters messages across two
  TCP hops. Its reference relays bytes. Replay copies a ring suffix using
  the device cursor. Its reference clones a locked slice suffix. Both
  configuration paths read TOML. The [loader](../../go/protocols/irc/config/config.go)
  also validates settings and applies defaults.
- **51, 53.** [SFTP](../../benchmarks/go/sftp.go) compares STAT clients
  over pipes and file reads through established SSH sessions. Authentication
  precedes timing. The SSH case runs the same pkg/sftp client against
  each server.
- **54, 55, 56, 57, 59, 60.** [Torrent tests](../../benchmarks/go/torrent.go)
  separate bencode and metainfo decoding, bit counting, tracker requests,
  piece verification and a single-peer download. [Metainfo](../../go/protocols/torrent/metainfo/metainfo.go)
  re-encodes the info dictionary before hashing. PR 17 uses independent
  [bit counters](../../go/protocols/torrent/bitfield/bitfield.go) over a
  byte slice. The bitset reference stores words. Vary alignment and lengths
  around word boundaries. Both assembly paths verify reordered blocks.
  The local tracker advertises one peer, limiting conclusions about swarms.

## Changes of direction against the original results

The medians for 12 (QR) and 52 (SFTP STAT) were lower in both original
measurements and higher in the first three PR 17 measurements. Their
[barcode](../../go/data/barcode/) and [SFTP](../../go/protocols/sftp/)
sources did not change across these patches. Check with
`git diff c3462b4 b34c374 -- go/data/barcode go/protocols/sftp`.
The first PR 17 series put the median gap below 1% on QR and
around 4% on STAT. See [all six ratios](cases.md) for the combined outcome. Host variation and binary layout remain possible
contributors.
