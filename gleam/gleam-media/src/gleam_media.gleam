//// Inspect local media and decode bounded previews using FFmpeg.

import gleam/bit_array
import gleam/int
import gleam/list
import gleam/result
import gleam_media/error.{type Error, InvalidMedia, NoAudio, NoVideo, TooLarge}
import gleam_media/internal/local_file
import gleam_media/internal/probe

pub type Kind {
  Image
  Audio
  Video
}

/// Missing streams have empty codec names and zero-valued measurements.
pub type Info {
  Info(
    kind: Kind,
    width: Int,
    height: Int,
    sample_rate: Int,
    channels: Int,
    video_codec: String,
    audio_codec: String,
  )
}

const limit = 134_217_728

const formats =
  "png_pipe,jpeg_pipe,webp_pipe,wav,flac,mp3,ogg,mov,matroska,webm,avi"

const fields =
  "stream=index,codec_type,codec_name,width,height,sample_rate,channels:stream_disposition=attached_pic:format=format_name"

fn input(path: String) -> List(String) {
  [
    "-v",
    "error",
    "-protocol_whitelist",
    "file",
    "-format_whitelist",
    formats,
    "-i",
    path,
  ]
}

fn select(path: String) -> Result(probe.Selection, Error) {
  let args = ["-show_entries", fields, "-of", "json", ..input(path)]
  use bytes <- result.try(local_file.run("ffprobe", args, 1_048_576))
  probe.parse(bytes)
}

/// Inspect the first video stream excluding cover art, and the first audio stream.
pub fn info(path: String) -> Result(Info, Error) {
  use file <- result.try(local_file.resolve(path))
  use probe.Selection(format, video, audio) <- result.try(select(file))
  let kind = case format {
    _ if video.index < 0 -> Audio
    "png_pipe" | "jpeg_pipe" | "webp_pipe" -> Image
    _ -> Video
  }
  Ok(Info(
    kind,
    video.width,
    video.height,
    audio.rate,
    audio.channels,
    video.codec,
    audio.codec,
  ))
}

fn decode(
  path: String,
  index: Int,
  options: List(String),
  maximum: Int,
) -> Result(BitArray, Error) {
  let args =
    [
      "-hide_banner",
      "-nostdin",
      "-xerror",
      "-noautorotate",
      "-threads",
      "1",
      ..input(path)
    ]
    |> list.append([
      "-map",
      "0:" <> int.to_string(index),
      "-threads",
      "1",
      ..options
    ])
    |> list.append(["pipe:1"])
  local_file.run("ffmpeg", args, maximum)
}

/// First video frame or still image as packed row-major RGB24, without autorotation.
pub fn frame(path: String) -> Result(BitArray, Error) {
  use file <- result.try(local_file.resolve(path))
  use tracks <- result.try(select(file))
  let stream = tracks.video
  let size = stream.width * stream.height * 3
  case Nil {
    _ if stream.index < 0 -> Error(NoVideo)
    _ if size > limit -> Error(TooLarge)
    _ -> {
      let options = ["-frames:v", "1", "-pix_fmt", "rgb24", "-f", "rawvideo"]
      use bytes <- result.try(decode(file, stream.index, options, size))
      case bit_array.byte_size(bytes) == size {
        True -> Ok(bytes)
        False -> Error(InvalidMedia)
      }
    }
  }
}

/// Up to one second of interleaved signed 16-bit little-endian PCM.
pub fn audio(path: String) -> Result(BitArray, Error) {
  use file <- result.try(local_file.resolve(path))
  use tracks <- result.try(select(file))
  let stream = tracks.audio
  let stride = stream.channels * 2
  let size = stream.rate * stride
  case Nil {
    _ if stream.index < 0 -> Error(NoAudio)
    _ if size > limit -> Error(TooLarge)
    _ -> {
      let options = ["-t", "1", "-c:a", "pcm_s16le", "-f", "s16le"]
      use bytes <- result.try(decode(file, stream.index, options, size))
      case bytes != <<>> && bit_array.byte_size(bytes) % stride == 0 {
        True -> Ok(bytes)
        False -> Error(InvalidMedia)
      }
    }
  }
}
