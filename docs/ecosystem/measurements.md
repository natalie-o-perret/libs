# Comparisons with reproducible inputs

These observations use the [28 December 2026 checkout](https://github.com/natalie-o-perret/libs/tree/9719bff26b738986c2f1bf0fbec618474b4a6254).
The [inventory](README.md) also contains comparisons based on source and API
documentation. Only the cases below involved running the alternatives here.

## Reading one member of a ZIP

**Choose by failure policy.** When every member must pass the reader's checks
before any data is returned, the five `libs` interfaces enforce that policy.
For recovery of just the intact file, selective reading with `bsdtar` worked
on both damaged or disallowed inputs.

The [fixture generator](compare_zip.py) writes two uncompressed ZIP members.
The first contains bytes 0 through 255. In one variant the second path is
`../outside`. In another we change the second file's data without updating its
CRC. Each reader asks for the first member, by name for `bsdtar -xOf` and by
ordinal for `read PATH 0`. Neither command extracts files to disk.

| Second member | bsdtar exit | bsdtar stdout | Each libs CLI exit | Each libs CLI stdout |
| --- | ---: | ---: | ---: | ---: |
| Valid | 0 | 256 bytes | 0 | 256 bytes |
| Parent path | 0 | 256 bytes | 1 | 0 bytes |
| Wrong CRC | 0 | 256 bytes | 1 | 0 bytes |

All successful outputs matched the first member byte for byte. Blood, Clojure,
Gleam, Go and Roc all use the [same reader](../../tools/archive/main.c).
Both readers used libarchive 3.7.4 on Debian 13 with bsdtar 3.7.4. This
isolates a difference in how the tools select and check members. It says
nothing about speed, write operations, or detection of corruption in other
formats. Scanning everything also costs work on unrelated entries.

[Build libs-archive](../media.md#install-the-readers) and put it on PATH.
Install `libarchive-tools` for `bsdtar`. From the repository root, for Go run

```sh
out=$(mktemp -d)
(cd go/data && go build -o "$out/go-media" ./media/cmd/media)
python3 docs/ecosystem/compare_zip.py "$out/go-media"
```

The [media workflow](../../.github/workflows/media.yml) runs both the media
suite and this comparison for every language. For other languages use the
working directory, build steps and CLI arguments shown there. The script
prints the reference version, exit codes and byte counts. CI checks the valid
outputs and our whole-archive policy. Other versions of bsdtar can produce
different results for the two modified archives.

## Mapping 10000 integers in Go

**Use serial `seq` for the cheap case.** For the expensive operation, `pseq`
used far fewer allocations than [lo/parallel v1.53.0](https://pkg.go.dev/github.com/samber/lo@v1.53.0/parallel).
The latter had a slightly lower median time and the ranges overlapped.
These samples do not establish a general speed advantage for either library.

Each operation maps 0 through 9,999 in order to a result slice. Light means
`n*3+1`. Heavy means 500 iterations of `x = sqrt(x+1)` per element, starting
at `float64(n)`. The [benchmark](../../go/functionalish/pseq/vs_lo_bench_test.go)
includes conversion from slice to sequence and back for `seq` and `pseq`.
The parallel sequence materialises its input and splits work into chunks.
`lo/parallel` takes the slice directly and starts a goroutine per element.
The serial baseline uses the sequence API. A hand-written loop could differ.

| Work | Implementation | Median ns/op | Min to max ns/op | Median bytes/op | Median allocations/op |
| --- | --- | ---: | ---: | ---: | ---: |
| Light | seq | 72,856 | 68,103 to 107,440 | 357,648 | 20 |
| Light | pseq | 290,167 | 241,735 to 307,934 | 797,906 | 58 |
| Light | lo/parallel | 2,960,857 | 2,648,650 to 4,815,587 | 1,041,960 | 20,003 |
| Heavy | seq | 44,500,234 | 38,877,387 to 47,655,730 | 357,650 | 20 |
| Heavy | pseq | 11,552,840 | 10,088,642 to 14,261,074 | 798,059 | 58 |
| Heavy | lo/parallel | 11,137,438 | 10,087,377 to 13,698,791 | 1,044,600 | 20,008 |

Each column summarises seven runs per case on one shared Linux amd64 machine
reporting an AMD EPYC 9V74 80-Core Processor, Go 1.27.5 and four logical
processors for Go. Variation includes scheduling noise. See all
[42 observations](go-map.csv). CI recomputes the table from that snapshot.
To rerun from the repository root use

```sh
cd go/functionalish
GOWORK=off GOMAXPROCS=4 go test ./pseq -run '^$' \
  -bench '^BenchmarkVs_Map_.*_10k_' -benchmem -count=7 -benchtime=350ms -cpu=4
```
