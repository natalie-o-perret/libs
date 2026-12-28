# Media and archives

From the repository root, install Blood 0.0.19, Clang and FFmpeg (including
`ffprobe`). For archive support, install libarchive development headers and
build the [shared reader](../../tools/archive/main.c).

```sh
cd blood
blood pkg fetch
mkdir -p target/media
blood build media.cli.main -o target/media/media
cc -std=c11 -O2 ../tools/archive/main.c -larchive -o target/media/libs-archive
export PATH="$PWD/target/media:$PATH"
blood test media
media info movie.mkv
media frame photo.png > frame.rgb
media audio movie.mkv > preview.s16le
media entries photos.zip
media read photos.zip 0 > first.png
```

All five library functions need `std.sys.Fs` and `std.sys.Process` and may
fail with `media.Error` or `std.sys.IoError`.

- `media.info(path)` returns `media.Info` for the first video stream excluding
  cover art and the first audio stream. The CLI writes JSON. Missing streams
  have zero dimensions or audio parameters and empty codec names.
- `media.frame(path)` and `media.audio(path)` return `Vec<u8>` for one RGB24
  frame in coded orientation or up to one second of interleaved signed 16-bit
  little-endian PCM at the original rate and channel count.
- `media.entries(path)` returns an ordered `Vec<media.Entry>`. The CLI writes
  one row per regular file with the byte count, a tab and the name.
  `media.read(path, index)` returns the bytes at a zero-based ordinal. Empty
  files and repeated names keep their positions. Neither call extracts to disk.

Only regular local files are accepted. Each tool runs directly with an argument
vector and a 30-second timeout. Metadata and listings are limited to 1 MiB,
decoded media to 128 MiB and archive members to 64 MiB with a 256 MiB total.

[Ecosystem comparison](../../docs/ecosystem/blood.md#media)
