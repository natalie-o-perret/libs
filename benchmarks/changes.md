# Effects of the code changes

Times are libs medians per operation. The baseline runs the same operations on [the original sources](https://github.com/natalie-o-perret/libs/commit/6bed53d11aa6cb8d01f25a4e215797e8a65e3753). Below 1 means less time after the change. Go 25 and 28 use the original APIs for the baseline and opt into new APIs afterwards. These runs were collected separately on a shared host. Use the linked samples to check variation. Small shifts and network timings can change direction.

See [reproduction instructions](README.md) and the language reports for comparisons against alternatives.

## Blood

[Before](blood/before.tsv) · [After](results/blood.tsv) · [Alternatives](results/blood.md)

| ID | Measured operation | Before | After | After / before |
| --- | --- | ---: | ---: | ---: |
| 14 | QR encode then read back text | 1.587 ms | 727.326 µs | 0.458× |
| 15 | QR render, verify minimum image size | 127.432 µs | 91.972 µs | 0.722× |
| 37 | Clip two printable rows to four cells | 540.2 ns | 88.1 ns | 0.163× |
| 54 | Count piece availability bits in 256 bytes | 1.807 µs | 175.5 ns | 0.0971× |

## Clojure

[Before](clojure/samples/before.tsv) · [After](clojure/samples/after.tsv) · [Alternatives](results/clojure.md)

| ID | Measured operation | Before | After | After / before |
| --- | --- | ---: | ---: | ---: |
| 01 | Increment numeric leaves in 32 records | 77.619 µs | 18.866 µs | 0.243× |
| 20 | Parallel bit counts over 1024 integers in order | 834.785 µs | 120.582 µs | 0.144× |
| 42 | Resolve final ASCII nick among 128 reservations | 993.863 µs | 33.558 µs | 0.0338× |
| 54 | Decode bencoded count and 1 KiB binary payload | 14.998 µs | 5.603 µs | 0.374× |
| 55 | Read torrent name, length and info hash from bytes | 25.680 µs | 14.862 µs | 0.579× |
| 56 | Count available pieces in a 1,024-bit field | 11.350 µs | 58.5 ns | 0.00515× |
| 57 | Parse tracker counts, interval and 8 compact IPv4 peers | 18.393 µs | 12.372 µs | 0.673× |
| 60 | Stage, publish, stat and remove 8 empty torrent files | 6.057 ms | 3.997 ms | 0.66× |
| 61 | Read single-file torrent and render the info command | 107.121 µs | 85.771 µs | 0.801× |

## Gleam

[Before](gleam/before.tsv) · [After](results/gleam.tsv) · [Alternatives](results/gleam.md)

| ID | Measured operation | Before | After | After / before |
| --- | --- | ---: | ---: | ---: |
| 02 | Classify 8 field names before anonymisation | 70.570 µs | 5.857 µs | 0.083× |
| 03 | Compact JSON array of 64 records | 184.613 µs | 57.102 µs | 0.309× |
| 08 | EAN-8 check digit and 67 modules | 17.538 µs | 2.680 µs | 0.153× |
| 09 | QR medium ECC to Boolean grid | 2.411 ms | 2.966 ms | 1.23× |
| 23 | Put and get a 4 KiB file in memory | 8.743 µs | 2.197 µs | 0.251× |
| 26 | Parse prefixed IRC PRIVMSG and trailing text | 11.102 µs | 2.985 µs | 0.269× |
| 27 | Client PING to PONG on established loopback stream | 35.867 µs | 28.587 µs | 0.797× |
| 29 | Server nickname validation for 8 candidates | 24.631 µs | 188.0 ns | 0.00763× |
| 30 | Latest 16 of 256 entries across two IRC channels | 763.135 µs | 7.832 µs | 0.0103× |
| 39 | Decode a bencoded list of 64 integers | 38.337 µs | 6.987 µs | 0.182× |
| 40 | Validate 4093-piece bitfield length and padding | 6.628 µs | 20.0 ns | 0.00302× |
| 41 | Single-file torrent name, length and v1 info hash | 16.441 µs | 8.826 µs | 0.537× |
| 44 | Read tracker interval and 12 compact peers | 7.027 µs | 5.127 µs | 0.729× |

## Go

[Before](go/before.tsv) · [After](results/go.tsv) · [Alternatives](results/go.md)

| ID | Measured operation | Before | After | After / before |
| --- | --- | ---: | ---: | ---: |
| 01 | GET path and three query fields to JSON | 4.027 µs | 2.777 µs | 0.69× |
| 10 | Randomise 16 hex IDs (8 distinct) | 19.951 µs | 4.092 µs | 0.205× |
| 20 | Cancellable fallible map of 1024 ints, success | 66.805 µs | 38.143 µs | 0.571× |
| 24 | Intersect two sets of 768 ints into a slice | 82.085 µs | 40.966 µs | 0.499× |
| 25 | Square 1024 map values into a new map | 106.626 µs | 47.533 µs | 0.446× |
| 28 | Validate 1024 ints and collect all 64 failures | 6.177 µs | 2.744 µs | 0.444× |
| 45 | Parse one iroffer XDCC pack notice in MiB | 725.2 ns | 156.9 ns | 0.216× |
| 46 | Apply channel mode flags and return active set | 843.1 ns | 574.2 ns | 0.681× |
| 48 | Read 8 unread messages from 500 for one device | 2.943 µs | 206.6 ns | 0.0702× |
| 50 | Encode a full SFTP v3 ATTRS reply | 232.1 ns | 197.6 ns | 0.851× |
| 51 | Client STAT over net.Pipe to pkg/sftp | 11.604 µs | 9.697 µs | 0.836× |
| 52 | Server STAT of a local file over net.Pipe | 10.322 µs | 9.286 µs | 0.9× |
| 53 | Open, read and close 4 KiB via SSH on loopback | 281.254 µs | 236.764 µs | 0.842× |
| 55 | Count set bits in 32768 piece positions | 6.547 µs | 408.3 ns | 0.0624× |

## Roc

[Before](roc/before.tsv) · [After](results/roc.tsv) · [Alternatives](results/roc.md)

| ID | Measured operation | Before | After | After / before |
| --- | --- | ---: | ---: | ---: |
| 19 | Base64 encode 3072 ASCII bytes | 6.678 µs | 4.641 µs | 0.695× |
| 27 | Insert text and filter ASCII controls | 827.6 ns | 101.0 ns | 0.122× |
| 28 | Clip two printable rows to four cells | 728.4 ns | 147.4 ns | 0.202× |
| 29 | Render red ANSI span, 12 columns | 230.1 ns | 93.7 ns | 0.407× |
