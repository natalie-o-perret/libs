# Go workload comparisons

Run from the repository root with Go 1.27 or newer. The first run downloads
dependencies. Network workloads use loopback or in-memory channels.

```sh
bash benchmarks/go/run.sh
bash benchmarks/go/run.sh 01 10 24 48 53 55
bash benchmarks/go/baseline.sh
```

[go.tsv](../results/go.tsv) combines the 54 Go cases from the
[component inventory](../../docs/ecosystem/go.md) with six cases from the shared
[media suite](../media.py), numbered 13 to 18.
[before.tsv](before.tsv) contains the 14 cases affected by library changes.
For these cases [baseline.sh](baseline.sh) uses a Go build overlay to substitute
the 12 original source files from commit
`6bed53d11aa6cb8d01f25a4e215797e8a65e3753`. This requires Git history and Python
3. Dependencies stay fixed. For the two new APIs the baseline calls the old
equivalents. ID 25 uses `ToMap()` before and `ToMapWithCapacity(len(dict))`
after, matching the reference's capacity hint. ID 28 uses
`Traverse(...).UnwrapErrors()` before and `CollectErrors(...)` after.

## Method

The recorded runs used Go 1.27.5, Linux amd64, an AMD EPYC 9V74 and
`GOMAXPROCS=4`. [go.mod](go.mod) pins the comparison libraries and tools.
The eight repository modules resolve to the local checkout. The Go workspace
is disabled. No benchmark dependencies are added to the libraries.

[main.go](main.go) compares outputs before timing, warms each side separately
and calibrates batches to roughly 25 ms. A slower operation can take a full
sample by itself. Each round measures both sides in alternating order. Every
call goes through a function value and the final result of each batch stays live
through the timer. Samples include allocation, garbage collection and any OS
scheduling delays. TSV columns are the two-digit inventory ID, workload,
alternative, eight libs measurements and eight alternative measurements.
Each measurement is elapsed nanoseconds divided by operations in that batch.

### What the comparisons cover

- [API](api.go) uses the same successful HTTP requests and checks response
  bodies, status and relevant headers. The CLI case runs both built tools on
  [one fixture](fixture/main.go), writes and reads a JSON file and includes
  process startup. OpenAPI 3.1 and Swagger 2.0 differ. The check resolves the
  success schema and compares endpoint, summary, title, version and field type.
- [Data](data.go) includes direct calls to the libraries behind the wrappers.
  Small differences here can be noise. The native clone handles acyclic inputs
  without path callbacks. Random hex replacements are checked for length,
  syntax, change and repeated-ID consistency. The reference knows the ID shape
  and the table reference knows the columns.
- [Collections](functional.go) measures pipelines on materialised inputs.
  Set order is normalised outside timing. The cancellable map exercises success
  and the validation case reports all failures. The loop references only
  implement those paths. The immutable append reads the new final item.
- [SQL](sql.go) uses one in-memory modernc SQLite connection with 32 rows.
  Both sides run the same statements and consume the same rows or counts.
- [FTP](ftp.go) reuses authenticated control connections for RETR and opens
  a fresh data connection for each operation. Both clients use the same
  server. Implicit FTPS verifies a local certificate and protects data.
  The dispatch reference only handles NOOP.
- [IRC](irc.go) measures individual protocol operations. The running ircb
  process forwards one untagged message over two TCP connections. The
  reference relays bytes without IRC parsing or session management. The
  history reference copies the unread suffix from a locked, ordered slice.
- [SFTP](sftp.go) varies the client and server separately over pipes.
  Case 53 uses the sftpd executable and a separate read-only pkg/sftp server
  process with the same verified host key and client. SSH authentication,
  daemon startup and fixture creation happen outside timing.
- [BitTorrent](torrent.go) uses a local HTTP tracker and a TCP seed for the
  download. Each side announces, handshakes, receives a piece, verifies its
  digest, writes the bytes and announces completion. The reference uses
  anacrolix codecs for a single peer and piece without scheduling or retries.

## Before and after

Medians in ns/op, rounded to the nearest integer. The two runs were separate.
Small differences, especially socket timings, need repeating on a quiet host.

| ID | Change | Before | After |
| --- | --- | ---: | ---: |
| 01 | Parse query parameters once per request | 4,027 | 2,777 |
| 10 | Scan hex IDs and batch the random reads | 19,951 | 4,092 |
| 20 | Check cancellation without repeated cause lookups | 66,805 | 38,143 |
| 24 | Cap the initial intersection allocation | 82,085 | 40,966 |
| 25 | Preallocate the result map with a capacity hint | 106,626 | 47,533 |
| 28 | Collect validation errors without retaining successes | 6,177 | 2,744 |
| 45 | Parse plain pack notices before the regexp fallback | 725 | 157 |
| 46 | Reserve bounded space for IRC mode changes | 843 | 574 |
| 48 | Copy only the unread suffix of the history ring | 2,943 | 207 |
| 50 | Write an SFTP frame in one call | 232 | 198 |
| 51 | Client STAT with the same framing change | 11,604 | 9,697 |
| 52 | Server STAT with the same framing change | 10,322 | 9,286 |
| 53 | SSH file read with the same framing change | 281,254 | 236,764 |
| 55 | Count bits by machine word and handle the tail | 6,547 | 408 |

The intersection case has 512 shared elements. The initial capacity is capped
at 1,024 entries to limit the cost of sparse intersections. ID 48 reads eight
messages from a backlog of 500. The benefit varies with the cursor position.
