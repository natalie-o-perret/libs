# All comparisons by original outcome

Times are in ns per operation. The two time columns are the medians of the six latest run medians. Each ratio is computed within its own run and rounded for display. Lower is faster for libs. Mixed includes ties.

## Higher in the original comparison

| ID | Workload | Reference | Original ratios | PR 16 ratios | Latest ratios | libs ns | Reference ns | Latest |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Blood 13 | Decode and mask one ID, verify changed | json + secrets.token_hex | 3.768 / 3.033 | 0.718 / 0.723 / 0.722 | 0.739 / 0.727 / 0.747 / 0.762 / 0.739 / 0.725 | 1,713.78 | 2,311.77 | Lower |
| Blood 14 | QR encode then read back text | zxing-cpp Python | 3.050 / 1.792 | 0.951 / 0.939 / 0.914 | 0.667 / 0.675 / 0.677 / 0.689 / 0.655 / 0.687 | 153,559.80 | 228,381.22 | Lower |
| Blood 16 | CLI PNG to 256x192 RGB24 | FFmpeg | 2.317 / 2.220 | 0.802 / 0.795 / 0.812 | 0.729 / 0.720 / 0.725 / 0.735 / 0.744 / 0.746 | 37,948,508.00 | 51,589,912.50 | Lower |
| Blood 17 | CLI FFV1 Matroska to 256x192 RGB24 | FFmpeg | 1.898 / 2.423 | 0.824 / 0.814 / 0.806 | 0.732 / 0.726 / 0.747 / 0.749 / 0.724 / 0.750 | 40,159,944.00 | 54,561,789.50 | Lower |
| Blood 18 | CLI one second stereo WAV to PCM16 | FFmpeg | 2.026 / 2.035 | 0.789 / 0.798 / 0.789 | 0.724 / 0.737 / 0.722 / 0.734 / 0.741 / 0.750 | 45,085,592.50 | 61,008,035.50 | Lower |
| Blood 19 | CLI read only ZIP member (144 KiB) | bsdtar | 1.355 / 1.280 | 1.255 / 1.285 / 1.314 | 1.274 / 1.219 / 1.216 / 1.279 / 1.220 / 1.232 | 4,089,340.50 | 3,338,306.00 | Higher |
| Blood 20 | CLI decompress gzip (144 KiB) | gzip -dc | 2.620 / 2.328 | 2.490 / 2.599 / 2.606 | 2.975 / 3.078 / 3.145 / 2.786 / 2.870 / 2.855 | 4,075,004.00 | 1,372,711.00 | Higher |
| Blood 22 | In-memory SQLite fetch one integer | sqlite3 | 4.736 / 4.055 | 4.064 / 4.019 / 4.226 | 3.387 / 3.479 / 3.449 / 3.462 / 3.458 / 3.465 | 4,826.63 | 1,396.93 | Higher |
| Blood 23 | SQLite transaction, read one integer and commit | sqlite3 | 3.254 / 4.045 | 5.066 / 5.254 / 5.332 | 4.073 / 4.352 / 4.236 / 4.168 / 4.150 / 4.144 | 12,458.01 | 3,021.62 | Higher |
| Blood 46 | Loopback verified FTP AUTH TLS and login | pyftpdlib + OpenSSL | 8.400 / 17.111 | 19.380 / 25.934 / 20.376 | 16.692 / 17.689 / 18.584 / 19.109 / 18.599 / 19.326 | 42,175,794.00 | 2,266,943.00 | Higher |
| Blood 63 | Parse PRIVMSG and select latest 5 of 32 | irctokens + list | 1.476 / 2.024 | 1.429 / 1.406 / 1.425 | 1.199 / 1.180 / 1.194 / 1.200 / 1.188 / 1.212 | 2,952.75 | 2,475.73 | Higher |
| Clojure 01 | Increment numeric leaves in 32 records | clojure.walk/postwalk | 1.025 / 1.160 | 0.684 / 0.655 / 0.673 | 0.887 / 0.813 / 0.688 / 0.779 / 0.815 / 0.815 | 12,020.50 | 14,927.25 | Lower |
| Clojure 02 | Decode 32 JSON records | clojure.data.json | 3.323 / 3.159 | 0.702 / 0.732 / 0.731 | 0.720 / 0.627 / 0.666 / 0.729 / 0.762 / 0.756 | 6,319.75 | 8,520.75 | Lower |
| Clojure 03 | Decode 32 consecutive JSON objects from reader | clojure.data.json | 1.002 / 1.051 | 0.444 / 0.431 / 0.428 | 0.614 / 0.573 / 0.658 / 0.492 / 0.493 / 0.485 | 12,111.50 | 22,052.75 | Lower |
| Clojure 04 | Parse YAML with 12 string fields | SnakeYAML SafeConstructor | 6.914 / 7.137 | 2.649 / 2.491 / 3.071 | 3.160 / 3.926 / 3.997 / 3.427 / 3.506 / 2.973 | 144,686.75 | 37,850.50 | Higher |
| Clojure 06 | Parse XML and collect 16 child texts | clojure.xml | 2.072 / 1.915 | 0.273 / 0.312 / 0.229 | 0.298 / 0.180 / 0.195 / 0.173 / 0.216 / 0.213 | 39,624.75 | 202,780.00 | Lower |
| Clojure 07 | Consistently remap 16 UUIDs (8 distinct) | JDK UUID + Clojure map | 3.706 / 4.424 | 2.331 / 2.506 / 2.316 | 2.472 / 2.484 / 2.546 / 2.781 / 2.402 / 2.546 | 14,752.25 | 5,902.50 | Higher |
| Clojure 08 | Encode one 96x96 QR image | ZXing | 1.296 / 1.372 | 1.173 / 1.150 / 1.151 | 1.273 / 1.261 / 1.257 / 1.204 / 1.210 / 1.230 | 289,259.00 | 234,606.50 | Higher |
| Clojure 09 | Render four snake_case column headings | clojure.string | 1.883 / 1.660 | 0.911 / 0.885 / 0.935 | 0.819 / 0.897 / 0.912 / 0.914 / 0.882 / 0.842 | 2,637.50 | 3,019.00 | Lower |
| Clojure 10 | CLI PNG to 256x192 RGB24 | FFmpeg | 11.506 / 10.905 | 5.632 / 5.617 / 5.491 | 5.756 / 5.758 / 5.803 / 5.436 / 5.543 / 5.636 | 259,374,841.00 | 45,434,550.50 | Higher |
| Clojure 11 | CLI one second stereo WAV to PCM16 | FFmpeg | 10.105 / 10.267 | 4.698 / 4.777 / 4.781 | 5.023 / 4.945 / 5.017 / 4.647 / 4.744 / 4.709 | 265,241,366.50 | 54,818,658.00 | Higher |
| Clojure 12 | CLI FFV1 Matroska to 256x192 RGB24 | FFmpeg | 9.165 / 10.206 | 5.377 / 5.290 / 5.587 | 5.502 / 5.573 / 5.499 / 5.243 / 5.248 / 5.267 | 257,598,373.50 | 47,744,538.50 | Higher |
| Clojure 13 | CLI read only ZIP member (144 KiB) | bsdtar | 173.780 / 204.085 | 72.991 / 81.336 / 71.073 | 79.959 / 75.837 / 82.737 / 84.713 / 81.096 / 85.001 | 243,663,863.50 | 2,969,488.00 | Higher |
| Clojure 14 | CLI decompress gzip (144 KiB) | gzip -dc | 350.761 / 297.952 | 152.792 / 200.285 / 185.272 | 187.664 / 192.055 / 192.684 / 182.944 / 191.888 / 168.804 | 243,234,859.50 | 1,345,733.00 | Higher |
| Clojure 15 | Map and unwrap 128 present integers | JDK Optional | 1.425 / 1.432 | 1.342 / 1.347 / 1.291 | 1.299 / 1.376 / 1.381 / 1.564 / 1.621 / 1.599 | 2,950.75 | 2,046.75 | Higher |
| Clojure 16 | Stop at first invalid integer in 128 values | Clojure reduced | 1.170 / 1.470 | 0.853 / 0.887 / 0.833 | 0.817 / 0.790 / 0.816 / 0.918 / 0.890 / 0.940 | 2,247.00 | 2,591.50 | Lower |
| Clojure 17 | Collect 28 validation errors in input order | Clojure reduce | 2.082 / 2.254 | 0.960 / 1.032 / 0.895 | 0.969 / 0.967 / 0.936 / 1.083 / 1.045 / 1.060 | 4,508.00 | 4,406.50 | Mixed |
| Clojure 19 | Filter, map and realise 128 values | Clojure transducers | 4.299 / 4.477 | 2.433 / 2.696 / 2.395 | 2.535 / 2.611 / 2.638 / 2.495 / 2.463 / 2.491 | 11,737.75 | 4,650.00 | Higher |
| Clojure 20 | Parallel bit counts over 1024 integers in order | JDK parallelStream | 4.143 / 3.417 | 2.757 / 3.504 / 2.699 | 3.300 / 4.156 / 3.906 / 2.653 / 2.782 / 2.698 | 89,191.25 | 29,394.50 | Higher |
| Clojure 21 | Check a live monotonic deadline at each of 1024 additions | JDK nanoTime | 1.859 / 2.382 | 1.831 / 1.902 / 1.861 | 1.477 / 1.400 / 1.431 / 1.843 / 2.097 / 2.107 | 56,764.75 | 33,767.25 | Higher |
| Clojure 22 | Map two columns of the current H2 row | JDBC indexed getObject | 3.836 / 5.076 | 1.957 / 1.913 / 1.913 | 1.320 / 1.375 / 1.375 / 1.357 / 1.357 / 1.286 | 34.50 | 26.50 | Higher |
| Clojure 24 | Prepare and consume first 8 of 64 H2 rows | JDBC | 2.719 / 2.815 | 1.689 / 1.541 / 1.744 | 1.631 / 1.661 / 1.738 / 1.657 / 1.608 / 1.569 | 2,188.25 | 1,369.50 | Higher |
| Clojure 25 | Commit a single read on a borrowed H2 connection | JDBC | 1.138 / 1.516 | 1.057 / 1.036 / 1.065 | 0.993 / 1.057 / 1.237 / 1.065 / 1.024 / 1.117 | 1,796.25 | 1,603.00 | Mixed |
| Clojure 26 | Build and serialise eight OpenAPI GET paths | Clojure maps + data.json | 1.543 / 2.406 | 1.431 / 1.478 / 1.382 | 1.824 / 1.803 / 1.794 / 1.534 / 1.588 / 1.643 | 87,291.75 | 51,976.00 | Higher |
| Clojure 27 | Ring GET with one integer path parameter and JSON reply | Clojure regex + data.json | 6.726 / 5.007 | 4.000 / 4.042 / 3.956 | 5.202 / 4.074 / 3.843 / 4.211 / 4.219 / 5.443 | 2,561.75 | 593.75 | Higher |
| Clojure 29 | Escape a title containing HTML delimiters | clojure.string/replace | 2.675 / 4.417 | 0.571 / 0.458 / 0.568 | 0.511 / 0.530 / 0.505 / 0.520 / 0.521 / 0.531 | 114.25 | 221.25 | Lower |
| Clojure 32 | Read port from a pipe-delimited EPSV reply | Clojure regex | 4.829 / 4.550 | 3.888 / 3.227 / 3.882 | 2.358 / 2.472 / 2.002 / 3.287 / 2.968 / 3.423 | 719.75 | 266.25 | Higher |
| Clojure 35 | Start and stop rooted FTP listener on loopback | Apache FtpServer | 1.412 / 1.265 | 1.360 / 1.402 / 1.408 | 1.178 / 1.230 / 1.392 / 1.296 / 1.375 / 1.592 | 980,228.50 | 727,418.25 | Higher |
| Clojure 36 | Resolve FTP user home by case-insensitive name | Clojure map + Locale.ROOT | 2.028 / 1.743 | 1.368 / 1.240 / 1.364 | 1.367 / 1.737 / 1.763 / 1.609 / 1.739 / 1.609 | 37.00 | 23.00 | Higher |
| Clojure 37 | Parse FTP TOML and read listener fields | TomlJ | 1.808 / 1.585 | 1.412 / 1.425 / 1.404 | 1.679 / 1.674 / 1.604 / 1.391 / 1.440 / 1.255 | 36,002.00 | 22,852.00 | Higher |
| Clojure 38 | Parse prefixed PRIVMSG into prefix, command and parameters | Clojure regex | 5.245 / 6.138 | 2.946 / 3.209 / 3.186 | 2.872 / 2.752 / 2.752 / 2.513 / 2.686 / 2.714 | 1,574.50 | 585.25 | Higher |
| Clojure 40 | IRC PING round trip over established loopback TCP | JDK Socket | 2.170 / 1.919 | 1.539 / 1.700 / 1.608 | 1.405 / 1.426 / 1.394 / 1.409 / 1.490 / 1.484 | 182,923.75 | 127,733.00 | Higher |
| Clojure 41 | Frame a short SASL PLAIN response in Base64 | JDK Base64 | 5.006 / 5.634 | 3.665 / 3.429 / 3.251 | 2.182 / 2.401 / 2.255 / 2.375 / 2.341 / 2.243 | 415.50 | 181.00 | Higher |
| Clojure 42 | Resolve final ASCII nick among 128 reservations | Clojure some + JDK equalsIgnoreCase | 1.897 / 2.049 | 0.753 / 0.579 / 0.550 | 0.437 / 0.436 / 0.500 / 0.550 / 0.542 / 0.561 | 5,599.50 | 11,199.25 | Lower |
| Clojure 43 | Bind and stop an idle loopback TCP listener | JDK ServerSocket | 44.712 / 35.914 | 7.710 / 10.609 / 6.127 | 5.380 / 6.660 / 5.841 / 8.143 / 8.081 / 9.048 | 62,552.50 | 9,243.25 | Higher |
| Clojure 44 | Append 96 items to a bounded 64-item history and snapshot | JDK synchronised ArrayDeque | 6.195 / 5.912 | 0.388 / 0.387 / 0.380 | 0.610 / 0.674 / 0.626 / 0.415 / 0.423 / 0.427 | 1,160.75 | 2,355.25 | Lower |
| Clojure 45 | Lock and load 16 bouncer cursors from an EDN file | JDK FileChannel + clojure.edn | 2.198 / 1.415 | 1.359 / 1.308 / 1.364 | 1.729 / 1.669 / 1.717 / 1.503 / 1.474 / 1.543 | 59,806.75 | 37,122.50 | Higher |
| Clojure 46 | Decode a four-field DCC RESUME with an unquoted name | clojure.string/split | 2.908 / 3.187 | 3.453 / 3.179 / 4.322 | 2.366 / 2.325 / 2.287 / 2.689 / 2.933 / 2.806 | 1,053.00 | 414.00 | Higher |
| Clojure 47 | Parse XDCC pack listing with integer byte size | Clojure regex | 5.746 / 4.388 | 2.030 / 1.940 / 1.974 | 1.924 / 2.006 / 1.914 / 2.062 / 2.077 / 1.839 | 900.25 | 468.25 | Higher |
| Clojure 48 | Read one IRC client EDN configuration | clojure.edn/read-string | 1.025 / 1.049 | 1.017 / 1.015 / 1.015 | 1.037 / 1.041 / 1.032 / 1.011 / 1.023 / 1.023 | 4,289.75 | 4,200.00 | Higher |
| Clojure 49 | Frame 1024 payload bytes with SFTP type and length | JDK ByteBuffer | 3.350 / 2.757 | 2.537 / 1.933 / 2.674 | 2.789 / 2.657 / 2.236 / 2.119 / 2.088 / 2.181 | 268.00 | 113.00 | Higher |
| Clojure 53 | Start and stop SSH listener with password auth and SFTP | MINA SSHD | 1.367 / 1.741 | 1.515 / 1.621 / 1.397 | 1.231 / 1.267 / 1.293 / 1.387 / 1.467 / 1.301 | 720,447.00 | 536,767.50 | Higher |
| Clojure 54 | Decode bencoded count and 1 KiB binary payload | ttorrent BDecoder | 5.935 / 4.820 | 1.491 / 1.287 / 1.474 | 2.640 / 3.028 / 1.770 / 1.214 / 1.476 / 0.702 | 1,323.75 | 802.00 | Mixed |
| Clojure 57 | Parse tracker counts, interval and 8 compact IPv4 peers | ttorrent HTTPAnnounceResponseMessage | 1.635 / 2.957 | 2.689 / 2.361 / 2.410 | 2.270 / 2.481 / 2.228 / 1.895 / 2.048 / 2.052 | 9,175.50 | 4,251.25 | Higher |
| Clojure 58 | Encode a 68-byte BitTorrent handshake | ttorrent Handshake.craft | 1.434 / 1.386 | 0.804 / 0.808 / 0.788 | 0.752 / 0.731 / 0.731 / 0.800 / 0.819 / 0.757 | 51.50 | 68.50 | Lower |
| Clojure 59 | Assemble two 16 KiB blocks in reverse order and verify SHA-1 | JDK arraycopy and MessageDigest | 1.078 / 1.113 | 0.995 / 1.052 / 1.043 | 1.039 / 1.008 / 1.005 / 1.024 / 1.022 / 1.026 | 27,033.50 | 26,523.25 | Higher |
| Clojure 60 | Stage, publish, stat and remove 8 empty torrent files | JDK Files atomic move | 17.359 / 11.271 | 3.801 / 3.595 / 3.795 | 2.861 / 2.834 / 2.888 / 3.942 / 3.595 / 3.814 | 699,892.75 | 219,030.75 | Higher |
| Clojure 61 | Read single-file torrent and render the info command | ttorrent Torrent and BDecoder | 2.420 / 1.962 | 1.486 / 1.959 / 1.894 | 1.536 / 1.568 / 1.543 / 1.506 / 1.573 / 1.469 | 36,788.25 | 24,126.75 | Higher |
| Gleam 01 | Order 64 scalar object children by key | OTP lists:keysort | 1.641 / 1.723 | 0.979 / 0.985 / 0.977 | 0.982 / 0.995 / 0.988 / 0.982 / 0.980 / 0.970 | 7,161.00 | 7,290.75 | Lower |
| Gleam 02 | Classify 8 field names before anonymisation | OTP re (compiled) | 1.090 / 1.053 | 0.831 / 0.864 / 0.830 | 0.813 / 0.809 / 0.808 / 0.828 / 0.830 / 0.827 | 4,240.75 | 5,179.50 | Lower |
| Gleam 03 | Compact JSON array of 64 records | OTP json decode + encode | 3.179 / 2.900 | 1.904 / 1.927 / 1.937 | 1.781 / 1.773 / 1.762 / 1.881 / 1.877 / 1.856 | 32,435.25 | 17,678.25 | Higher |
| Gleam 04 | Read YAML list of 64 strings | yamerl | 1.231 / 1.212 | 1.041 / 1.039 / 1.042 | 1.038 / 1.048 / 1.047 / 1.050 / 1.043 / 1.049 | 412,748.00 | 393,429.00 | Higher |
| Gleam 05 | Read TOML table of 64 string fields | tom | 1.038 / 1.084 | 1.045 / 1.052 / 1.040 | 1.049 / 1.042 / 1.070 / 1.073 / 1.055 / 1.045 | 196,667.50 | 186,412.25 | Higher |
| Gleam 06 | Read text of 64 XML sibling elements | OTP xmerl SAX | 1.589 / 1.666 | 1.646 / 1.673 / 1.863 | 1.694 / 1.679 / 1.688 / 1.729 / 1.723 / 1.723 | 72,613.75 | 42,505.00 | Higher |
| Gleam 07 | Format 64 two-column rows with escaped newlines | OTP string + iolist | 4.779 / 4.556 | 0.653 / 0.554 / 0.587 | 0.646 / 0.659 / 0.644 / 0.566 / 0.570 / 0.574 | 70,390.00 | 116,829.00 | Lower |
| Gleam 08 | EAN-8 check digit and 67 modules | Erlang bit syntax | 1.736 / 1.856 | 1.703 / 1.712 / 1.659 | 1.586 / 1.582 / 1.586 / 1.090 / 1.074 / 1.100 | 1,392.00 | 1,109.25 | Higher |
| Gleam 10 | CLI PNG codec and dimensions | ffprobe | 3.548 / 3.556 | 3.923 / 3.872 / 3.748 | 3.956 / 3.998 / 3.922 / 4.059 / 3.997 / 3.928 | 147,903,974.50 | 37,466,039.50 | Higher |
| Gleam 11 | CLI PNG to 256x192 RGB24 | FFmpeg | 4.053 / 3.848 | 3.746 / 3.792 / 3.744 | 3.862 / 3.788 / 3.758 / 3.858 / 3.831 / 3.884 | 146,510,126.00 | 38,273,900.00 | Higher |
| Gleam 12 | CLI one second stereo WAV to PCM16 | FFmpeg | 4.528 / 4.349 | 3.287 / 3.313 / 3.234 | 3.321 / 3.346 / 3.327 / 3.323 / 3.296 / 3.358 | 152,841,144.00 | 45,742,405.50 | Higher |
| Gleam 13 | CLI FFV1 Matroska to 256x192 RGB24 | FFmpeg | 3.971 / 4.612 | 3.596 / 3.613 / 3.579 | 3.634 / 3.653 / 3.639 / 3.669 / 3.771 / 3.776 | 147,501,947.00 | 39,730,071.50 | Higher |
| Gleam 14 | CLI read only ZIP member (144 KiB) | bsdtar | 58.030 / 65.839 | 52.380 / 48.947 / 49.795 | 54.561 / 55.776 / 54.881 / 53.895 / 54.119 / 57.763 | 131,622,275.50 | 2,336,787.50 | Higher |
| Gleam 15 | CLI decompress gzip (144 KiB) | gzip -dc | 110.813 / 122.702 | 103.804 / 121.471 / 120.285 | 120.204 / 103.251 / 119.269 / 124.681 / 114.360 / 113.917 | 130,373,172.00 | 1,157,629.50 | Higher |
| Gleam 16 | Decode two named columns, ignore one | Erlang map match + guards | 5.448 / 3.940 | 3.385 / 3.440 / 3.412 | 3.568 / 3.568 / 3.619 / 4.000 / 3.981 / 3.962 | 90.75 | 24.00 | Higher |
| Gleam 17 | SQLite bound SELECT of 16 rows | esqlite3:q | 1.113 / 1.029 | 1.662 / 1.517 / 1.582 | 1.260 / 1.176 / 1.002 / 1.442 / 1.521 / 1.462 | 80,307.00 | 55,744.75 | Higher |
| Gleam 18 | SQLite read first of 64 rows then finalise | esqlite3:step | 1.514 / 2.079 | 2.070 / 1.240 / 1.492 | 1.187 / 1.018 / 1.019 / 1.488 / 1.418 / 1.912 | 15,969.00 | 10,918.00 | Higher |
| Gleam 19 | SQLite transaction insert then delete and commit | esqlite3:exec | 1.567 / 1.613 | 1.481 / 1.215 / 1.479 | 1.728 / 1.557 / 1.553 / 1.574 / 1.532 / 1.575 | 23,116.00 | 14,830.00 | Higher |
| Gleam 21 | Passive binary RETR 4 KiB on loopback | OTP ftp:recv_bin | 1.079 / 1.002 | 1.000 / 0.999 / 1.000 | 0.999 / 0.995 / 1.003 / 1.005 / 1.022 / 1.017 | 41,897,858.75 | 41,232,723.50 | Mixed |
| Gleam 23 | Put and get a 4 KiB file in memory | OTP maps (root files) | 2.148 / 2.558 | 2.498 / 2.247 / 2.282 | 1.073 / 1.084 / 1.022 / 0.901 / 0.870 / 0.895 | 397.00 | 418.00 | Mixed |
| Gleam 25 | Read FTP root, loopback port and one user from TOML | tom + Erlang patterns | 1.464 / 1.383 | 1.490 / 1.491 / 1.457 | 1.533 / 1.538 / 1.521 / 1.536 / 1.514 / 1.540 | 20,189.50 | 13,190.75 | Higher |
| Gleam 26 | Parse prefixed IRC PRIVMSG and trailing text | irc_parser | 2.613 / 2.682 | 1.828 / 1.936 / 1.964 | 1.793 / 1.722 / 1.656 / 2.006 / 2.000 / 2.035 | 1,258.00 | 655.50 | Higher |
| Gleam 27 | Client PING to PONG on established loopback stream | irc_parser + gen_tcp | 1.098 / 1.014 | 0.956 / 0.980 / 0.972 | 0.935 / 0.959 / 0.941 / 0.999 / 0.991 / 0.998 | 13,471.00 | 13,788.50 | Lower |
| Gleam 28 | Encode one SASL PLAIN response on trusted transport | OTP base64 | 2.615 / 2.847 | 1.106 / 1.084 / 0.965 | 1.212 / 1.188 / 1.212 / 1.053 / 1.099 / 1.068 | 487.50 | 434.50 | Higher |
| Gleam 32 | Parse active DCC SEND offer with integer IPv4 | OTP binary:split | 2.403 / 2.015 | 1.192 / 1.096 / 1.067 | 0.356 / 0.339 / 0.341 / 0.337 / 0.390 / 0.344 | 496.75 | 1,368.75 | Lower |
| Gleam 33 | Decode a decimal-size XDCC pack notice | OTP re (compiled) | 4.441 / 4.474 | 0.728 / 0.729 / 0.714 | 0.681 / 0.669 / 0.681 / 0.742 / 0.743 / 0.739 | 2,795.25 | 3,905.00 | Lower |
| Gleam 34 | Decode SFTP v3 size, ownership, permissions and times | OTP ssh_xfer | 1.648 / 1.575 | 0.257 / 0.263 / 0.265 | 0.251 / 0.255 / 0.261 / 0.258 / 0.264 / 0.265 | 60.75 | 235.50 | Lower |
| Gleam 36 | Read 1024 bytes at offset 128 on open memory handle | OTP ram_file | 2.041 / 1.644 | 0.134 / 0.098 / 0.131 | 0.115 / 0.116 / 0.117 / 0.115 / 0.109 / 0.109 | 82.00 | 717.75 | Lower |
| Gleam 37 | Stat file size, owner, mode and times on warm disk | OTP global + file:read_link_info | 1.695 / 1.962 | 0.862 / 0.916 / 0.932 | 0.842 / 0.901 / 0.840 / 0.896 / 0.824 / 0.892 | 37,824.00 | 43,708.25 | Lower |
| Gleam 39 | Decode a bencoded list of 64 integers | beencode | 1.825 / 1.607 | 0.971 / 0.977 / 0.983 | 0.958 / 0.954 / 0.949 / 0.961 / 0.974 / 0.980 | 3,323.50 | 3,457.50 | Lower |
| Gleam 40 | Validate 4093-piece bitfield length and padding | Erlang bit syntax | 1.667 / 2.042 | 1.417 / 1.417 / 1.583 | 1.182 / 1.182 / 1.182 / 1.308 / 1.308 / 1.346 | 15.00 | 12.00 | Higher |
| Gleam 41 | Single-file torrent name, length and v1 info hash | beencode + OTP crypto | 2.909 / 3.427 | 1.454 / 1.396 / 1.344 | 1.181 / 1.241 / 1.215 / 1.210 / 1.217 / 1.229 | 3,428.25 | 2,810.75 | Higher |
| Gleam 42 | Decode 64 BEP 3 request frames | Erlang bit syntax | 3.331 / 3.289 | 1.919 / 1.930 / 1.934 | 1.414 / 1.405 / 1.434 / 1.457 / 1.462 / 1.490 | 1,614.00 | 1,111.75 | Higher |
| Gleam 44 | Read tracker interval and 12 compact peers | beencode + OTP inet | 2.121 / 2.192 | 1.884 / 1.885 / 1.836 | 1.312 / 1.259 / 1.320 / 1.232 / 1.340 / 1.282 | 2,880.25 | 2,219.25 | Higher |
| Go 01 | GET path and three query fields to JSON | net/http ServeMux | 1.348 / 1.176 | 0.992 / 1.000 / 0.995 | 1.013 / 0.998 / 1.004 / 0.983 / 0.991 / 1.000 | 1,751.56 | 1,770.50 | Mixed |
| Go 02 | CLI generate and read one GET spec (3.1 vs 2.0) | swag | 1.828 / 2.321 | 1.968 / 1.989 / 2.025 | 2.022 / 1.651 / 1.994 / 1.989 / 1.971 / 1.953 | 82,165,711.50 | 44,989,819.00 | Higher |
| Go 05 | Clone 16 ordered maps and increment integers | Go sorted recursion | 1.292 / 1.405 | 1.068 / 1.088 / 1.066 | 1.092 / 1.084 / 1.079 / 1.081 / 1.079 / 1.110 | 6,140.59 | 5,643.14 | Higher |
| Go 10 | Randomise 16 hex IDs (8 distinct) | crypto/rand + hex map | 2.542 / 2.321 | 1.625 / 1.610 / 1.568 | 1.638 / 1.594 / 1.633 / 1.414 / 1.434 / 1.442 | 2,361.97 | 1,565.42 | Higher |
| Go 11 | Render 16 rows as a two-column table | go-pretty fixed schema | 2.475 / 1.973 | 1.556 / 1.535 / 1.539 | 0.323 / 0.330 / 0.325 / 0.318 / 0.321 / 0.317 | 6,675.04 | 20,838.22 | Lower |
| Go 13 | CLI PNG codec and dimensions | ffprobe | 1.013 / 1.127 | 0.568 / 0.547 / 0.541 | 0.567 / 0.551 / 0.544 / 0.557 / 0.581 / 0.577 | 21,440,250.00 | 38,654,446.50 | Lower |
| Go 14 | CLI PNG to 256x192 RGB24 | FFmpeg | 2.157 / 2.229 | 0.534 / 0.534 / 0.526 | 0.524 / 0.524 / 0.534 / 0.558 / 0.555 / 0.545 | 21,678,312.00 | 39,726,446.50 | Lower |
| Go 15 | CLI one second stereo WAV to PCM16 | FFmpeg | 2.254 / 2.217 | 0.564 / 0.565 / 0.560 | 0.551 / 0.566 / 0.577 / 0.592 / 0.588 / 0.589 | 27,932,292.00 | 47,901,091.00 | Lower |
| Go 16 | CLI FFV1 Matroska to 256x192 RGB24 | FFmpeg | 1.751 / 2.192 | 0.553 / 0.552 / 0.547 | 0.547 / 0.550 / 0.551 / 0.565 / 0.570 / 0.568 | 23,445,311.50 | 41,815,340.00 | Lower |
| Go 17 | CLI read only ZIP member (144 KiB) | bsdtar | 1.943 / 2.119 | 1.602 / 1.624 / 1.647 | 1.558 / 1.613 / 1.588 / 1.716 / 1.680 / 1.640 | 3,819,326.00 | 2,360,274.50 | Higher |
| Go 18 | CLI decompress gzip (144 KiB) | gzip -dc | 2.668 / 3.015 | 3.310 / 2.991 / 3.281 | 3.089 / 3.284 / 3.355 / 3.739 / 3.744 / 3.739 | 3,783,031.50 | 1,065,316.50 | Higher |
| Go 20 | Cancellable fallible map of 1024 ints, success | Go context loop | 3.115 / 2.805 | 2.573 / 2.764 / 2.820 | 2.797 / 2.639 / 2.597 / 2.825 / 2.807 / 2.992 | 26,507.45 | 9,502.42 | Higher |
| Go 23 | Immutable append to 1024 ints and read last | immutable.List | 1.455 / 1.361 | 0.015 / 0.018 / 0.018 | 0.017 / 0.018 / 0.018 / 0.017 / 0.019 / 0.019 | 24.66 | 1,337.96 | Lower |
| Go 25 | Square 1024 map values into a new map | maps.All loop | 1.104 / 1.127 | 1.128 / 1.137 / 1.140 | 1.118 / 1.091 / 1.128 / 1.131 / 1.100 / 1.132 | 40,002.58 | 35,926.23 | Higher |
| Go 26 | Sum 1024 mapped options, half absent | mo.Option | 1.030 / 1.002 | 1.004 / 1.001 / 1.002 | 0.997 / 0.994 / 0.990 / 0.996 / 1.001 / 0.991 | 889.86 | 896.12 | Mixed |
| Go 27 | Sum 1024 mapped results, half errors | mo.Result | 1.102 / 1.043 | 0.906 / 0.893 / 0.897 | 0.916 / 0.911 / 0.909 / 0.976 / 0.972 / 0.975 | 892.22 | 941.89 | Lower |
| Go 28 | Validate 1024 ints and collect all 64 failures | Go error slice | 2.106 / 1.777 | 2.265 / 2.644 / 2.705 | 2.791 / 2.835 / 2.819 / 2.993 / 2.633 / 2.975 | 2,963.41 | 1,020.47 | Higher |
| Go 29 | Sum products of 1024 pairs | lo.T2 | 1.162 / 1.014 | 1.196 / 1.192 / 1.185 | 1.221 / 1.219 / 1.222 / 1.001 / 1.002 / 1.002 | 494.14 | 462.82 | Higher |
| Go 33 | Stream 32 SQLite rows and sum IDs | database/sql | 1.086 / 1.202 | 1.191 / 1.191 / 1.194 | 1.186 / 1.195 / 1.181 / 1.212 / 1.216 / 1.222 | 15,732.70 | 12,988.86 | Higher |
| Go 34 | Commit one SQLite update and count affected rows | database/sql | 1.137 / 1.027 | 1.016 / 1.011 / 1.019 | 1.020 / 1.020 / 1.017 / 1.023 / 1.030 / 0.998 | 7,761.60 | 7,698.41 | Mixed |
| Go 36 | FTP RETR 4 KiB over loopback | jlaffaye/ftp | 1.448 / 1.150 | 1.045 / 0.988 / 1.128 | 1.142 / 1.019 / 1.006 / 1.071 / 1.196 / 1.247 | 295,959.57 | 242,590.29 | Higher |
| Go 38 | Dispatch NOOP and read reply over loopback | net/textproto NOOP loop | 1.085 / 1.160 | 1.126 / 1.123 / 1.122 | 1.119 / 1.117 / 1.120 / 1.055 / 1.069 / 1.069 | 12,509.97 | 11,643.91 | Higher |
| Go 41 | Parse a tagged PRIVMSG with prefix | ergochat/ircmsg | 1.625 / 1.671 | 1.205 / 1.168 / 1.199 | 1.160 / 1.138 / 1.133 / 1.137 / 1.116 / 1.120 | 410.53 | 361.22 | Higher |
| Go 42 | Send and read a PRIVMSG over loopback | net/textproto | 1.003 / 1.008 | 0.799 / 0.887 / 0.844 | 1.007 / 1.030 / 1.016 / 0.871 / 0.915 / 1.006 | 8,360.57 | 9,135.00 | Mixed |
| Go 43 | Construct one SASL PLAIN response | go-sasl | 1.195 / 1.341 | 0.603 / 0.596 / 0.589 | 0.595 / 0.590 / 0.585 / 0.610 / 0.609 / 0.610 | 21.28 | 35.35 | Lower |
| Go 44 | Parse passive DCC SEND with IPv4 and token | strings.Fields + strconv | 1.091 / 1.305 | 0.791 / 0.819 / 0.813 | 0.811 / 0.817 / 0.823 / 0.902 / 0.908 / 0.907 | 155.84 | 179.90 | Lower |
| Go 46 | Apply channel mode flags and return active set | Go rune map | 4.113 / 4.121 | 3.057 / 2.986 / 3.073 | 2.831 / 2.853 / 2.821 / 2.420 / 2.533 / 2.407 | 318.39 | 123.55 | Higher |
| Go 47 | Forward one untagged PRIVMSG over two TCP hops | Go io.Copy relay | 3.372 / 3.822 | 2.473 / 5.253 / 5.031 | 3.109 / 3.304 / 5.185 / 2.411 / 2.513 / 2.337 | 48,918.43 | 16,270.89 | Higher |
| Go 48 | Read 8 unread messages from 500 for one device | Go locked slice + cursor | 1.890 / 1.824 | 1.560 / 1.581 / 1.568 | 1.698 / 1.581 / 1.615 / 1.557 / 1.493 / 1.505 | 119.91 | 76.02 | Higher |
| Go 54 | Decode a nested bencoded dictionary | anacrolix/bencode | 1.168 / 1.045 | 0.401 / 0.446 / 0.438 | 0.420 / 0.437 / 0.432 / 0.452 / 0.488 / 0.483 | 1,381.55 | 3,037.76 | Lower |
| Go 55 | Count set bits in 32768 piece positions | bits-and-blooms/bitset | 1.796 / 1.469 | 1.183 / 1.186 / 1.184 | 1.288 / 1.289 / 1.289 / 1.324 / 1.320 / 1.314 | 279.00 | 213.52 | Higher |
| Go 56 | Decode single-file v1 metainfo and hash info | anacrolix/metainfo | 1.086 / 1.058 | 0.720 / 0.723 / 0.722 | 0.734 / 0.715 / 0.723 / 0.703 / 0.724 / 0.714 | 3,467.60 | 4,821.97 | Lower |
| Roc 12 | Build string example from explicit schema example | Python json + example selection | 1.278 / 1.090 | 1.024 / 1.023 / 1.008 | 0.954 / 0.990 / 0.994 / 1.011 / 1.018 / 1.003 | 1,566.49 | 1,578.92 | Mixed |
| Roc 20 | CLI PNG codec and dimensions | ffprobe | 1.222 / 1.046 | 0.564 / 0.576 / 0.565 | 0.558 / 0.566 / 0.578 / 0.554 / 0.562 / 0.565 | 18,103,101.50 | 32,039,384.00 | Lower |
| Roc 21 | CLI PNG to 256x192 RGB24 | FFmpeg | 2.213 / 1.841 | 0.573 / 0.583 / 0.560 | 0.598 / 0.561 / 0.572 / 0.551 / 0.595 / 0.566 | 18,887,213.00 | 32,939,813.00 | Lower |
| Roc 22 | CLI one second stereo WAV to PCM16 | FFmpeg | 1.888 / 2.174 | 0.592 / 0.566 / 0.601 | 0.597 / 0.613 / 0.598 / 0.581 / 0.583 / 0.580 | 21,977,431.00 | 37,260,331.00 | Lower |
| Roc 23 | CLI FFV1 Matroska to 256x192 RGB24 | FFmpeg | 1.826 / 1.900 | 0.588 / 0.569 / 0.578 | 0.562 / 0.576 / 0.622 / 0.573 / 0.571 / 0.567 | 19,428,810.00 | 33,819,704.50 | Lower |
| Roc 24 | CLI read only ZIP member (144 KiB) | bsdtar | 2.107 / 1.899 | 1.081 / 1.081 / 1.391 | 1.022 / 1.102 / 1.043 / 1.061 / 1.048 / 1.059 | 3,327,401.00 | 3,138,512.50 | Higher |
| Roc 25 | CLI decompress gzip (144 KiB) | gzip -dc | 3.518 / 3.133 | 3.282 / 3.549 / 3.643 | 3.511 / 3.861 / 3.484 / 3.410 / 3.696 / 3.517 | 3,155,791.00 | 906,752.50 | Higher |
| Roc 57 | Parse torrent and return v1 info hash | libtorrent torrent_info | 1.417 / 1.804 | 1.902 / 1.885 / 1.927 | 1.852 / 1.879 / 1.872 / 1.921 / 1.923 / 1.893 | 4,113.57 | 2,167.54 | Higher |
| Roc 60 | Decode tracker interval from empty peer list | libtorrent bdecode | 2.850 / 2.672 | 2.300 / 2.375 / 2.308 | 2.387 / 2.391 / 2.277 / 2.369 / 2.418 / 2.335 | 1,576.46 | 663.78 | Higher |
| Roc 61 | Verify one three-byte piece | hashlib SHA-1 | 1.963 / 1.581 | 1.778 / 1.746 / 1.730 | 1.600 / 1.745 / 1.695 / 1.723 / 1.640 / 1.671 | 718.15 | 432.16 | Higher |

## Mixed in the original comparison

| ID | Workload | Reference | Original ratios | PR 16 ratios | Latest ratios | libs ns | Reference ns | Latest |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Blood 47 | Loopback FTP login and NOOP | pyftpdlib | 1.334 / 0.403 | 0.440 / 0.388 / 0.488 | 0.544 / 0.456 / 0.680 / 0.591 / 0.691 / 0.673 | 469,260.50 | 783,396.50 | Lower |
| Clojure 18 | Linear search for a match at index 999 | Clojure some | 0.948 / 1.023 | 0.782 / 0.518 / 0.740 | 0.704 / 0.630 / 0.658 / 0.671 / 0.621 / 0.658 | 12,488.75 | 19,204.25 | Lower |
| Clojure 23 | Prepare and fetch 64 H2 rows into maps | JDBC | 0.915 / 2.648 | 1.460 / 1.491 / 1.511 | 1.204 / 1.377 / 1.296 / 1.176 / 1.112 / 1.221 | 6,645.25 | 5,279.75 | Higher |
| Clojure 28 | Generate eight OpenAPI paths and atomically replace file | data.json + JDK NIO | 0.618 / 1.022 | 1.445 / 1.132 / 1.070 | 1.126 / 1.233 / 1.241 / 1.219 / 1.263 / 1.196 | 296,993.50 | 250,383.50 | Higher |
| Clojure 33 | Download 4 KiB via passive loopback FTP | Commons Net FTPClient | 1.009 / 0.995 | 0.996 / 1.001 / 0.996 | 1.000 / 1.000 / 1.000 / 1.000 / 1.000 / 1.000 | 41,986,905.00 | 41,996,309.75 | Lower |
| Clojure 34 | Explicit FTPS loopback login, binary mode and logout | Commons Net FTPSClient | 1.014 / 0.975 | 1.005 / 1.004 / 1.000 | 1.000 / 1.002 / 1.004 / 1.003 / 1.000 / 0.999 | 87,753,775.50 | 87,606,033.75 | Mixed |
| Clojure 50 | Client STAT size over established SSH, same SFTP v3 daemon | MINA SFTP client | 0.770 / 1.142 | 1.127 / 0.999 / 1.434 | 1.142 / 1.042 / 1.130 / 1.228 / 0.975 / 1.097 | 257,927.25 | 233,425.75 | Mixed |
| Clojure 55 | Read torrent name, length and info hash from bytes | ttorrent Torrent | 1.070 / 0.989 | 1.599 / 1.384 / 1.420 | 0.788 / 0.991 / 0.723 / 0.869 / 0.973 / 0.869 | 8,004.50 | 9,193.00 | Lower |
| Gleam 22 | FTPS verified TLS handshake and greeting on loopback | OTP ssl | 0.809 / 1.261 | 0.983 / 1.012 / 1.015 | 0.994 / 1.001 / 1.024 / 1.018 / 0.996 / 1.016 | 3,253,554.75 | 3,219,273.00 | Mixed |
| Gleam 24 | Read a 4 KiB file from a warmed local directory | OTP global + file:read_file | 1.120 / 0.878 | 0.940 / 0.829 / 0.858 | 0.839 / 0.818 / 0.862 / 0.934 / 0.910 / 0.790 | 50,232.50 | 62,594.00 | Lower |
| Gleam 43 | Assemble and verify two reversed 16 KiB blocks | OTP maps + crypto | 0.967 / 1.090 | 0.997 / 1.007 / 1.009 | 1.015 / 1.013 / 1.020 / 1.008 / 1.009 / 1.009 | 20,544.50 | 20,266.25 | Higher |
| Go 04 | Serve embedded Swagger CSS in memory | net/http ServeMux | 0.959 / 1.034 | 0.925 / 0.984 / 0.992 | 0.967 / 0.978 / 1.004 / 1.032 / 0.990 / 0.897 | 36,015.92 | 37,856.22 | Mixed |
| Go 07 | Decode 16 YAML mappings | yaml/v3 | 0.884 / 1.004 | 0.993 / 1.004 / 0.994 | 1.001 / 0.988 / 0.994 / 1.005 / 1.006 / 0.984 | 58,351.21 | 58,829.24 | Mixed |
| Go 08 | Reformat 16 TOML tables | go-toml/v2 | 1.017 / 0.926 | 0.991 / 0.999 / 1.004 | 0.997 / 1.003 / 1.004 / 1.001 / 1.005 / 1.002 | 19,830.44 | 19,790.06 | Mixed |
| Go 09 | Decode 16 XML records | encoding/xml | 0.919 / 1.000 | 0.987 / 1.001 / 1.022 | 0.997 / 1.005 / 1.004 / 0.998 / 1.007 / 0.997 | 34,850.68 | 34,863.09 | Mixed |
| Go 19 | Lazy filter and square 1024 ints to slice | lo/it | 1.041 / 0.951 | 1.104 / 0.937 / 0.991 | 1.020 / 0.984 / 1.005 / 1.038 / 1.035 / 1.052 | 3,048.47 | 2,942.77 | Mixed |
| Go 22 | Eager square of 1024 ints | lo | 0.943 / 1.028 | 0.989 / 1.036 / 1.018 | 1.026 / 1.008 / 1.009 / 0.979 / 0.953 / 0.985 | 2,469.37 | 2,458.21 | Mixed |
| Go 30 | Sum 1024 add, square and halve pipelines | Go nested calls | 0.917 / 1.043 | 1.282 / 1.287 / 1.280 | 1.287 / 1.285 / 1.285 / 1.360 / 1.359 / 1.363 | 735.59 | 553.42 | Higher |
| Go 32 | Select 32 SQLite rows to typed slice | sqlx.SelectContext | 0.893 / 1.026 | 0.890 / 0.875 / 0.880 | 0.878 / 0.873 / 0.874 / 0.841 / 0.836 / 0.762 | 17,078.78 | 20,063.94 | Lower |
| Go 35 | Parse one FTP completion reply | net/textproto | 0.976 / 1.016 | 0.197 / 0.200 / 0.204 | 0.216 / 0.203 / 0.203 / 0.216 / 0.256 / 0.228 | 286.71 | 1,262.73 | Lower |
| Go 37 | Implicit FTPS RETR 4 KiB with PROT P | jlaffaye/ftp | 0.987 / 1.139 | 1.031 / 1.033 / 1.044 | 1.029 / 1.050 / 1.034 / 1.072 / 1.025 / 1.024 | 2,123,770.33 | 2,021,436.96 | Higher |
| Go 49 | Read ircd TOML file with explicit server values | BurntSushi/toml | 0.838 / 1.038 | 0.995 / 1.006 / 1.008 | 1.013 / 0.982 / 0.995 / 0.965 / 1.002 / 0.994 | 14,382.30 | 14,499.04 | Mixed |
| Go 51 | Client STAT over net.Pipe to pkg/sftp | pkg/sftp client | 1.023 / 0.967 | 1.009 / 1.017 / 0.998 | 1.006 / 1.006 / 0.992 / 1.008 / 1.003 / 1.013 | 8,933.89 | 8,888.38 | Mixed |
| Go 53 | Open, read and close 4 KiB via SSH on loopback | x/crypto/ssh + pkg/sftp | 1.054 / 0.820 | 0.983 / 0.987 / 0.979 | 0.949 / 0.948 / 0.970 / 0.985 / 1.024 / 0.988 | 261,051.55 | 260,470.02 | Mixed |
| Go 57 | HTTP announce and decode one compact peer | net/http + anacrolix/bencode | 1.036 / 0.935 | 1.021 / 1.027 / 1.004 | 1.018 / 1.021 / 1.034 / 1.016 / 0.990 / 1.007 | 85,007.18 | 83,809.75 | Mixed |
| Go 59 | Assemble four reordered 16 KiB blocks and verify | Go copy + crypto/sha1 | 1.008 / 0.979 | 0.988 / 0.957 / 0.957 | 0.961 / 0.958 / 0.945 / 1.002 / 1.008 / 1.007 | 49,334.12 | 50,571.05 | Mixed |
| Go 60 | Announce twice, download and verify 16 KiB locally | Go + anacrolix single peer | 0.970 / 1.065 | 0.984 / 1.007 / 1.001 | 0.975 / 0.970 / 1.001 / 0.916 / 0.920 / 0.922 | 477,638.46 | 509,394.52 | Mixed |
| Roc 19 | Base64 encode 3072 ASCII bytes | Python base64 | 1.144 / 0.978 | 0.795 / 0.800 / 0.803 | 0.800 / 0.800 / 0.789 / 0.800 / 0.789 / 0.801 | 1,657.05 | 2,083.28 | Lower |
| Roc 48 | Verified fresh TCP and TLS 1.3 handshake, loopback | Python ssl + OpenSSL | 0.902 / 1.199 | 1.152 / 1.165 / 1.220 | 1.143 / 1.136 / 1.208 / 1.284 / 1.178 / 1.161 | 923,683.50 | 795,706.00 | Higher |

## Lower in the original comparison

| ID | Workload | Reference | Original ratios | PR 16 ratios | Latest ratios | libs ns | Reference ns | Latest |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Blood 01 | JSON decode and compact encode | Python json | 0.394 / 0.415 | 0.409 / 0.414 / 0.413 | 0.377 / 0.373 / 0.368 / 0.377 / 0.378 / 0.372 | 1,850.95 | 4,932.43 | Lower |
| Blood 02 | JSON with block comment and trailing comma to JSON | json5 + json | 0.003 / 0.005 | 0.003 / 0.003 / 0.003 | 0.003 / 0.003 / 0.003 / 0.003 / 0.003 / 0.003 | 846.35 | 313,401.46 | Lower |
| Blood 03 | TOML to JSON | tomllib + json | 0.244 / 0.099 | 0.173 / 0.180 / 0.173 | 0.160 / 0.169 / 0.167 / 0.171 / 0.171 / 0.167 | 2,059.17 | 12,218.24 | Lower |
| Blood 04 | YAML to JSON | ruamel.yaml safe + json | 0.038 / 0.029 | 0.030 / 0.029 / 0.031 | 0.024 / 0.025 / 0.025 / 0.029 / 0.026 / 0.027 | 3,496.11 | 138,758.75 | Lower |
| Blood 05 | XML round trip | ElementTree | 0.184 / 0.259 | 0.196 / 0.192 / 0.198 | 0.176 / 0.176 / 0.177 / 0.181 / 0.176 / 0.177 | 2,243.03 | 12,708.06 | Lower |
| Blood 06 | Base64 encode 3072 ASCII bytes | Python base64 | 0.078 / 0.061 | 0.088 / 0.087 / 0.085 | 0.076 / 0.075 / 0.077 / 0.077 / 0.076 / 0.077 | 281.28 | 3,667.87 | Lower |
| Blood 07 | Decode object and resolve JSON Pointer | json + jsonpointer | 0.182 / 0.149 | 0.158 / 0.151 / 0.158 | 0.149 / 0.150 / 0.149 / 0.150 / 0.149 / 0.149 | 867.47 | 5,811.52 | Lower |
| Blood 08 | Decode JSON and count tree nodes | Python json + recursive walk | 0.596 / 0.602 | 0.534 / 0.527 / 0.546 | 0.489 / 0.488 / 0.491 / 0.498 / 0.494 / 0.486 | 1,668.80 | 3,393.77 | Lower |
| Blood 09 | Decode object and select first item | json + JMESPath search | 0.165 / 0.182 | 0.208 / 0.206 / 0.215 | 0.200 / 0.202 / 0.201 / 0.201 / 0.214 / 0.215 | 1,478.22 | 7,324.90 | Lower |
| Blood 10 | Build string example from explicit schema example | Python json + example selection | 0.369 / 0.564 | 0.546 / 0.534 / 0.554 | 0.489 / 0.485 / 0.491 / 0.484 / 0.484 / 0.478 | 1,214.69 | 2,497.24 | Lower |
| Blood 11 | Decode and print one-leaf JSON tree | Python json + tree formatting | 0.139 / 0.234 | 0.185 / 0.188 / 0.191 | 0.181 / 0.176 / 0.183 / 0.179 / 0.176 / 0.177 | 925.53 | 5,190.59 | Lower |
| Blood 12 | Tokenise JSON and reconstruct source | Pygments JsonLexer | 0.157 / 0.097 | 0.126 / 0.124 / 0.127 | 0.111 / 0.111 / 0.107 / 0.112 / 0.113 / 0.110 | 1,151.12 | 10,432.33 | Lower |
| Blood 15 | QR render, verify minimum image size | zxing-cpp Python | 0.431 / 0.367 | 0.834 / 0.850 / 0.855 | 0.511 / 0.522 / 0.516 / 0.525 / 0.428 / 0.540 | 77,709.71 | 150,272.71 | Lower |
| Blood 21 | Bind one integer column | Python dict + int | 0.099 / 0.125 | 0.072 / 0.081 / 0.073 | 0.063 / 0.063 / 0.064 / 0.064 / 0.062 / 0.063 | 40.38 | 641.66 | Lower |
| Blood 24 | Combine two present integers | Python pair + sum | 0.117 / 0.157 | 0.094 / 0.108 / 0.108 | 0.079 / 0.080 / 0.083 / 0.083 / 0.080 / 0.080 | 25.24 | 315.54 | Lower |
| Blood 25 | Accumulate two validation failures | Python list comprehension | 0.224 / 0.222 | 0.264 / 0.254 / 0.262 | 0.215 / 0.224 / 0.229 / 0.225 / 0.222 / 0.223 | 105.29 | 469.69 | Lower |
| Blood 26 | Prefix sums of four integers to JSON | itertools.accumulate | 0.026 / 0.023 | 0.022 / 0.022 / 0.023 | 0.019 / 0.019 / 0.019 / 0.019 / 0.019 / 0.019 | 62.34 | 3,229.68 | Lower |
| Blood 27 | Project keys preserving duplicates | Python itemgetter | 0.141 / 0.175 | 0.121 / 0.130 / 0.119 | 0.105 / 0.109 / 0.107 / 0.109 / 0.107 / 0.106 | 56.34 | 525.46 | Lower |
| Blood 28 | First eight integers of lazy range to JSON | itertools.islice | 0.040 / 0.027 | 0.028 / 0.030 / 0.028 | 0.029 / 0.029 / 0.029 / 0.030 / 0.030 / 0.029 | 98.11 | 3,327.68 | Lower |
| Blood 29 | Two-worker double eight integers to JSON | ThreadPoolExecutor | 0.011 / 0.018 | 0.024 / 0.026 / 0.030 | 0.015 / 0.023 / 0.015 / 0.015 / 0.017 / 0.015 | 2,297.74 | 149,921.33 | Lower |
| Blood 30 | Collect eight successive values without errors | Python range + list | 0.102 / 0.113 | 0.068 / 0.069 / 0.067 | 0.063 / 0.063 / 0.062 / 0.062 / 0.063 / 0.062 | 199.50 | 3,185.96 | Lower |
| Blood 31 | Scalar HTML, escaped title and spec URL | Jinja2 Scalar template | 0.423 / 0.500 | 0.337 / 0.339 / 0.341 | 0.311 / 0.318 / 0.313 / 0.323 / 0.325 / 0.319 | 4,181.60 | 13,197.55 | Lower |
| Blood 32 | Swagger HTML, escaped title and spec URL | Jinja2 Swagger template | 0.669 / 0.432 | 0.368 / 0.374 / 0.376 | 0.367 / 0.374 / 0.373 / 0.378 / 0.379 / 0.374 | 4,833.97 | 12,867.04 | Lower |
| Blood 33 | Encode string schema with description | Python json | 0.289 / 0.207 | 0.260 / 0.263 / 0.260 | 0.233 / 0.235 / 0.238 / 0.233 / 0.233 / 0.229 | 664.94 | 2,857.18 | Lower |
| Blood 34 | Bind string query parameter from JSON | Python json | 0.536 / 0.641 | 0.448 / 0.459 / 0.452 | 0.426 / 0.458 / 0.438 / 0.445 / 0.427 / 0.426 | 563.96 | 1,308.14 | Lower |
| Blood 35 | Decode two arrow keys | prompt_toolkit VT100 | 0.028 / 0.027 | 0.024 / 0.024 / 0.024 | 0.023 / 0.023 / 0.023 / 0.023 / 0.023 / 0.024 | 154.04 | 6,635.12 | Lower |
| Blood 36 | Insert text and filter ASCII controls | Python re.sub | 0.408 / 0.466 | 0.340 / 0.333 / 0.331 | 0.275 / 0.288 / 0.269 / 0.287 / 0.283 / 0.282 | 264.75 | 933.02 | Lower |
| Blood 37 | Clip two printable rows to four cells | Python str slices | 0.204 / 0.197 | 0.211 / 0.203 / 0.218 | 0.165 / 0.171 / 0.167 / 0.169 / 0.171 / 0.167 | 93.06 | 551.06 | Lower |
| Blood 38 | Encode two form fields | urllib.parse.urlencode | 0.111 / 0.079 | 0.066 / 0.066 / 0.066 | 0.063 / 0.063 / 0.064 / 0.062 / 0.064 / 0.063 | 228.56 | 3,638.32 | Lower |
| Blood 39 | Parse and cap Retry-After in milliseconds | urllib3 Retry | 0.045 / 0.044 | 0.040 / 0.040 / 0.040 | 0.032 / 0.032 / 0.032 / 0.032 / 0.032 / 0.032 | 48.15 | 1,511.37 | Lower |
| Blood 40 | Repeated tag cookie encoding | urllib.parse.urlencode doseq | 0.139 / 0.136 | 0.116 / 0.121 / 0.116 | 0.106 / 0.103 / 0.110 / 0.109 / 0.109 / 0.107 | 311.27 | 2,885.36 | Lower |
| Blood 41 | Parse multiline SMTP reply code | smtplib.SMTP.getreply | 0.060 / 0.076 | 0.054 / 0.056 / 0.056 | 0.048 / 0.039 / 0.049 / 0.048 / 0.048 / 0.048 | 92.37 | 1,917.45 | Lower |
| Blood 42 | Parse positive POP3 status text | poplib.POP3 | 0.067 / 0.130 | 0.078 / 0.080 / 0.079 | 0.066 / 0.066 / 0.066 / 0.065 / 0.065 / 0.064 | 60.53 | 923.86 | Lower |
| Blood 43 | Parse mail and count headers | email.parser.BytesParser | 0.003 / 0.027 | 0.022 / 0.022 / 0.022 | 0.017 / 0.017 / 0.017 / 0.017 / 0.018 / 0.016 | 261.59 | 15,274.52 | Lower |
| Blood 44 | Parse FTP multiline reply code | ftplib.FTP.getresp | 0.068 / 0.068 | 0.069 / 0.071 / 0.069 | 0.063 / 0.062 / 0.063 / 0.063 / 0.063 / 0.063 | 116.31 | 1,854.70 | Lower |
| Blood 45 | Extract quoted FTP working directory | ftplib.parse257 | 0.055 / 0.046 | 0.076 / 0.079 / 0.077 | 0.063 / 0.064 / 0.065 / 0.062 / 0.062 / 0.062 | 42.10 | 670.73 | Lower |
| Blood 48 | Resolve relative virtual FTP path | posixpath | 0.313 / 0.325 | 0.264 / 0.257 / 0.270 | 0.233 / 0.232 / 0.237 / 0.231 / 0.228 / 0.225 | 194.55 | 838.61 | Lower |
| Blood 49 | Frame SFTP payload then Base64 | Python struct + base64 | 0.189 / 0.151 | 0.148 / 0.148 / 0.161 | 0.139 / 0.136 / 0.135 / 0.135 / 0.132 / 0.133 | 62.83 | 468.89 | Lower |
| Blood 50 | Accept SFTP v3 and prepare first STAT payload | Paramiko Message | 0.174 / 0.062 | 0.093 / 0.094 / 0.093 | 0.095 / 0.094 / 0.094 / 0.094 / 0.092 / 0.093 | 196.25 | 2,090.48 | Lower |
| Blood 51 | Confine path and drop dot segments | Python segment validation | 0.076 / 0.056 | 0.071 / 0.070 / 0.069 | 0.059 / 0.057 / 0.058 / 0.057 / 0.058 / 0.057 | 88.63 | 1,541.98 | Lower |
| Blood 52 | Bencode round trip | libtorrent | 0.093 / 0.050 | 0.101 / 0.099 / 0.098 | 0.091 / 0.089 / 0.090 / 0.089 / 0.089 / 0.086 | 348.53 | 3,899.16 | Lower |
| Blood 53 | Decode tracker interval from empty peer list | libtorrent bdecode | 0.186 / 0.104 | 0.223 / 0.211 / 0.219 | 0.202 / 0.204 / 0.193 / 0.196 / 0.196 / 0.193 | 234.83 | 1,196.48 | Lower |
| Blood 54 | Count piece availability bits in 256 bytes | Python int.bit_count | 0.377 / 0.359 | 0.273 / 0.265 / 0.267 | 0.213 / 0.215 / 0.214 / 0.219 / 0.215 / 0.216 | 146.96 | 683.27 | Lower |
| Blood 55 | Verify one three-byte piece | hashlib SHA-1 | 0.271 / 0.253 | 0.218 / 0.215 / 0.219 | 0.182 / 0.182 / 0.181 / 0.182 / 0.178 / 0.177 | 136.49 | 754.81 | Lower |
| Blood 56 | Validate single output path component | Python segment validation | 0.529 / 0.436 | 0.583 / 0.598 / 0.578 | 0.489 / 0.512 / 0.507 / 0.481 / 0.502 / 0.494 | 235.28 | 471.49 | Lower |
| Blood 57 | Parse and format IRC PRIVMSG | irctokens | 0.275 / 0.128 | 0.189 / 0.188 / 0.186 | 0.153 / 0.149 / 0.150 / 0.164 / 0.164 / 0.164 | 442.71 | 2,796.18 | Lower |
| Blood 58 | Build NICK and USER lines | irctokens | 0.686 / 0.512 | 0.721 / 0.715 / 0.710 | 0.582 / 0.586 / 0.585 / 0.608 / 0.608 / 0.596 | 1,191.65 | 2,005.55 | Lower |
| Blood 59 | Split and parse CRLF IRC frame | irctokens StatefulDecoder | 0.122 / 0.066 | 0.122 / 0.121 / 0.121 | 0.098 / 0.097 / 0.102 / 0.101 / 0.099 / 0.100 | 331.56 | 3,322.37 | Lower |
| Blood 60 | Encode SASL PLAIN payload | Python base64 | 0.360 / 0.277 | 0.356 / 0.341 / 0.357 | 0.361 / 0.350 / 0.351 / 0.365 / 0.356 / 0.369 | 120.89 | 338.54 | Lower |
| Blood 61 | Parse USER and capture username | irctokens | 0.445 / 0.286 | 0.417 / 0.429 / 0.410 | 0.336 / 0.312 / 0.305 / 0.325 / 0.324 / 0.327 | 542.19 | 1,673.12 | Lower |
| Blood 62 | Initialise proxy state and build upstream registration lines | irctokens + deque | 0.575 / 0.967 | 0.647 / 0.644 / 0.651 | 0.529 / 0.542 / 0.531 / 0.563 / 0.546 / 0.550 | 1,444.52 | 2,643.84 | Lower |
| Blood 64 | Decode CTCP ACTION arguments | Python re | 0.154 / 0.216 | 0.135 / 0.129 / 0.130 | 0.132 / 0.127 / 0.124 / 0.129 / 0.122 / 0.124 | 84.18 | 674.05 | Lower |
| Blood 65 | Format XDCC pack request | Python int + format | 0.140 / 0.106 | 0.111 / 0.115 / 0.109 | 0.096 / 0.096 / 0.094 / 0.097 / 0.097 / 0.098 | 26.73 | 277.26 | Lower |
| Clojure 05 | Parse TOML with 12 integer fields | TomlJ | 0.038 / 0.091 | 0.062 / 0.099 / 0.085 | 0.045 / 0.097 / 0.059 / 0.052 / 0.076 / 0.048 | 16,129.00 | 281,104.00 | Lower |
| Clojure 30 | Read bundled Scalar JS via warm handler | JDK classpath URL stream | 0.413 / 0.051 | 0.541 / 0.510 / 0.511 | 0.415 / 0.413 / 0.412 / 0.487 / 0.493 / 0.494 | 664,383.75 | 1,457,274.00 | Lower |
| Clojure 31 | Read bundled Swagger CSS via warm handler | JDK classpath URL stream | 0.349 / 0.305 | 0.312 / 0.313 / 0.295 | 0.223 / 0.232 / 0.234 / 0.304 / 0.310 / 0.297 | 14,575.50 | 54,801.25 | Lower |
| Clojure 39 | Read one UTF-8 CRLF frame from a byte stream | JDK BufferedReader | 0.477 / 0.424 | 0.687 / 0.617 / 0.599 | 0.455 / 0.458 / 0.455 / 0.839 / 0.854 / 0.829 | 686.25 | 982.00 | Lower |
| Clojure 51 | Server STAT size over established SSH, same MINA v3 client | MINA SFTP subsystem | 0.455 / 0.569 | 0.752 / 0.808 / 0.792 | 0.848 / 0.819 / 0.868 / 0.792 / 0.739 / 0.825 | 204,391.75 | 241,401.75 | Lower |
| Clojure 52 | Read file size from POSIX attributes below a fixed root | JDK NIO NOFOLLOW_LINKS | 0.420 / 0.561 | 0.396 / 0.431 / 0.519 | 0.727 / 0.737 / 0.730 / 0.585 / 0.485 / 0.475 | 2,750.00 | 4,366.25 | Lower |
| Clojure 56 | Count available pieces in a 1,024-bit field | JDK BitSet.valueOf and cardinality | 0.692 / 0.673 | 0.750 / 0.664 / 0.692 | 0.569 / 0.628 / 0.538 / 0.724 / 0.719 / 0.623 | 40.50 | 64.50 | Lower |
| Gleam 09 | QR medium ECC to Boolean grid | glqr | 0.978 / 0.969 | 0.989 / 0.989 / 0.997 | 0.992 / 0.996 / 1.011 / 0.989 / 0.994 / 0.990 | 1,855,210.50 | 1,859,071.75 | Mixed |
| Gleam 20 | Parse FTP greeting code and text | OTP ftp_response | 0.600 / 0.616 | 0.589 / 0.585 / 0.554 | 0.608 / 0.610 / 0.593 / 0.655 / 0.631 / 0.631 | 1,331.50 | 2,134.50 | Lower |
| Gleam 29 | Server nickname validation for 8 candidates | OTP re (compiled) | 0.058 / 0.057 | 0.056 / 0.056 / 0.057 | 0.048 / 0.049 / 0.048 / 0.047 / 0.046 / 0.048 | 171.50 | 3,570.75 | Lower |
| Gleam 30 | Latest 16 of 256 entries across two IRC channels | OTP lists + string | 0.770 / 0.767 | 0.680 / 0.766 / 0.714 | 0.752 / 0.752 / 0.750 / 0.755 / 0.727 / 0.745 | 7,663.00 | 10,352.25 | Lower |
| Gleam 31 | Bouncer filter 22 commands and strip untrusted tags | OTP sets | 0.253 / 0.274 | 0.255 / 0.257 / 0.257 | 0.237 / 0.238 / 0.238 / 0.283 / 0.288 / 0.284 | 447.75 | 1,698.00 | Lower |
| Gleam 35 | SFTP open, read 4 KiB and close on established SSH | OTP ssh_sftp | 0.740 / 0.843 | 0.739 / 0.761 / 0.769 | 0.824 / 0.784 / 0.754 / 0.752 / 0.774 / 0.790 | 432,630.25 | 540,948.00 | Lower |
| Gleam 38 | Authenticate SSH key, start v3 channel, stat file and close | OTP ssh_sftp | 0.469 / 0.909 | 0.994 / 0.995 / 0.992 | 1.027 / 0.998 / 1.021 / 0.976 / 0.992 / 0.976 | 3,626,749.75 | 3,670,677.50 | Mixed |
| Go 03 | Serve embedded Scalar JS in memory | net/http ServeMux | 0.587 / 0.626 | 0.952 / 1.010 / 1.049 | 0.916 / 1.017 / 0.993 / 0.886 / 0.912 / 0.954 | 895,982.54 | 968,554.79 | Mixed |
| Go 06 | Decode 16 JSON objects | encoding/json | 0.930 / 0.954 | 0.989 / 0.953 / 0.998 | 1.013 / 0.999 / 0.999 / 0.990 / 0.991 / 0.995 | 14,497.13 | 14,551.42 | Mixed |
| Go 12 | Encode a 192x192 QR image | gozxing | 0.928 / 0.960 | 0.979 / 0.999 / 1.007 | 1.104 / 1.005 / 1.002 / 1.002 / 1.001 / 0.978 | 162,132.74 | 162,011.37 | Mixed |
| Go 21 | Ordered parallel square of 1024 ints | lo/parallel | 0.134 / 0.114 | 0.087 / 0.076 / 0.076 | 0.079 / 0.078 / 0.077 / 0.126 / 0.135 / 0.118 | 29,337.96 | 302,069.59 | Lower |
| Go 24 | Intersect two sets of 768 ints into a slice | golang-set unsynchronised | 0.951 / 0.953 | 1.005 / 1.004 / 1.014 | 0.998 / 0.961 / 1.020 / 1.015 / 0.963 / 0.956 | 33,375.81 | 34,822.20 | Mixed |
| Go 31 | Map reordered columns of one SQLite row | sqlx.StructScan | 0.917 / 0.933 | 0.938 / 0.952 / 0.941 | 0.935 / 0.919 / 0.933 / 0.942 / 0.936 / 0.936 | 5,120.15 | 5,490.44 | Lower |
| Go 39 | Authenticate one mixed-case static username | Go locked map | 0.505 / 0.496 | 0.598 / 0.554 / 0.552 | 0.598 / 0.550 / 0.551 / 0.472 / 0.453 / 0.455 | 45.38 | 88.79 | Lower |
| Go 40 | Decode ftpd TOML with one user and defaults | BurntSushi/toml | 0.851 / 0.999 | 0.999 / 0.992 / 0.998 | 0.995 / 1.002 / 0.991 / 0.992 / 0.989 / 0.995 | 8,296.84 | 8,351.85 | Mixed |
| Go 45 | Parse one iroffer XDCC pack notice in MiB | strings.Fields + strconv | 0.712 / 0.910 | 0.793 / 0.809 / 0.806 | 0.792 / 0.787 / 0.806 / 0.785 / 0.824 / 0.810 | 120.26 | 148.86 | Lower |
| Go 50 | Encode a full SFTP v3 ATTRS reply | encoding/binary | 0.522 / 0.548 | 0.494 / 0.462 / 0.455 | 0.480 / 0.480 / 0.471 / 0.450 / 0.499 / 0.482 | 161.60 | 336.29 | Lower |
| Go 52 | Server STAT of a local file over net.Pipe | pkg/sftp server | 0.991 / 0.961 | 1.039 / 1.063 / 1.066 | 1.043 / 1.043 / 1.039 / 1.299 / 1.312 / 1.295 | 10,815.64 | 8,938.68 | Higher |
| Go 58 | Encode a length-prefixed block request | anacrolix/peer_protocol | 0.287 / 0.282 | 0.330 / 0.330 / 0.323 | 0.325 / 0.326 / 0.322 / 0.302 / 0.293 / 0.301 | 100.92 | 329.28 | Lower |
| Roc 01 | Scalar HTML, escaped title and spec URL | Jinja2 Scalar template | 0.133 / 0.316 | 0.304 / 0.303 / 0.304 | 0.301 / 0.307 / 0.303 / 0.311 / 0.311 / 0.309 | 1,908.15 | 6,236.51 | Lower |
| Roc 02 | Swagger HTML, escaped title and spec URL | Jinja2 Swagger template | 0.192 / 0.181 | 0.243 / 0.242 / 0.247 | 0.242 / 0.245 / 0.249 / 0.249 / 0.248 / 0.246 | 1,536.58 | 6,215.63 | Lower |
| Roc 03 | Decode JSON and count tree nodes | Python json + recursive walk | 0.217 / 0.757 | 0.982 / 0.986 / 1.005 | 0.980 / 1.003 / 1.015 / 1.022 / 1.030 / 1.017 | 1,950.33 | 1,919.73 | Mixed |
| Roc 04 | Resolve escaped pointer against a one-key object | jsonpointer | 0.061 / 0.155 | 0.182 / 0.179 / 0.185 | 0.182 / 0.184 / 0.186 / 0.192 / 0.189 / 0.192 | 479.98 | 2,557.05 | Lower |
| Roc 05 | Select first element by path | JMESPath search (warm cache) | 0.170 / 0.328 | 0.384 / 0.382 / 0.375 | 0.388 / 0.397 / 0.394 / 0.384 / 0.385 / 0.384 | 1,171.88 | 2,998.36 | Lower |
| Roc 06 | JSON decode and compact encode | Python json | 0.545 / 0.660 | 0.704 / 0.721 / 0.716 | 0.713 / 0.715 / 0.715 / 0.722 / 0.726 / 0.706 | 2,025.35 | 2,827.28 | Lower |
| Roc 07 | Check valid JSON | Python json.loads | 0.222 / 0.162 | 0.436 / 0.457 / 0.444 | 0.451 / 0.454 / 0.454 / 0.437 / 0.448 / 0.448 | 412.78 | 909.05 | Lower |
| Roc 08 | JSON with block comment and trailing comma to JSON | json5 + json | 0.006 / 0.006 | 0.007 / 0.008 / 0.007 | 0.008 / 0.008 / 0.007 / 0.007 / 0.007 / 0.008 | 1,142.45 | 152,278.02 | Lower |
| Roc 09 | TOML to JSON | tomllib + json | 0.189 / 0.169 | 0.215 / 0.215 / 0.215 | 0.220 / 0.219 / 0.208 / 0.224 / 0.223 / 0.226 | 1,338.47 | 6,152.62 | Lower |
| Roc 10 | XML round trip | ElementTree | 0.194 / 0.244 | 0.314 / 0.307 / 0.312 | 0.314 / 0.303 / 0.313 / 0.302 / 0.307 / 0.307 | 1,917.94 | 6,174.94 | Lower |
| Roc 11 | YAML to JSON | ruamel.yaml safe + json | 0.046 / 0.039 | 0.074 / 0.073 / 0.074 | 0.073 / 0.072 / 0.072 / 0.074 / 0.075 / 0.073 | 3,776.39 | 51,592.21 | Lower |
| Roc 13 | Decode and print one-leaf JSON tree | Python json + tree formatting | 0.328 / 0.274 | 0.338 / 0.342 / 0.336 | 0.326 / 0.337 / 0.332 / 0.395 / 0.348 / 0.345 | 1,046.08 | 3,087.60 | Lower |
| Roc 14 | JSON array to NDJSON | Python json | 0.290 / 0.216 | 0.259 / 0.302 / 0.302 | 0.291 / 0.303 / 0.300 / 0.236 / 0.306 / 0.302 | 1,296.23 | 4,309.35 | Lower |
| Roc 15 | One-property JSON to gron | Python json + assignment formatting | 0.239 / 0.212 | 0.246 / 0.248 / 0.246 | 0.234 / 0.245 / 0.238 / 0.245 / 0.238 / 0.236 | 595.89 | 2,486.10 | Lower |
| Roc 16 | Tokenise JSON and reconstruct source | Pygments JsonLexer | 0.353 / 0.382 | 0.580 / 0.582 / 0.586 | 0.590 / 0.591 / 0.591 / 0.587 / 0.580 / 0.584 | 3,110.52 | 5,287.87 | Lower |
| Roc 17 | Tokenise XML and reconstruct source | Pygments XmlLexer | 0.331 / 0.392 | 0.538 / 0.544 / 0.527 | 0.514 / 0.526 / 0.540 / 0.521 / 0.549 / 0.540 | 3,636.91 | 6,797.40 | Lower |
| Roc 18 | Colour policy for a TTY, NO_COLOR unset | Python TERM policy | 0.096 / 0.103 | 0.155 / 0.154 / 0.155 | 0.169 / 0.156 / 0.166 / 0.157 / 0.158 / 0.154 | 15.64 | 100.10 | Lower |
| Roc 26 | Decode two arrow keys | prompt_toolkit VT100 | 0.063 / 0.069 | 0.068 / 0.068 / 0.068 | 0.068 / 0.069 / 0.069 / 0.069 / 0.070 / 0.069 | 242.84 | 3,519.87 | Lower |
| Roc 27 | Insert text and filter ASCII controls | Python re.sub | 0.134 / 0.122 | 0.149 / 0.151 / 0.147 | 0.150 / 0.153 / 0.149 / 0.155 / 0.153 / 0.146 | 74.47 | 497.84 | Lower |
| Roc 28 | Clip two printable rows to four cells | Python str slices | 0.293 / 0.332 | 0.468 / 0.484 / 0.469 | 0.481 / 0.483 / 0.476 / 0.499 / 0.508 / 0.468 | 137.61 | 286.98 | Lower |
| Roc 29 | Render red ANSI span, 12 columns | Python ANSI formatting | 0.636 / 0.605 | 0.990 / 1.006 / 1.013 | 0.914 / 0.904 / 0.909 / 1.004 / 1.015 / 0.922 | 81.19 | 88.91 | Mixed |
| Roc 30 | Decode SGR mouse coordinates | Python re + bounds | 0.227 / 0.220 | 0.245 / 0.238 / 0.239 | 0.245 / 0.246 / 0.244 / 0.246 / 0.242 / 0.244 | 218.19 | 889.03 | Lower |
| Roc 31 | Parse FTP multiline reply code | ftplib.FTP.getresp | 0.250 / 0.194 | 0.227 / 0.228 / 0.231 | 0.222 / 0.229 / 0.228 / 0.227 / 0.230 / 0.229 | 237.55 | 1,039.45 | Lower |
| Roc 32 | Decode PASV host and port | ftplib.parse227 | 0.383 / 0.459 | 0.521 / 0.518 / 0.521 | 0.509 / 0.518 / 0.518 / 0.515 / 0.503 / 0.513 | 503.57 | 971.84 | Lower |
| Roc 33 | Encode two form fields | urllib.parse.urlencode | 0.179 / 0.179 | 0.205 / 0.200 / 0.202 | 0.199 / 0.201 / 0.201 / 0.200 / 0.205 / 0.202 | 386.21 | 1,911.49 | Lower |
| Roc 34 | Extract two Link targets | requests.parse_header_links | 0.541 / 0.715 | 0.633 / 0.633 / 0.642 | 0.633 / 0.649 / 0.652 / 0.625 / 0.634 / 0.636 | 860.36 | 1,349.40 | Lower |
| Roc 35 | Parse and cap Retry-After in milliseconds | urllib3 Retry | 0.097 / 0.094 | 0.097 / 0.098 / 0.097 | 0.103 / 0.102 / 0.102 / 0.101 / 0.100 / 0.100 | 91.27 | 898.68 | Lower |
| Roc 36 | Repeated tag cookie encoding | urllib.parse.urlencode doseq | 0.253 / 0.289 | 0.334 / 0.327 / 0.326 | 0.326 / 0.325 / 0.329 / 0.333 / 0.329 / 0.324 | 506.59 | 1,549.72 | Lower |
| Roc 37 | Parse and format IRC PRIVMSG | irctokens | 0.203 / 0.253 | 0.287 / 0.287 / 0.284 | 0.252 / 0.257 / 0.254 / 0.251 / 0.250 / 0.238 | 405.73 | 1,611.26 | Lower |
| Roc 38 | Parse and re-emit alternating status modes | Python mode iterator | 0.527 / 0.140 | 0.491 / 0.480 / 0.486 | 0.494 / 0.496 / 0.484 / 0.490 / 0.498 / 0.478 | 212.96 | 433.37 | Lower |
| Roc 39 | Parse PRIVMSG and select latest 5 of 32 | irctokens + list | 0.290 / 0.483 | 1.169 / 1.202 / 1.159 | 1.134 / 1.144 / 1.135 / 1.122 / 1.138 / 1.117 | 1,609.13 | 1,423.42 | Higher |
| Roc 40 | Encode SASL PLAIN payload | Python base64 | 0.392 / 0.348 | 0.496 / 0.504 / 0.506 | 0.494 / 0.485 / 0.485 / 0.502 / 0.504 / 0.493 | 75.72 | 154.95 | Lower |
| Roc 41 | Decode CTCP ACTION arguments | Python re | 0.198 / 0.239 | 0.223 / 0.225 / 0.225 | 0.240 / 0.234 / 0.226 / 0.221 / 0.227 / 0.216 | 83.79 | 371.60 | Lower |
| Roc 42 | Format XDCC pack request | Python int + format | 0.297 / 0.274 | 0.377 / 0.354 / 0.381 | 0.379 / 0.375 / 0.354 / 0.353 / 0.363 / 0.374 | 42.82 | 117.37 | Lower |
| Roc 43 | Build NICK and USER lines | irctokens | 0.710 / 0.838 | 0.807 / 0.804 / 0.806 | 0.749 / 0.753 / 0.744 / 0.733 / 0.741 / 0.715 | 803.22 | 1,096.32 | Lower |
| Roc 44 | Parse USER and capture username | irctokens | 0.431 / 0.374 | 0.441 / 0.430 / 0.429 | 0.385 / 0.384 / 0.392 / 0.386 / 0.402 / 0.387 | 372.28 | 957.17 | Lower |
| Roc 45 | Attach first account and resolve nick | Python re + session dictionaries | 0.738 / 0.750 | 0.681 / 0.692 / 0.680 | 0.729 / 0.725 / 0.720 / 0.601 / 0.590 / 0.583 | 320.24 | 487.53 | Lower |
| Roc 46 | Initialise proxy state and build upstream registration lines | irctokens + deque | 0.764 / 0.640 | 0.617 / 0.625 / 0.619 | 0.581 / 0.582 / 0.583 / 0.562 / 0.572 / 0.566 | 853.92 | 1,491.47 | Lower |
| Roc 47 | Decode one-message session snapshot | Python splitlines + irctokens | 0.409 / 0.412 | 0.377 / 0.380 / 0.376 | 0.341 / 0.352 / 0.352 / 0.349 / 0.348 / 0.341 | 739.09 | 2,140.91 | Lower |
| Roc 49 | Parse multiline SMTP reply code | smtplib.SMTP.getreply | 0.278 / 0.254 | 0.248 / 0.247 / 0.244 | 0.245 / 0.249 / 0.243 / 0.240 / 0.248 / 0.246 | 266.95 | 1,088.27 | Lower |
| Roc 50 | Parse positive POP3 status text | poplib.POP3 | 0.185 / 0.170 | 0.210 / 0.205 / 0.213 | 0.209 / 0.210 / 0.209 / 0.207 / 0.206 / 0.206 | 94.70 | 456.36 | Lower |
| Roc 51 | Parse mail and count headers | email.parser.BytesParser | 0.028 / 0.024 | 0.045 / 0.045 / 0.044 | 0.043 / 0.044 / 0.044 / 0.044 / 0.044 / 0.044 | 304.20 | 6,896.23 | Lower |
| Roc 52 | Frame SFTP payload then Base64 | Python struct + base64 | 0.396 / 0.388 | 0.530 / 0.511 / 0.525 | 0.526 / 0.514 / 0.536 / 0.501 / 0.543 / 0.514 | 106.34 | 201.36 | Lower |
| Roc 53 | Encode SFTP file size then Base64 | Paramiko SFTPAttributes | 0.127 / 0.100 | 0.135 / 0.136 / 0.139 | 0.136 / 0.136 / 0.133 / 0.117 / 0.140 / 0.137 | 127.65 | 937.15 | Lower |
| Roc 54 | Encode STAT request payload then Base64 | Paramiko Message | 0.205 / 0.195 | 0.248 / 0.248 / 0.252 | 0.246 / 0.248 / 0.244 / 0.244 / 0.248 / 0.242 | 156.34 | 636.01 | Lower |
| Roc 55 | Encode DATA reply payload then Base64 | Paramiko Message | 0.181 / 0.169 | 0.214 / 0.211 / 0.217 | 0.212 / 0.215 / 0.207 / 0.212 / 0.213 / 0.210 | 132.30 | 626.03 | Lower |
| Roc 56 | Bencode round trip | libtorrent | 0.446 / 0.457 | 0.512 / 0.512 / 0.514 | 0.506 / 0.510 / 0.509 / 0.531 / 0.535 / 0.527 | 1,060.42 | 2,054.88 | Lower |
| Roc 58 | Count piece availability bits in 256 bytes | Python int.bit_count | 0.612 / 0.622 | 0.475 / 0.503 / 0.465 | 0.466 / 0.478 / 0.478 / 0.477 / 0.490 / 0.483 | 174.60 | 366.77 | Lower |
| Roc 59 | Base64 peer handshake | Python struct + base64 | 0.552 / 0.449 | 0.662 / 0.657 / 0.653 | 0.638 / 0.653 / 0.651 / 0.634 / 0.668 / 0.644 | 147.99 | 226.02 | Lower |
