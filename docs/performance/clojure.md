# Clojure comparison notes

IDs match [all measurements](cases.md). The [JVM harness](../../benchmarks/clojure/src/bench/measure.clj)
checks outputs before calibration and alternates execution order. Observations
use [PR 16 timings](first/). Code links include PR 17 changes.

## Data and commands

- In the [data cases](../../benchmarks/clojure/src/bench/data.clj), **01** passes
  paths through a post-order transform. **02 and 03** compare Jackson with
  clojure.data.json on whole documents and consecutive objects. **06** reuses
  an [XML parser](../../clojure/data/src/clojure_libs/data/xml.clj) per
  thread, blocks DTDs and discards the parser on failure. Both paths extract
  child text.
- **04** runs a [YAML token scan](../../clojure/data/src/clojure_libs/data/yaml.clj),
  collects parser events and applies a custom scalar resolver. The reference
  calls SnakeYAML's SafeConstructor directly. Both implementations had lower
  median times in the second half of every run. Profile scanning and object
  construction separately after a longer warm-up. Keep alias, depth and duplicate-key tests.
- **07** checks identifier shapes and replacement collisions. The reference
  builds a UUID lookup table. **08** checks the [intrinsic QR dimensions](../../clojure/data/src/clojure_libs/data/barcode.clj)
  before requesting a larger ZXing matrix. **09** exercises snake case alone
  in a formatter that also handles acronyms and control characters.
- [**10 to 14**](../../benchmarks/media.py) include a fresh JVM and captured
  output. The [launcher](../../benchmarks/clojure/build-media.sh)
  compiles ahead of time and enables class sharing when available.
  Frames (**10 and 12**) and audio (**11**) use the
  [preview helper](../../clojure/data/src/clojure_libs/data/media.clj)
  with FFmpeg fallback. **13 and 14** start the
  [archive reader](../../tools/archive/main.c), which now reads selected bytes
  directly into the output buffer and finishes validation before writing.
  The references launch FFmpeg, bsdtar or gzip directly.
  Compare the [usage probe](startup.md) with full commands. It exercises a
  different code path, so subtraction cannot isolate decoding time.

## Collections, SQL and HTTP

- The [functional cases](../../benchmarks/clojure/src/bench/functional.clj)
  compare **15** with JDK Optional, **16 and 17** with Clojure reductions
  and **18** with `some`. **16** stops at the first error. **17** retains
  errors in order. The faster side changed between runs in **17**.
  Vary failure position and frequency independently.
- **19** runs synchronous callbacks with early termination and error handling
  against a transducer. **20** creates and closes a [virtual-thread executor](../../clojure/functionalish/src/clojure_libs/functionalish/pseq.clj)
  per call. The reference uses a parallel stream. Vary work per item at
  fixed concurrency. **21** checks cancellation and expiry against a direct
  monotonic clock check.
- **22** times an already compiled [row reader](../../clojure/sql/src/clojure_libs/sql/scan.clj).
  Small rows with unique keys now reuse a key template and copy it per row.
  [**23 and 24**](../../benchmarks/clojure/src/bench/sql.clj) include statement
  preparation and reader construction for full and partial reads. Time
  construction separately before extrapolating to short queries. **25** uses
  the same JDBC read inside each transaction and exercises the commit path.
- [**26 and 28**](../../benchmarks/clojure/src/bench/api.clj) validate routes
  and build OpenAPI documents. The reference assembles fixed GET paths.
  **28** includes temporary file creation and replacement. In **27**, the
  [router](../../clojure/api-docs/src/clojure_libs/api_docs/openapi.clj)
  dispatches by method and decodes parameters. The reference matches one
  regular expression. **29** compares one HTML escaping pass with successive
  string replacements.

## Protocols

- [**32 to 37**](../../benchmarks/clojure/src/bench/ftp.clj) cover FTP.
  **32** now [scans delimiters](../../clojure/protocols/ftp/src/clojure_libs/protocols/ftp/ftp.clj)
  and checks port bounds. The reference assumes pipes. **33** reuses a
  connection for transfers. **34** negotiates verified TLS per login.
  Both cases changed direction within runs. **35** includes server
  configuration and shutdown. Forced [shutdown](../../clojure/protocols/ftp/src/clojure_libs/protocols/ftp/server.clj)
  closes control sessions before interrupting data sockets and bounds the
  idle wait for a late MINA worker. The idle-listener fixture does not test
  pending uploads. **36** queries the user manager against a map lookup.
  **37** validates configuration beyond the selected TomlJ fields.
- [**38, 41, 46 and 47**](../../benchmarks/clojure/src/bench/irc.clj) exercise
  IRC parsing, SASL state, DCC resume and XDCC sizes. Credential checks now
  scan for forbidden characters directly. [DCC](../../clojure/protocols/irc/src/clojure_libs/protocols/irc/dcc.clj)
  now matches resume fields together, then validates filenames and numeric
  ranges. **42** applies IRC case folding. **44** snapshots a synchronised
  ring. **45** validates [persisted cursors](../../clojure/protocols/irc/src/clojure_libs/protocols/irc/bouncer_state.clj)
  under a file lock. **48** checks for trailing EDN input.
- **40** times PING over established sockets, comparing an asynchronous
  client with direct socket reads and writes. **43** starts and stops an
  [IRC server](../../clojure/protocols/irc/src/clojure_libs/protocols/irc/server.clj)
  including its accept loop. The JDK reference binds and closes a socket.
- [**49**](../../benchmarks/clojure/src/bench/sftp.clj) includes stream
  output and copying to a byte array. The reference returns a ByteBuffer's
  backing array. **50** holds the SSH session and daemon fixed. In the
  [third run](first/clojure-3.tsv), the local STAT peak occurred in the
  second half. MINA peaked in the first batch. Repeat with channel creation
  order reversed. **53** includes listener setup and backend shutdown
  with a prebuilt key pair.
- [**54, 55 and 57**](../../benchmarks/clojure/src/bench/torrent.clj)
  compare bencode, metainfo and tracker replies with ttorrent. The
  [decoder](../../clojure/protocols/torrent/src/clojure_libs/protocols/torrent/bencode.clj)
  now builds immutable short keys directly from the input. Profile tracker
  address formatting separately from parsing. **58** assembles a handshake.
  Both sides in **59** verify the digest and copy the result. The library
  tracks block receipt. The faster side varied between runs. **60** checks
  parent paths and [staged file identities](../../clojure/protocols/torrent/src/clojure_libs/protocols/torrent/output.clj)
  before publication. Compare filesystem calls with the direct atomic move.
  **61** renders torrent information inside the running JVM.
