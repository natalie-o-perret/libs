# Component benchmarks

Each of the 293 rows in the [ecosystem inventory](../docs/ecosystem/README.md)
has one executable comparison. Open the language report to see **what was
timed**, the actual alternative, both medians, their ratio and whether the
observed ranges overlap. The [code changes](changes.md) have a separate
comparison with the previous implementation.

<!-- start counts -->
| Language | Cases | Lower libs median | Higher libs median | Equal | Overlapping ranges | Lower both times | Higher both times | Samples |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| [Blood](results/blood.md) | 67 | 55 | 12 | 0 | 10 | 55 | 11 | [First](results/blood.tsv) · [Repeat](repeat/blood.tsv) |
| [Clojure](results/clojure.md) | 61 | 11 | 50 | 0 | 26 | 7 | 47 | [First](results/clojure.tsv) · [Repeat](repeat/clojure.tsv) |
| [Gleam](results/gleam.md) | 44 | 9 | 35 | 0 | 16 | 7 | 34 | [First](results/gleam.tsv) · [Repeat](repeat/gleam.tsv) |
| [Go](results/go.md) | 60 | 22 | 38 | 0 | 42 | 12 | 32 | [First](results/go.tsv) · [Repeat](repeat/go.tsv) |
| [Roc](results/roc.md) | 61 | 50 | 11 | 0 | 19 | 49 | 10 | [First](results/roc.tsv) · [Repeat](repeat/roc.tsv) |
<!-- end counts -->

The last two count columns compare both runs. The other counts use the
first run. Overlap can occur in either median column. We repeated the original
291 comparisons from the top-level launcher. In both runs, libs had the
lower median in 128 cases and the higher median in 134. The other 29
changed direction. In 68 cases every libs sample exceeded every alternative
sample within each of the two runs. All 29 measurements labelled CLI had
higher libs medians on both runs.

Different rows exercise different work. Do not rank the languages or average
the ratios. Some alternatives are direct calls into the same underlying
dependency. Others are short recipes implementing only the named operation.
The wider survey can list several tools or APIs for a component. Only the
alternative shown in the results was measured. For instance, the QR case
does not measure Data Matrix, and rendering an HTML template does not run
a browser. These are elapsed-time comparisons. They do not measure peak
memory, throughput under sustained load or general protocol conformance.

The original snapshot covers fixes in [PR 14](https://github.com/natalie-o-perret/libs/pull/14).
The measured source tree is `620d7634ba9d6c4854ea59c11920e153dfa3ff72`.
An Actions run measures its own checkout and records that revision.

### Separate Git measurements

Blood 66 and 67 were added after the original 291 cases. The
[driver](bgit.py) compares two copies of a bare repository with one commit.
Each invocation of `bgit branch` or `git branch` creates a fresh branch at
HEAD. The driver checks every resulting object ID outside the timer. The
`show` case reads a loose 64 KiB blob containing 256 repetitions of the
byte values 0 through 255. Both outputs must match it exactly.

Both runs used Linux x86-64 on a shared AMD EPYC 9V45 host, Blood 0.0.19
with `BLOOD_CPU=generic`, LLVM 19, Git 2.56.1 and CPython 3.12.16.
Each pass launched fresh processes in alternating order, discarded one
warm-up pair and kept seven pairs. Process launch and output capture are
included. Run the following from the repository root with Git on PATH.

```sh
tool=$(mktemp -d)/bgit
(cd blood && BLOOD_CPU=generic blood build bgit.cli.main --release -o "$tool")
python3 -B benchmarks/bgit.py "$tool"
python3 -B benchmarks/bgit.py "$tool"
```

These samples come from a different host and a later code revision.
They do not change the [original performance study](../docs/performance/README.md).

## What changed and where time remains

- Across [44 before and after cases](changes.md), 43 library medians fell.
  Gleam QR took longer in the later run, as did its glqr reference. Their
  ranges overlap. A 4 KiB Gleam FTP transfer exposed the control-line cap
  on a data socket. The previous version could not complete that fixture.
- Go's eight-message IRC replay now copies only the unread suffix. Clojure
  avoids repeated nickname normalisation and per-element cancellation work
  when there is no token. Gleam checks padding directly. Blood usually reads a
  QR symbol in one native pass. Roc clips printable ASCII without building
  strings for each scalar. The individual changes have different effects.
- Starting a new JVM or BEAM VM dominates many small files. Even with
  [ahead-of-time compilation](clojure/README.md#optional-media-launcher),
  opening 144 KiB of gzip in a fresh Clojure process took about 637 ms
  against 1.8 ms for gzip. For a one-off extraction this favours the direct
  tool. The experiment says nothing about a long-lived application.
- Typed SQL, general parsers, connection management and file publication can
  do more work than a direct query, fixture-specific parser, bare socket or
  file move. Keep the validation, resource limits and protocol checks when
  comparing these paths. Blood's verified FTPS login and Roc's torrent
  parsing still cost more than their references on these inputs.

## Reproduce a run

The [Actions workflow](../.github/workflows/benchmarks.yml) installs the
toolchains on Ubuntu 24.04, executes all five suites, validates the case IDs
and uploads three full TSVs, reports and host details per language. Use **Actions → Ecosystem benchmarks → Run
workflow** or change the benchmark sources in a pull request. Ordinary PRs
verify the checked-in evidence offline. CI checks the outputs and coverage.
There is no speed threshold on shared runners.

From the repository root, use Bash on Linux x86-64, Python 3.12, a C compiler,
FFmpeg and ffprobe, gzip, libarchive development files, bsdtar and OpenSSL.
Install the [libav development packages](../docs/media.md#optional-low-latency-cli)
for the current CLI configuration. The runner enables `LIBS_PREVIEW=1` by
default. Set it to 0 for the original FFmpeg path. The historical snapshots
below predate this change and the class archive used by the Clojure launcher.
Install the selected language tools as in the workflow. The first run fetches
dependencies. All timed network fixtures use loopback or in-memory transports.
Use an idle machine on mains power and repeat whole runs before drawing
conclusions from close timings.

```sh
# Blood and Roc use Python alternatives in a separate environment.
python3 -m venv benchmarks/.venv
. benchmarks/.venv/bin/activate
python3 -m pip install -r benchmarks/requirements.txt

# With the corresponding toolchain installed, select any of the five.
lang=go
bash benchmarks/run.sh "$lang" > "$lang.tsv"
python3 benchmarks/report.py --validate "$lang" "$lang.tsv" --markdown > "$lang-results.md"

# CI runs three independent passes in sequence on the same host.
mkdir results
BENCH_RESULTS="$PWD/results" bash benchmarks/run.sh "$lang"
```

Each three-pass run also records a separate `-usage.tsv` per pass.
[Startup probes](startup.py) launch the same executables with no media
arguments or with `goapi-gen -h`. They check the expected usage diagnostic
and exit code after one warm-up and keep seven wall times in nanoseconds.
This is a proxy for launch, argument handling and shutdown. It includes
error formatting for media and omits work loaded lazily when opening a file.
The full comparisons always include startup, with no subtraction.

The snapshot was collected on a shared Linux x86-64 AMD EPYC 9V74 host,
with CPython 3.12.16, FFmpeg 6.1.1, bsdtar 3.7.4 and gzip 1.13. It combines
suite runs and targeted reruns after changes. The repeat used full runs
of each language on the same host, with some jobs running concurrently.
These two observations of each workload are a check on sensitivity to load.
Record the revision, operating
system, CPU and runtime versions with fresh results. Timings vary with
scheduling, caches, JIT compilation and garbage collection.

| Suite | Runtime and prerequisites | Driver and comparison details |
| --- | --- | --- |
| Blood | 0.0.19, Clang, LLD and ZXing-C++ with its C API. Use the pinned revision and compiler wrapper from the workflow. | [Driver](blood/main.blood), [extra references](blood_ref.py) |
| Clojure | CLI 1.12.5.1664, OpenJDK 21, keytool and POSIX filesystem | [JVM method](clojure/README.md) |
| Gleam | 1.19.0, Erlang/OTP 29, rebar3, SQLite and ssh-keygen | [BEAM method](gleam/README.md) |
| Go | Go 1.27.5, GOMAXPROCS=4 | [Modules and method](go/README.md) |
| Roc | 0.1.0, basic-cli 0.28.1 and the [native TLS prerequisites](../roc/protocols/irc/native/build.sh) including Rust 1.97.1, musl and llvm-tools-preview | [Driver](roc/main.roc), [data and UI](roc/Documents.roc), [protocols](roc/Protocols.roc) |

## What a sample means

A TSV row contains the two-digit inventory ID, operation, reference name,
then two comma-separated series of nanoseconds per operation, libs first.
Each side uses the same fixture within a pair. The drivers warm up and alternate
order. Timing includes allocations and scheduling during the operation.
Workloads with different representations compare the specified projection,
such as returned bytes, selected fields, normalised records or a validity
predicate. Each runner rejects failed checks. See the language-specific
methods for the number of iterations and where it checks results.

- The [shared native runner](native.py) uses runtime arguments, an optimised
  Blood or Roc executable and [CPython alternatives](reference.py). Each
  executable computes an untimed result before the timed loop and consumes
  result lengths during the loop. Python checks the projected result against
  the reference. Startup, argument parsing and communication are outside
  the timers. A 16-operation calibration targets 4 ms per batch, bounded
  to 5 through 200,000 calls, with seven recorded pairs. Python interpreter,
  extension and call overhead are part of these comparisons. A Python recipe
  measures a different runtime from a compiled native API.
- Blood's masking case checks that the identifier changed. The schema case
  on Blood and Roc uses an explicit example. Its reference extracts the
  example. The IRC cases query one piece of session state or produce specific
  lines. The tracker case checks the interval and the piece case checks a
  digest. The library may also initialise state, handle extra fields, copy
  data or validate the input. The Python QR binding and Blood C adapter use
  different releases of ZXing-C++.
- [Loopback listeners](listeners.py) time a complete client operation after
  setup, with local certificates and peer verification. [Media commands](media.py)
  include process creation, intermediate tools and output capture. They
  compare decoded pixels, audio samples, file bytes or the named metadata
  fields. The direct decoders omit the wrapper's preflight checks. Both
  drivers discard one warm-up pair and keep seven pairs. Go, Gleam and
  Clojure in-process drivers keep eight pairs per operation.

## Reproduce the baseline and check coverage

Fetch the history containing `6bed53d` for the earlier implementations.
Use the same dependencies as the current run. Go 25 and 28 compare existing
APIs with new opt-in helpers. Clojure's [startup comparison](clojure/startup.sh)
is independent of the in-process cases.

```sh
bash benchmarks/baseline-native.sh blood > blood-before.tsv
bash benchmarks/baseline-native.sh roc > roc-before.tsv
bash benchmarks/clojure/baseline.sh > clojure-before.tsv
bash benchmarks/gleam/baseline.sh > gleam-before.tsv
bash benchmarks/go/baseline.sh > go-before.tsv

python3 docs/ecosystem/check.py
python3 benchmarks/test_report.py
python3 benchmarks/report.py --check
```

IDs follow the component order under the package headings in each inventory.
When adding or moving a component, review the driver mapping, run the affected
cases and refresh both TSV files, including any corresponding baseline. Run
`python3 benchmarks/report.py` to regenerate the tables. Review the diff
for renamed workloads, changed references or missing comparisons.
