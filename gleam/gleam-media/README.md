# gleam_media

Open local media files and archives on Gleam's Erlang target. Tested with
Gleam 1.19 and Erlang/OTP 29.

For media, install `ffprobe` and `ffmpeg` on PATH. For archives, build the
[libs-archive helper](../../tools/archive) with libarchive and put it on
PATH. Each feature needs only its own tools. The Erlang adapter passes
absolute file paths to executables as separate arguments and waits up to
30 seconds per command.

[Ecosystem comparison](../../docs/ecosystem/gleam.md#gleam-media)

## Library

```gleam
import gleam/result
import gleam_media as media
import gleam_media/archive

pub fn first_frame(path: String) {
  use details <- result.try(media.info(path))
  use pixels <- result.try(media.frame(path))
  Ok(#(details, pixels))
}

pub fn first_member(path: String) {
  archive.read(path, 0)
}
```

- `media.info(path)` inspects the first video stream excluding cover art
  and the first audio stream. It accepts PNG, JPEG, WebP, WAV, FLAC, MP3,
  Ogg, MOV/MP4, Matroska/WebM and AVI. Codec support depends on your
  FFmpeg build. The result includes `kind` (`Image`, `Audio` or `Video`),
  `width`, `height`, `sample_rate`, `channels`, `video_codec` and `audio_codec`.
  Absent streams use zero and empty strings.
- `media.frame(path)` returns a packed row-major RGB24 frame without
  autorotation. `media.audio(path)` returns up to a second of interleaved
  signed 16-bit little-endian PCM using the source rate and channel count.
  Both return a `BitArray` on success and reject absent streams and output
  above 128 MiB. Keep files unchanged between calls.
- `archive.entries(path)` lists regular files in order with their UTF-8
  `path` and uncompressed `size`. `archive.read(path, index)` returns a
  `BitArray` for one zero-based index, including empty files. The helper
  validates the whole archive without extraction. Limits include 64 MiB
  per file, 256 MiB overall and 1 MiB for a listing.

## CLI

Metadata goes to stdout as JSON. Each archive listing row contains the
size, a tab and the path. Binary commands emit raw bytes.

```sh
gleam build
gleam test
gleam run -m gleam_media_cli -- info clip.mp4
gleam run -m gleam_media_cli -- frame photo.png > frame.rgb
gleam run -m gleam_media_cli -- audio clip.mp4 > preview.pcm
gleam run -m gleam_media_cli -- entries files.zip
gleam run -m gleam_media_cli -- read files.zip 0 > first.bin
```
