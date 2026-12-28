import gleam/dynamic/decode
import gleam/int
import gleam/json
import gleam/list
import gleam/result
import gleam_media/error.{type Error, InvalidMedia}

pub type Stream {
  Stream(
    index: Int,
    kind: String,
    codec: String,
    width: Int,
    height: Int,
    rate: Int,
    channels: Int,
    cover: Bool,
  )
}

pub type Selection {
  Selection(format: String, video: Stream, audio: Stream)
}

const absent = Stream(-1, "", "", 0, 0, 0, 0, False)

fn stream() -> decode.Decoder(Stream) {
  use index <- decode.field("index", decode.int)
  use kind <- decode.optional_field("codec_type", "", decode.string)
  use codec <- decode.optional_field("codec_name", "", decode.string)
  use width <- decode.optional_field("width", 0, decode.int)
  use height <- decode.optional_field("height", 0, decode.int)
  use rate <- decode.optional_field("sample_rate", "0", decode.string)
  use channels <- decode.optional_field("channels", 0, decode.int)
  use cover <- decode.then(decode.optionally_at(
    ["disposition", "attached_pic"],
    0,
    decode.int,
  ))
  decode.success(Stream(
    index,
    kind,
    codec,
    width,
    height,
    int.parse(rate) |> result.unwrap(0),
    channels,
    cover != 0,
  ))
}

fn selection() -> decode.Decoder(Selection) {
  use format <- decode.then(decode.at(["format", "format_name"], decode.string))
  use tracks <- decode.field("streams", decode.list(stream()))
  let video =
    list.find(tracks, fn(s) { s.kind == "video" && !s.cover })
    |> result.unwrap(absent)
  let audio =
    list.find(tracks, fn(s) { s.kind == "audio" }) |> result.unwrap(absent)
  decode.success(Selection(format, video, audio))
}

pub fn parse(bytes: BitArray) -> Result(Selection, Error) {
  use tracks <- result.try(
    json.parse_bits(bytes, selection()) |> result.replace_error(InvalidMedia),
  )
  let Selection(format, video, audio) = tracks
  case Nil {
    _ if video == absent && audio == absent -> Error(InvalidMedia)
    _ if format == "" -> Error(InvalidMedia)
    _
      if video != absent
      && {
        video.index < 0
        || video.codec == ""
        || video.width <= 0
        || video.height <= 0
      }
    -> Error(InvalidMedia)
    _
      if audio != absent
      && {
        audio.index < 0
        || audio.codec == ""
        || audio.rate <= 0
        || audio.channels <= 0
      }
    -> Error(InvalidMedia)
    _ -> Ok(tracks)
  }
}
