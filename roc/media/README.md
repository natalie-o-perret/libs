# Media and archives

Use Roc 0.1.0 and the pinned basic-cli 0.28.1 platform. Put `ffprobe` and
`ffmpeg` on PATH for media files. For archives, build the shared
[libs-archive helper](../../tools/archive) with libarchive and put it on
PATH. Each feature needs only its own tools.

[Ecosystem comparison](../../docs/ecosystem/roc.md#media)

## Library

Add `files: "../libs/roc/media/main.roc"` to your app dependencies. The CLI
is a [complete example](apps/media.roc).

```roc
import files.Media
import files.Archive

first_frame! = |path| {
    source = Media.open!(path)?
    Ok({ info: source.info(), pixels: source.frame!()? })
}

first_member! = |path| Archive.read!(path, 0)
```

All file arguments use basic-cli's `Path`. A string literal such as
`Media.open!("clip.mp4")` works directly. Pass a dynamic string through
`Path.utf8`. Each call runs a tool with a separate argument vector and a
30-second timeout. Keep the source unchanged between inspection and reading.

- `Media.open!` examines the first video stream excluding cover art, and
  the first audio stream. It accepts PNG, JPEG, WebP, WAV, FLAC, MP3, Ogg,
  MOV/MP4, Matroska/WebM and AVI. Codec support depends on your FFmpeg build.
- `source.info()` returns `kind` (`Image`, `Audio` or `Video`), `width`,
  `height`, `sample_rate`, `channels`, `video_codec` and `audio_codec`.
  Absent streams use zero and empty strings.
- `source.frame!()` returns one packed RGB24 frame in coded orientation.
  `source.audio!()` returns up to a second of interleaved signed 16-bit
  little-endian PCM using the source rate and channel count. Both return
  `List(U8)` on success and reject absent streams and output above 128 MiB.
- `Archive.entries!(path)` returns regular files in order with their UTF-8
  `path` and uncompressed `size`. `Archive.read!(path, index)` returns the
  exact bytes at a zero-based index, including empty entries. The helper
  validates the whole archive without extracting files to disk. Limits
  include 64 MiB per file, 256 MiB overall and 1 MiB for a listing.

## CLI

Run from `roc/`. Metadata goes to stdout as JSON. Each archive listing
row contains the size, a tab and the path. Binary commands emit raw bytes.

```sh
roc fmt --check media
roc check media/main.roc
roc test media/main.roc
roc build media/apps/media.roc --output=roc-media
./roc-media info clip.mp4
./roc-media frame photo.png > frame.rgb
./roc-media audio clip.mp4 > preview.pcm
./roc-media entries files.zip
./roc-media read files.zip 0 > first.bin
```
