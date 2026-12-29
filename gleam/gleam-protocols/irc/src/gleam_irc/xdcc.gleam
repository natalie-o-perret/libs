import gleam/bit_array
import gleam/float
import gleam/int
import gleam/list
import gleam/result
import gleam/string

pub type Pack {
  Pack(number: Int, gets: Int, size: Int, filename: String)
}

@external(erlang, "irc_transport_ffi", "trim")
fn trim(input: String) -> String

pub fn parse_notice(text: String) -> Result(Pack, String) {
  case string.split_once(trim(text), "[") {
    Ok(#(prefix, rest)) -> {
      let parts =
        string.split(trim(prefix), " ") |> list.filter(fn(s) { s != "" })
      case parts, string.split_once(rest, "]") {
        ["#" <> number, gets], Ok(#(size, filename)) -> {
          use number <- result.try(parse_int(number))
          use gets <- result.try(case binary_split(gets, "x") {
            [digits, ""] -> parse_int(digits)
            _ -> Error("invalid pack number")
          })
          use size <- result.try(parse_size(trim(size)))
          let filename = trim(filename)
          case number > 0 && gets >= 0 && filename != "" {
            True -> Ok(Pack(number, gets, size, filename))
            False -> Error("invalid pack notice")
          }
        }
        _, _ -> Error("unrecognised pack notice")
      }
    }
    _ -> Error("unrecognised pack notice")
  }
}

fn parse_int(text: String) -> Result(Int, String) {
  int.parse(text) |> result.map_error(fn(_) { "invalid pack number" })
}

@external(erlang, "binary", "split")
fn binary_split(text: String, separator: String) -> List(String)

fn parse_size(text: String) -> Result(Int, String) {
  let bytes = bit_array.from_string(text)
  let length = bit_array.byte_size(bytes) - 1
  let #(raw, multiplier) = case bytes {
    <<head:bytes-size(length), c>> if c == 75 || c == 107 -> #(
      bit_array.to_string(head) |> result.unwrap(""),
      1024,
    )
    <<head:bytes-size(length), c>> if c == 77 || c == 109 -> #(
      bit_array.to_string(head) |> result.unwrap(""),
      1_048_576,
    )
    <<head:bytes-size(length), c>> if c == 71 || c == 103 -> #(
      bit_array.to_string(head) |> result.unwrap(""),
      1_073_741_824,
    )
    _ -> #(text, 1)
  }
  let raw = case string.contains(raw, ".") {
    True -> raw
    False -> raw <> ".0"
  }
  use value <- result.try(
    float.parse(raw) |> result.map_error(fn(_) { "invalid pack size" }),
  )
  case value >=. 0.0 && value <=. 8_000_000_000.0 {
    True -> Ok(float.truncate(value *. int.to_float(multiplier)))
    False -> Error("pack size out of range")
  }
}

pub fn request(number: Int) -> Result(String, String) {
  case number > 0 {
    True -> Ok("XDCC SEND #" <> int.to_string(number))
    False -> Error("invalid pack number")
  }
}
