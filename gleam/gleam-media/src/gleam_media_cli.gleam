//// Command-line adapter. Only successful results go to stdout.

import gleam/bit_array
import gleam/int
import gleam/json
import gleam/list
import gleam/result
import gleam/string
import gleam_media as media
import gleam_media/archive
import gleam_media/error.{type Error, InvalidArguments, InvalidIndex}
import gleam_media/internal/local_file

@external(erlang, "gleam_media_ffi", "args")
fn args() -> List(String)

@external(erlang, "gleam_media_ffi", "write")
fn write(bytes: BitArray) -> Nil

@external(erlang, "gleam_media_ffi", "fail")
fn fail(reason: Error) -> Nil

@external(erlang, "gleam_media_ffi", "preview_enabled")
fn preview_enabled() -> Bool

fn dispatch(arguments: List(String), preview: Bool) -> Result(BitArray, Error) {
  case arguments, preview {
    [op, path], True if op == "info" || op == "frame" || op == "audio" -> {
      use file <- result.try(local_file.resolve(path))
      let limit = case op {
        "info" -> 1_048_576
        _ -> 134_217_728
      }
      use data <- result.try(local_file.run("libs-preview", [op, file], limit))
      case data {
        <<>> -> run(arguments)
        _ -> Ok(data)
      }
    }
    _, _ -> run(arguments)
  }
}

pub fn main() {
  case dispatch(args(), preview_enabled()) {
    Ok(bytes) -> write(bytes)
    Error(reason) -> fail(reason)
  }
}

@internal
pub fn run(arguments: List(String)) -> Result(BitArray, Error) {
  case arguments {
    ["info", path] -> media.info(path) |> result.map(metadata)
    ["frame", path] -> media.frame(path)
    ["audio", path] -> media.audio(path)
    ["entries", path] -> {
      use entries <- result.map(archive.entries(path))
      entries
      |> list.map(fn(e) { int.to_string(e.size) <> "\t" <> e.path <> "\n" })
      |> string.concat
      |> bit_array.from_string
    }
    ["read", path, index] -> {
      case index {
        "+" <> _ | "-" <> _ -> Error(InvalidIndex)
        _ -> {
          use number <- result.try(
            int.parse(index) |> result.replace_error(InvalidIndex),
          )
          archive.read(path, number)
        }
      }
    }
    _ -> Error(InvalidArguments)
  }
}

fn metadata(info: media.Info) -> BitArray {
  let kind = case info.kind {
    media.Image -> "image"
    media.Audio -> "audio"
    media.Video -> "video"
  }
  let text =
    json.object([
      #("kind", json.string(kind)),
      #("width", json.int(info.width)),
      #("height", json.int(info.height)),
      #("sample_rate", json.int(info.sample_rate)),
      #("channels", json.int(info.channels)),
      #("video_codec", json.string(info.video_codec)),
      #("audio_codec", json.string(info.audio_codec)),
    ])
    |> json.to_string
  bit_array.from_string(text <> "\n")
}
