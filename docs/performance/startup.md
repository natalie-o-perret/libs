# Command startup and complete operations

All durations below are milliseconds. The [usage probe](../../benchmarks/startup.py) starts the same binary without media arguments or requests the Go generator's help. It includes argument parsing, printing the diagnostic and exiting. It cannot isolate lazy initialisation on a successful call. The actual comparator includes the entire original command, including process creation, output collection and any helper processes.

| Executable | Usage medians by pass | Median |
| --- | --- | --- |
| Blood media | 0.735 / 0.724 / 0.719 / 0.647 / 0.656 / 0.661 | 0.69 |
| Clojure media | 244.343 / 245.753 / 246.315 / 216.226 / 213.385 / 215.381 | 230.28 |
| Gleam media | 115.489 / 114.465 / 114.342 / 161.443 / 156.535 / 149.438 | 132.46 |
| Go media | 0.813 / 0.953 / 0.948 / 1.569 / 2.479 / 2.560 | 1.26 |
| goapi-gen | 1.892 / 1.793 / 1.927 / 2.720 / 2.720 / 2.724 | 2.32 |
| Roc media | 0.658 / 0.742 / 0.655 / 0.671 / 0.647 / 0.636 | 0.66 |

## All 29 CLI comparisons

Each time column is the median across run medians. Original and latest timings use different hosts. For the ratio and outcome use the six within-run comparisons. No launch cost is subtracted.

| ID | Task | Original libs | Latest libs | Reference | Latest reference | Ratios | Outcome |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Blood 16 | CLI PNG to 256x192 RGB24 | 164.254 | 37.949 | FFmpeg | 51.590 | 0.729 / 0.720 / 0.725 / 0.735 / 0.744 / 0.746 | Lower |
| Blood 17 | CLI FFV1 Matroska to 256x192 RGB24 | 177.215 | 40.160 | FFmpeg | 54.562 | 0.732 / 0.726 / 0.747 / 0.749 / 0.724 / 0.750 | Lower |
| Blood 18 | CLI one second stereo WAV to PCM16 | 188.428 | 45.086 | FFmpeg | 61.008 | 0.724 / 0.737 / 0.722 / 0.734 / 0.741 / 0.750 | Lower |
| Blood 19 | CLI read only ZIP member (144 KiB) | 4.117 | 4.089 | bsdtar | 3.338 | 1.274 / 1.219 / 1.216 / 1.279 / 1.220 / 1.232 | Higher |
| Blood 20 | CLI decompress gzip (144 KiB) | 4.462 | 4.075 | gzip -dc | 1.373 | 2.975 / 3.078 / 3.145 / 2.786 / 2.870 / 2.855 | Higher |
| Clojure 10 | CLI PNG to 256x192 RGB24 | 970.019 | 259.375 | FFmpeg | 45.435 | 5.756 / 5.758 / 5.803 / 5.436 / 5.543 / 5.636 | Higher |
| Clojure 11 | CLI one second stereo WAV to PCM16 | 859.332 | 265.241 | FFmpeg | 54.819 | 5.023 / 4.945 / 5.017 / 4.647 / 4.744 / 4.709 | Higher |
| Clojure 12 | CLI FFV1 Matroska to 256x192 RGB24 | 941.926 | 257.598 | FFmpeg | 47.745 | 5.502 / 5.573 / 5.499 / 5.243 / 5.248 / 5.267 | Higher |
| Clojure 13 | CLI read only ZIP member (144 KiB) | 652.513 | 243.664 | bsdtar | 2.969 | 79.959 / 75.837 / 82.737 / 84.713 / 81.096 / 85.001 | Higher |
| Clojure 14 | CLI decompress gzip (144 KiB) | 625.472 | 243.235 | gzip -dc | 1.346 | 187.664 / 192.055 / 192.684 / 182.944 / 191.888 / 168.804 | Higher |
| Gleam 10 | CLI PNG codec and dimensions | 258.189 | 147.904 | ffprobe | 37.466 | 3.956 / 3.998 / 3.922 / 4.059 / 3.997 / 3.928 | Higher |
| Gleam 11 | CLI PNG to 256x192 RGB24 | 315.844 | 146.510 | FFmpeg | 38.274 | 3.862 / 3.788 / 3.758 / 3.858 / 3.831 / 3.884 | Higher |
| Gleam 12 | CLI one second stereo WAV to PCM16 | 364.136 | 152.841 | FFmpeg | 45.742 | 3.321 / 3.346 / 3.327 / 3.323 / 3.296 / 3.358 | Higher |
| Gleam 13 | CLI FFV1 Matroska to 256x192 RGB24 | 360.778 | 147.502 | FFmpeg | 39.730 | 3.634 / 3.653 / 3.639 / 3.669 / 3.771 / 3.776 | Higher |
| Gleam 14 | CLI read only ZIP member (144 KiB) | 191.900 | 131.622 | bsdtar | 2.337 | 54.561 / 55.776 / 54.881 / 53.895 / 54.119 / 57.763 | Higher |
| Gleam 15 | CLI decompress gzip (144 KiB) | 185.197 | 130.373 | gzip -dc | 1.158 | 120.204 / 103.251 / 119.269 / 124.681 / 114.360 / 113.917 | Higher |
| Go 02 | CLI generate and read one GET spec (3.1 vs 2.0) | 112.240 | 82.166 | swag | 44.990 | 2.022 / 1.651 / 1.994 / 1.989 / 1.971 / 1.953 | Higher |
| Go 13 | CLI PNG codec and dimensions | 83.834 | 21.440 | ffprobe | 38.654 | 0.567 / 0.551 / 0.544 / 0.557 / 0.581 / 0.577 | Lower |
| Go 14 | CLI PNG to 256x192 RGB24 | 145.916 | 21.678 | FFmpeg | 39.726 | 0.524 / 0.524 / 0.534 / 0.558 / 0.555 / 0.545 | Lower |
| Go 15 | CLI one second stereo WAV to PCM16 | 175.140 | 27.932 | FFmpeg | 47.901 | 0.551 / 0.566 / 0.577 / 0.592 / 0.588 / 0.589 | Lower |
| Go 16 | CLI FFV1 Matroska to 256x192 RGB24 | 142.146 | 23.445 | FFmpeg | 41.815 | 0.547 / 0.550 / 0.551 / 0.565 / 0.570 / 0.568 | Lower |
| Go 17 | CLI read only ZIP member (144 KiB) | 6.168 | 3.819 | bsdtar | 2.360 | 1.558 / 1.613 / 1.588 / 1.716 / 1.680 / 1.640 | Higher |
| Go 18 | CLI decompress gzip (144 KiB) | 4.339 | 3.783 | gzip -dc | 1.065 | 3.089 / 3.284 / 3.355 / 3.739 / 3.744 / 3.739 | Higher |
| Roc 20 | CLI PNG codec and dimensions | 77.367 | 18.103 | ffprobe | 32.039 | 0.558 / 0.566 / 0.578 / 0.554 / 0.562 / 0.565 | Lower |
| Roc 21 | CLI PNG to 256x192 RGB24 | 153.350 | 18.887 | FFmpeg | 32.940 | 0.598 / 0.561 / 0.572 / 0.551 / 0.595 / 0.566 | Lower |
| Roc 22 | CLI one second stereo WAV to PCM16 | 163.105 | 21.977 | FFmpeg | 37.260 | 0.597 / 0.613 / 0.598 / 0.581 / 0.583 / 0.580 | Lower |
| Roc 23 | CLI FFV1 Matroska to 256x192 RGB24 | 149.368 | 19.429 | FFmpeg | 33.820 | 0.562 / 0.576 / 0.622 / 0.573 / 0.571 / 0.567 | Lower |
| Roc 24 | CLI read only ZIP member (144 KiB) | 5.007 | 3.327 | bsdtar | 3.139 | 1.022 / 1.102 / 1.043 / 1.061 / 1.048 / 1.059 | Higher |
| Roc 25 | CLI decompress gzip (144 KiB) | 5.509 | 3.156 | gzip -dc | 0.907 | 3.511 / 3.861 / 3.484 / 3.410 / 3.696 / 3.517 | Higher |

The [optional libav reader](../media.md#optional-low-latency-cli) is enabled for both follow-up series. The five media programs still start their own runtime. Image and video commands can avoid an additional probe process. Archive commands still scan the entire archive before releasing an entry. Single-member gzip has very little work to amortise that cost. The Clojure runs use a packaged main class with JVM class sharing where available. The Go generator checks types and dependency exports even on the single-query path.

## Same-host launch comparison

These are extra measurements against the previous configuration on one Linux x86-64 AMD EPYC 9V74 host. They do not enter the alternative comparison. Each row has seven alternating pairs after a warm-up in each of three runs. Both sides start fresh processes and validate the output. Lower pairs count how often the new configuration was quicker.

| ID | Task | Previous ms | Current ms | Ratios | Lower pairs | Outcome |
| --- | --- | --- | --- | --- | --- | --- |
| Go 02 | Generate and read one spec | 111.262 | 98.583 | 0.886 / 1.064 / 0.909 | 13/21 | Mixed |
| Blood 16 | PNG | 185.929 | 49.183 | 0.277 / 0.242 / 0.266 | 21/21 | Lower |
| Blood 17 | FFV1 | 216.437 | 55.836 | 0.282 / 0.246 / 0.258 | 21/21 | Lower |
| Blood 18 | WAV | 215.974 | 65.615 | 0.290 / 0.332 / 0.314 | 21/21 | Lower |
| Blood 19 | ZIP | 4.594 | 4.345 | 1.040 / 1.215 / 0.899 | 13/21 | Mixed |
| Blood 20 | gzip | 4.076 | 4.552 | 0.906 / 1.057 / 1.136 | 9/21 | Mixed |
| Clojure 10 | PNG | 861.092 | 292.859 | 0.328 / 0.345 / 0.356 | 21/21 | Lower |
| Clojure 11 | WAV | 815.490 | 300.109 | 0.375 / 0.329 / 0.368 | 21/21 | Lower |
| Clojure 12 | FFV1 | 876.526 | 308.561 | 0.352 / 0.383 / 0.351 | 21/21 | Lower |
| Clojure 13 | ZIP | 573.705 | 272.992 | 0.399 / 0.485 / 0.476 | 21/21 | Lower |
| Clojure 14 | gzip | 602.060 | 297.305 | 0.526 / 0.403 / 0.500 | 21/21 | Lower |
| Gleam 10 | PNG info | 303.093 | 240.205 | 0.843 / 0.712 / 0.912 | 17/21 | Lower |
| Gleam 11 | PNG | 382.825 | 240.921 | 0.629 / 0.524 / 0.635 | 20/21 | Lower |
| Gleam 12 | WAV | 410.662 | 233.096 | 0.594 / 0.551 / 0.663 | 20/21 | Lower |
| Gleam 13 | FFV1 | 361.864 | 242.477 | 0.627 / 0.745 / 0.720 | 19/21 | Lower |
| Gleam 14 | ZIP | 188.887 | 251.297 | 0.950 / 1.239 / 1.451 | 6/21 | Mixed |
| Gleam 15 | gzip | 216.376 | 215.750 | 0.966 / 1.014 / 1.100 | 10/21 | Mixed |
| Go 13 | PNG info | 86.088 | 39.137 | 0.455 / 0.446 / 0.432 | 21/21 | Lower |
| Go 14 | PNG | 163.538 | 42.443 | 0.269 / 0.249 / 0.287 | 21/21 | Lower |
| Go 15 | WAV | 194.681 | 54.032 | 0.363 / 0.263 / 0.324 | 21/21 | Lower |
| Go 16 | FFV1 | 165.695 | 48.469 | 0.300 / 0.278 / 0.250 | 21/21 | Lower |
| Go 17 | ZIP | 5.217 | 4.865 | 0.933 / 0.828 / 0.893 | 17/21 | Lower |
| Go 18 | gzip | 5.131 | 5.786 | 1.128 / 0.937 / 0.853 | 12/21 | Mixed |
| Roc 20 | PNG info | 89.668 | 40.751 | 0.447 / 0.517 / 0.512 | 21/21 | Lower |
| Roc 21 | PNG | 176.726 | 43.702 | 0.277 / 0.234 / 0.299 | 21/21 | Lower |
| Roc 22 | WAV | 186.961 | 54.217 | 0.290 / 0.309 / 0.279 | 21/21 | Lower |
| Roc 23 | FFV1 | 166.942 | 45.145 | 0.276 / 0.270 / 0.265 | 21/21 | Lower |
| Roc 24 | ZIP | 6.192 | 6.805 | 1.099 / 0.994 / 1.132 | 8/21 | Mixed |
| Roc 25 | gzip | 6.282 | 6.316 | 1.006 / 1.388 / 1.043 | 7/21 | Higher |

Across the 29 CLI workloads, 21 had a lower median on all three runs, 1 had a higher one on all three and 7 were mixed. Both time columns show the median of the three run medians.

### Repeat the paired experiment

Use [cli_pairs.py](cli_pairs.py) with two absolute directories on the same host. Both must contain `goapi-gen`, `libs-archive` and the five executable commands `blood-media`, `clojure-media`, `gleam-media`, `go-media` and `roc-media`. Build the previous Go generator and C archive reader from revision `c3462b4`, and the current pair from PR 17. Use `go build -buildvcs=false` and `cc -std=c11 -O2` for both variants. Put `libs-preview` from PR 17 in the current directory.

The same media executables run with LIBS_PREVIEW=0 and 1. For Clojure use the two [launcher](../../benchmarks/clojure/build-media.sh) revisions on the same source, with the original compiler directory and clojure.main on the previous side, and the packaged class with CDS on the current side. Use the same JDK and cache. Use `+S 2:2 +A 1` for both Gleam launches. This compares configurations together, including the effect of the JVM launcher on archive reads. The preview helper is bypassed for archive reads. The local machine used FFmpeg 7, while the CI jobs used FFmpeg 6. Host activity was uncontrolled. Small differences need more runs.

```sh
for pass in 1 2 3; do
  for tool in goapi-gen blood clojure gleam go roc; do
    python3 -B docs/performance/cli_pairs.py "$tool" /tmp/previous /tmp/current > "$tool-$pass.tsv"
  done
done
```
