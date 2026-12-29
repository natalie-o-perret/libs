# The 29 comparisons that changed direction

These are exactly the rows whose first two medians fell on opposite sides of the reference. A ratio above 1 means libs took longer. The six latest observations come from fresh suite processes on two runners per language. The two original runs are in [all comparisons](cases.md).

## Within-run checks

Count individual pairs with lower libs time. For each run, split pairs by which implementation went first and take the median paired ratio in each half. The two order columns below are medians across those runs. A reversal can arise by chance with three or four pairs per half. The spread is the median absolute deviation of all paired ratios divided by their median. The overlap count uses the untrimmed time ranges in each of the six runs.

| ID | Task | Latest ratios | Outcome | Lower pairs | libs first | Reference first | Spread | Overlap |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Blood 47 | Loopback FTP login and NOOP | 0.544 / 0.456 / 0.680 / 0.591 / 0.691 / 0.673 | Lower | 42/42 | 0.645 | 0.586 | 11.3% | 0/6 |
| Clojure 18 | Linear search for a match at index 999 | 0.704 / 0.630 / 0.658 / 0.671 / 0.621 / 0.658 | Lower | 48/48 | 0.658 | 0.648 | 3.4% | 0/6 |
| Clojure 23 | Prepare and fetch 64 H2 rows into maps | 1.204 / 1.377 / 1.296 / 1.176 / 1.112 / 1.221 | Higher | 2/48 | 1.311 | 1.228 | 9.3% | 4/6 |
| Clojure 28 | Generate eight OpenAPI paths and atomically replace file | 1.126 / 1.233 / 1.241 / 1.219 / 1.263 / 1.196 | Higher | 1/48 | 1.190 | 1.255 | 6.6% | 3/6 |
| Clojure 33 | Download 4 KiB via passive loopback FTP | 1.000 / 1.000 / 1.000 / 1.000 / 1.000 / 1.000 | Lower | 27/48 | 1.000 | 1.000 | 0.1% | 6/6 |
| Clojure 34 | Explicit FTPS loopback login, binary mode and logout | 1.000 / 1.002 / 1.004 / 1.003 / 1.000 / 0.999 | Mixed | 19/48 | 1.001 | 1.003 | 0.5% | 6/6 |
| Clojure 50 | Client STAT size over established SSH, same SFTP v3 daemon | 1.142 / 1.042 / 1.130 / 1.228 / 0.975 / 1.097 | Mixed | 15/48 | 1.114 | 1.031 | 8.3% | 6/6 |
| Clojure 55 | Read torrent name, length and info hash from bytes | 0.788 / 0.991 / 0.723 / 0.869 / 0.973 / 0.869 | Lower | 40/48 | 0.846 | 0.873 | 11.8% | 6/6 |
| Gleam 22 | FTPS verified TLS handshake and greeting on loopback | 0.994 / 1.001 / 1.024 / 1.018 / 0.996 / 1.016 | Mixed | 24/48 | 1.012 | 1.005 | 2.2% | 6/6 |
| Gleam 24 | Read a 4 KiB file from a warmed local directory | 0.839 / 0.818 / 0.862 / 0.934 / 0.910 / 0.790 | Lower | 48/48 | 0.849 | 0.841 | 6.2% | 1/6 |
| Gleam 43 | Assemble and verify two reversed 16 KiB blocks | 1.015 / 1.013 / 1.020 / 1.008 / 1.009 / 1.009 | Higher | 2/48 | 1.013 | 1.010 | 0.3% | 3/6 |
| Go 04 | Serve embedded Swagger CSS in memory | 0.967 / 0.978 / 1.004 / 1.032 / 0.990 / 0.897 | Mixed | 24/48 | 0.932 | 1.010 | 5.6% | 6/6 |
| Go 07 | Decode 16 YAML mappings | 1.001 / 0.988 / 0.994 / 1.005 / 1.006 / 0.984 | Mixed | 29/48 | 1.008 | 0.996 | 2.1% | 6/6 |
| Go 08 | Reformat 16 TOML tables | 0.997 / 1.003 / 1.004 / 1.001 / 1.005 / 1.002 | Mixed | 18/48 | 1.001 | 1.002 | 1.5% | 6/6 |
| Go 09 | Decode 16 XML records | 0.997 / 1.005 / 1.004 / 0.998 / 1.007 / 0.997 | Mixed | 24/48 | 0.999 | 1.004 | 1.4% | 6/6 |
| Go 19 | Lazy filter and square 1024 ints to slice | 1.020 / 0.984 / 1.005 / 1.038 / 1.035 / 1.052 | Mixed | 20/48 | 1.001 | 1.044 | 3.6% | 6/6 |
| Go 22 | Eager square of 1024 ints | 1.026 / 1.008 / 1.009 / 0.979 / 0.953 / 0.985 | Mixed | 27/48 | 1.002 | 0.997 | 2.4% | 6/6 |
| Go 30 | Sum 1024 add, square and halve pipelines | 1.287 / 1.285 / 1.285 / 1.360 / 1.359 / 1.363 | Higher | 0/48 | 1.321 | 1.321 | 2.4% | 0/6 |
| Go 32 | Select 32 SQLite rows to typed slice | 0.878 / 0.873 / 0.874 / 0.841 / 0.836 / 0.762 | Lower | 48/48 | 0.852 | 0.866 | 2.6% | 1/6 |
| Go 35 | Parse one FTP completion reply | 0.216 / 0.203 / 0.203 / 0.216 / 0.256 / 0.228 | Lower | 48/48 | 0.214 | 0.217 | 5.4% | 0/6 |
| Go 37 | Implicit FTPS RETR 4 KiB with PROT P | 1.029 / 1.050 / 1.034 / 1.072 / 1.025 / 1.024 | Higher | 7/48 | 1.030 | 1.037 | 2.1% | 6/6 |
| Go 49 | Read ircd TOML file with explicit server values | 1.013 / 0.982 / 0.995 / 0.965 / 1.002 / 0.994 | Mixed | 30/48 | 0.995 | 0.993 | 1.6% | 6/6 |
| Go 51 | Client STAT over net.Pipe to pkg/sftp | 1.006 / 1.006 / 0.992 / 1.008 / 1.003 / 1.013 | Mixed | 20/48 | 1.001 | 1.007 | 1.6% | 6/6 |
| Go 53 | Open, read and close 4 KiB via SSH on loopback | 0.949 / 0.948 / 0.970 / 0.985 / 1.024 / 0.988 | Mixed | 34/48 | 0.976 | 0.967 | 2.7% | 6/6 |
| Go 57 | HTTP announce and decode one compact peer | 1.018 / 1.021 / 1.034 / 1.016 / 0.990 / 1.007 | Mixed | 17/48 | 1.008 | 1.017 | 2.1% | 6/6 |
| Go 59 | Assemble four reordered 16 KiB blocks and verify | 0.961 / 0.958 / 0.945 / 1.002 / 1.008 / 1.007 | Mixed | 33/48 | 0.981 | 0.984 | 2.5% | 4/6 |
| Go 60 | Announce twice, download and verify 16 KiB locally | 0.975 / 0.970 / 1.001 / 0.916 / 0.920 / 0.922 | Mixed | 42/48 | 0.946 | 0.954 | 3.6% | 3/6 |
| Roc 19 | Base64 encode 3072 ASCII bytes | 0.800 / 0.800 / 0.789 / 0.800 / 0.789 / 0.801 | Lower | 42/42 | 0.801 | 0.794 | 1.1% | 0/6 |
| Roc 48 | Verified fresh TCP and TLS 1.3 handshake, loopback | 1.143 / 1.136 / 1.208 / 1.284 / 1.178 / 1.161 | Higher | 1/42 | 1.132 | 1.205 | 3.3% | 1/6 |

Order groups fall on opposite sides of 1 in 4 cases. The median of the six latest ratios is within 5% of 1 in 16 cases. The 5% band describes effect size only. Neither count establishes a cause or statistical significance.

## CPU affinity experiment

During PR 16, four local runs used the normal CPU mask (A), two logical CPUs (B), the same two CPUs again (B) and the original mask (A). The mask applied to both sides. The table gives all four ratios. The final column compares the two medians to check sensitivity to scheduling. Concurrent work, JIT compilation and CPU frequency were uncontrolled. These diagnostics are separate from the CI score.

| ID | A1 | B1 | B2 | A2 | Median B vs A |
| --- | --- | --- | --- | --- | --- |
| Clojure 18 | 0.422 | 0.514 | 0.504 | 0.483 | +12.4% |
| Clojure 23 | 2.176 | 1.351 | 1.888 | 1.909 | -20.7% |
| Clojure 28 | 1.414 | 1.211 | 1.553 | 1.376 | -0.9% |
| Clojure 33 | 1.000 | 1.015 | 1.015 | 0.958 | +3.7% |
| Clojure 34 | 1.028 | 1.102 | 0.988 | 1.012 | +2.5% |
| Clojure 50 | 1.358 | 1.346 | 0.920 | 1.221 | -12.1% |
| Clojure 55 | 1.128 | 1.163 | 0.981 | 1.160 | -6.3% |
| Gleam 22 | 1.055 | 0.871 | 1.069 | 1.025 | -6.7% |
| Gleam 24 | 0.903 | 0.761 | 0.940 | 0.987 | -10.0% |
| Gleam 43 | 0.957 | 0.940 | 0.984 | 0.987 | -1.0% |
| Go 04 | 1.009 | 0.840 | 0.997 | 0.954 | -6.4% |
| Go 07 | 0.866 | 1.104 | 1.184 | 0.783 | +38.7% |
| Go 08 | 0.936 | 0.838 | 1.010 | 1.055 | -7.2% |
| Go 09 | 1.066 | 0.972 | 1.061 | 1.049 | -3.8% |
| Go 19 | 0.888 | 0.997 | 0.929 | 1.065 | -1.5% |
| Go 22 | 1.135 | 1.227 | 0.918 | 0.978 | +1.5% |
| Go 30 | 1.013 | 0.969 | 0.988 | 0.958 | -0.7% |
| Go 32 | 0.910 | 0.922 | 0.766 | 0.960 | -9.8% |
| Go 35 | 0.252 | 0.272 | 0.272 | 0.215 | +16.6% |
| Go 37 | 0.955 | 1.346 | 1.006 | 1.421 | -1.0% |
| Go 49 | 0.906 | 1.245 | 0.957 | 1.153 | +7.0% |
| Go 51 | 1.007 | 1.011 | 0.925 | 1.004 | -3.8% |
| Go 53 | 1.081 | 1.179 | 1.107 | 1.424 | -8.7% |
| Go 57 | 0.690 | 1.253 | 1.033 | 0.929 | +41.2% |
| Go 59 | 1.377 | 0.783 | 0.946 | 0.898 | -24.0% |
| Go 60 | 1.206 | 0.848 | 0.889 | 0.878 | -16.6% |
| Roc 19 | 0.537 | 0.749 | 0.818 | 0.683 | +28.5% |

The experiment used a shared Linux x86-64 AMD EPYC 9V74 host, CPU masks 0-8 and 2,3. Reproduce on the PR 16 tree with the [suite dependencies](../../benchmarks/README.md), GOMAXPROCS=4, two BEAM schedulers and the same pinned Roc platform. Run `bash docs/performance/affinity.sh /tmp/affinity 2,3` using this revision of the script. Choose two CPUs from the allowed mask. The separate Blood FTP and Roc TLS listeners were measured in the full CI runs only.

The Go YAML, TOML and XML paths share parsers with their references. Near-ties can expose small differences in dispatch and allocation. The FTP, SSH and HTTP tests also include socket scheduling. Clojure H2 and the file publishing cases add database or filesystem work. Separating these groups avoids treating a listener fluctuation as a parser change. No measurements were discarded based on direction.
