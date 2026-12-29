# Open local media and compressed files

Each language exposes library functions and a CLI. Choose the package
for your application.

| Language | Library and examples |
| --- | --- |
| Blood | [media](../blood/media/) |
| Clojure | [clojure-libs.data.media](../clojure/data/) |
| Gleam on Erlang | [gleam_media and gleam_media/archive](../gleam/gleam-media/) |
| Go | [go/data/media](../go/data/media/) |
| Roc | [Media and Archive](../roc/media/) |

## Install the readers

Media functions use `ffprobe` and `ffmpeg` on PATH. The archive functions
use a shared, read-only [libarchive adapter](../tools/archive/main.c).
Install just the tools needed by the functions you call.

On Ubuntu, run these commands from the repository root.

```sh
sudo apt-get install ffmpeg libarchive-dev build-essential
mkdir -p "$HOME/.local/bin"
cc -std=c11 -O2 tools/archive/main.c -larchive -o "$HOME/.local/bin/libs-archive"
export PATH="$HOME/.local/bin:$PATH"
```

The archive adapter targets POSIX with native gzip, bzip2, xz and Zstandard
filters. CI tests all five packages on Linux. Keep these system tools up to
date. For untrusted inputs, run decoders in a restricted environment with
resource limits. The limits below cover returned data and elapsed time.
Codec and archive libraries may allocate more memory internally.

### Optional low-latency CLI

On Linux with FFmpeg 6 or 7, build [libs-preview](../tools/preview/main.c)
to inspect and decode in one process. Keep the FFmpeg tools installed.

```sh
sudo apt-get install libavformat-dev libavcodec-dev libavutil-dev libswscale-dev
bash tools/preview/build.sh "$HOME/.local/bin/libs-preview"
export LIBS_PREVIEW=1
```

All five CLIs now use this helper for metadata, packed RGB conversion and
16-bit little-endian PCM WAV previews. Streams requiring filters or resampling
return to the usual FFmpeg path. Invalid files and tool failures still fail.
Each command starts its language runtime and checks the local path.
The library functions and archive commands retain their existing backends.
Unset `LIBS_PREVIEW` to use the original CLI path. CI runs both configurations.

## Common operations

| File type | Tested formats |
| --- | --- |
| Images | PNG, JPEG, WebP |
| Audio | WAV, FLAC, MP3, Ogg Vorbis |
| Video | MP4, MOV, Matroska, WebM, AVI |
| Archives | ZIP, TAR, 7z, compressed TAR |
| Compressed streams | gzip, bzip2, xz, Zstandard |

Use regular local files and leave them unchanged between operations.
Available codecs depend on the FFmpeg build. For example, MP4 tests use
H.264 and AAC. A filename extension alone does not establish a file's type.

All five CLIs take the same arguments. In the examples, replace `media`
with the command for your language.

```sh
media info movie.mp4
media frame photo.webp > frame.rgb
media audio movie.mp4 > preview.pcm
media entries reports.tar.gz
media read reports.tar.gz 0 > first.bin
```

- `info` reports JSON with `kind` (image, audio or video), `video_codec`,
  `width`, `height`, `audio_codec`, `sample_rate` and `channels`. Missing
  streams have zero numeric values and empty codec names.
- `frame` returns the first frame of the first video stream, excluding
  cover art, or the still image. The output is packed RGB24 in coded
  orientation, with three bytes per pixel and no row padding.
- `audio` returns up to one second of the first audio stream, interleaved
  signed 16-bit little-endian PCM at the source rate and channel count.
- `entries` lists regular files in archive order. Each UTF-8 line contains
  the uncompressed size in bytes, a tab and the path. A compressed TAR
  exposes its members. A single compressed stream exposes `data`. If a
  compressed payload starts with all zeros and contains no TAR headers,
  the reader preserves the bytes as `data`, even for an empty TAR.
- `read` returns the entire member at a zero-based position in that list.
  Empty files and repeated names keep their positions. The adapter does
  not write files to disk. The shell redirections above save output.

Each tool invocation has a 30-second timeout. Metadata and listings are
limited to 1 MiB and decoded previews to 128 MiB. The archive reader scans
the entire archive for each operation. It accepts up to 10,000 headers,
64 MiB per file and 256 MiB total uncompressed content. Links, encrypted
members, absolute paths and parent directory components are rejected.
Do not rely on the reader for integrity verification. For example, libarchive
can accept a gzip stream with an incorrect checksum. Nested archive formats
such as 7z inside gzip are outside the contract.

## Short-lived Clojure commands

For repeated use from shell scripts, compile the Clojure media entry point
in advance with Clojure CLI and JDK 21. From the repository root, choose a
new output directory and keep the dependencies on the build machine.

```sh
work=$(mktemp -d)
bash benchmarks/clojure/build-media.sh "$work/aot"
"$work/aot/media" info image.png
"$work/aot/media" read sample.zip 0 > first.bin
```

The launcher uses the same reader and checks. It caps HotSpot compilation
at tier 1 to reduce startup cost. Rebuild after changing code or dependencies.
For repeated calls inside a running JVM use the library directly. See the
[startup measurements](../benchmarks/clojure/README.md#optional-media-launcher).

## Verify the output

Install `libarchive-tools` and `zstd` in addition to the readers above.
The [conformance suite](../tools/check_media.py) generates images, stereo
impulses, short videos and archives locally. It checks metadata, raw bytes
and failures, including a corrupt ZIP and a playlist. For example, from
the repository root with Go installed, run

```sh
(cd go/data && GOWORK=off go build -o "$HOME/.local/bin/go-media" ./media/cmd/media)
python3 tools/check_media.py go-media
```

See the [Media workflow](../.github/workflows/media.yml) for all five builds.
