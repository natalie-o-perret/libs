# Paired Roc measurements

Times are median nanoseconds per operation on a single logical CPU. See [method](roc.md#same-host-check) and [raw observations](roc-pairs.tsv).

| ID | Task | Original | Current | Ratio | Lower pairs | Overlap |
| --- | --- | --- | --- | --- | --- | --- |
| 12 | Build string example from explicit schema example | 2846.7 | 1993.7 | 0.700 | 20/20 | yes |
| 19 | Base64 encode 3072 ASCII bytes | 4893.3 | 3309.8 | 0.676 | 20/20 | no |
| 39 | Parse PRIVMSG and select latest 5 of 32 | 1264.1 | 1242.0 | 0.982 | 13/20 | yes |
| 57 | Parse torrent and return v1 info hash | 6216.6 | 5464.0 | 0.879 | 15/20 | yes |
| 60 | Decode tracker interval from empty peer list | 2064.8 | 2111.2 | 1.022 | 8/20 | yes |
| 61 | Verify one three-byte piece | 844.6 | 795.0 | 0.941 | 16/20 | yes |
