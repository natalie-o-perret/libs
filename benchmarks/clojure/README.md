# Clojure comparisons

From the repository root, use Bash, Clojure CLI and JDK 21 with `keytool`.
The network tests use ephemeral loopback ports. The filesystem cases need
POSIX attributes and a temporary directory that supports atomic moves.

```sh
bash benchmarks/clojure/run.sh
bash benchmarks/clojure/run.sh 01 20 42 54 55 56 57 60 61
bash benchmarks/clojure/baseline.sh
```

The first command covers 56 [ecosystem rows](../../docs/ecosystem/clojure.md).
The second selects nine cases. The third runs those nine against the seven
original implementation files from `6bed53d` on a temporary classpath, using
the same tests and dependencies. It needs that commit in the local Git history.
Rows 10 to 14 use the separate [media runner](../media.py).

## How to read the samples

Each TSV line contains the row ID, workload, comparison, then two comma-separated
lists of ns/op, library first. [The timer](src/bench/measure.clj) checks both
results before warm-up. It compares normalised results for different return
types, including pixels, output bytes and parsed JSON. Randomised UUIDs must
preserve the input equivalence classes, replace every identifier and use v4.

Each side gets 12 warm-up batches calibrated independently towards 30 ms,
with 3 to 500,000 operations per batch. Eight more pairs use those fixed
counts and alternate which implementation runs first. Every invocation writes
its result to a volatile. The elapsed time includes that write, the call and
any GC pauses. Each invocation of the runner uses one JVM with a 256 to 512 MiB
heap and two active processors. These are elapsed-time samples on a shared
machine. JIT compilation, scheduling and filesystem caches can affect them.

## Scope of comparisons

| Rows | Matched work and limits |
| --- | --- |
| 01 to 09 | Structured records, valid input in the common codec subset, UUIDs, QR pixels and headings. Direct walkers skip the library's path and order guarantees. ZXing supplies both QR encoders. |
| 15 to 21 | Matching return values on fixed inputs. Task sequences use synchronous callbacks. Parallel bit counts compare two bounded chunks with the JDK common pool. Only the live deadline path runs. |
| 22 to 25 | Same in-memory H2 database, rows and borrowed connection. Mapping uses a prepared reader. Query and cursor cases include statement creation and closure. |
| 26 to 31 | Direct routes and schemas handle the one valid shape used. The library adds generic validation. Asset cases read the same bundled bytes via a warm Ring handler or a classpath stream. |
| 32 to 37 | One valid EPSV delimiter, FTP download on a shared connection, explicit FTPS login with a temporary trusted certificate, rooted listener lifecycle, user lookup and TOML fields. Both FTP clients use Commons Net. |
| 38 to 48 | One simple IRC message and CRLF frame, PING on established connections, a short PLAIN response, ASCII nick lookup, idle bind and stop, bounded history, locked EDN cursor reads, DCC, XDCC and configuration. Direct baselines handle these valid fixtures only. |
| 49 to 53 | Packet framing, SFTP v3 STAT over authenticated SSH, POSIX file size and daemon lifecycle. Row 50 fixes the server, row 51 fixes the MINA client. Both check the host key. |
| 54 to 61 | Bencoding, canonical metadata, bit count, tracker reply, handshake, verified blocks, staged output and CLI rendering. Row 60 publishes a valid eight-file empty tree with no peer traffic. The NIO baseline skips torrent validation and rechecking the file identities. Row 61 captures the CLI function's output in-process. |

## Measured changes

Medians from [before](samples/before.tsv) and [after](samples/after.tsv)
the library changes. Cases 01, 20, 42 and 56 come from an initial run with 60.
A second run refreshed 54, 55, 57, 60 and 61 after the decoder change.
Each run used separate JVMs for the original and updated sources. The final column of each raw file retains the comparison samples so
changes in machine load are visible.

| ID | Change | Before, ns/op | After, ns/op |
| --- | --- | ---: | ---: |
| 01 | Sort string keys directly, keeping tie breakers for mixed types | 77,619 | 18,866 |
| 20 | Submit bounded chunks to virtual threads and skip absent cancellation checks | 834,785 | 120,582 |
| 42 | Reuse the IRC case map, fold the target once and stop at the match | 993,863 | 33,558 |
| 54 | Scan decimal offsets directly and build unsigned keys in one pass | 14,998 | 5,602.5 |
| 55 | Read torrent metadata with the same decoder | 25,679.5 | 14,862 |
| 56 | Count complete 64-bit words and the remaining bytes | 11,350 | 58.5 |
| 57 | Parse compact tracker responses with the same decoder | 18,393 | 12,372 |
| 60 | Resolve POSIX support once per tree and use the revised decoder | 6,056,694.5 | 3,996,604.5 |
| 61 | Render torrent info with the revised decoder | 107,121 | 85,771 |

Captured on Linux x86-64, AMD EPYC 9V74, OpenJDK 21.0.13.1,
Clojure CLI 1.12.5.1664 and Clojure 1.12.7. [Benchmark dependencies](deps.edn)
include H2 2.3.232, MINA SSHD SFTP 2.21.0 and ttorrent 1.5. Other comparisons
use data.json 2.5.1, SnakeYAML 2.7, TomlJ 1.1.1, ZXing 3.5.3, Commons Net
3.13.0 and Apache FtpServer 1.2.1 from the [workspace](../../clojure/deps.edn).

## Optional media launcher

For short-lived commands, compile the media namespace ahead of time. This
requires a fresh output directory and uses the local Maven cache. Rebuild
after changing sources or dependencies. Put `libs-archive`, `bsdtar`, `gzip`,
`ffmpeg` and `ffprobe` on PATH for the full Python 3 media suite.

```sh
work=$(mktemp -d)
bash benchmarks/clojure/build-media.sh "$work/aot"
python3 benchmarks/media.py clojure "$work/aot/media"
bash benchmarks/clojure/startup.sh
```

The current build packs the compiled classes into a JAR and calls the generated
main class directly with Serial GC and tier 1 compilation. On compatible JDKs
it also trains a local HotSpot class data sharing archive with no input file.
Each invocation still starts a fresh JVM. Rebuild when changing JDK or paths.
To test media with the one-process decoder, install the
[optional helper](../../docs/media.md#optional-low-latency-cli) and export
`LIBS_PREVIEW=1`.

The historical [startup samples](samples/startup.tsv) compare a fresh JVM loading source
to the compiled launcher with HotSpot compilation capped at tier 1. They include
process creation, the archive helper and output capture. One warm-up pair and
seven alternating pairs read the same 144 KiB ZIP member and check every byte.
Median time fell from 1.70 s to 0.80 s. This combines both launch changes and
excludes the one-off compilation step.
