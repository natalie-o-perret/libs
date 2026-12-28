import gleam/bit_array
import gleam/json as encoding
import gleam/list
import gleam/result
import gleam/string
import gleam_data.{type Value, Array, Bool, DateTime, Null, Number, Object, Text}

@external(erlang, "gleam_data_ffi", "json_decode")
pub fn decode(input: String) -> Result(Value, String)

/// A single JSON number token, without whitespace or machine-number range limits.
@external(erlang, "gleam_data_ffi", "json_number")
pub fn valid_number(token: String) -> Bool

pub fn valid(input: String) -> Bool {
  result.is_ok(decode(input))
}

pub fn quote(input: String) -> String {
  encoding.string(input) |> encoding.to_string
}

pub fn encode(value: Value) -> Result(String, String) {
  render(value, 0, False)
}

pub fn pretty(value: Value) -> Result(String, String) {
  use output <- result.try(render(value, 0, True))
  Ok(output <> "\n")
}

pub fn format(input: String) -> Result(String, String) {
  use value <- result.try(decode(input))
  pretty(value)
}

/// Remove insignificant whitespace without changing key order or token spelling.
pub fn compact(input: String) -> Result(String, String) {
  use _ <- result.try(decode(input))
  strip(bit_array.from_string(input), False, <<>>)
  |> bit_array.to_string
  |> result.map_error(fn(_) { "invalid JSON string" })
}

// UTF-8 bytes outside ASCII cannot be a quote, escape or JSON whitespace.
fn strip(bytes: BitArray, quoted: Bool, out: BitArray) -> BitArray {
  case bytes {
    <<92, c, rest:bits>> if quoted -> strip(rest, True, <<out:bits, 92, c>>)
    <<34, rest:bits>> -> strip(rest, !quoted, <<out:bits, 34>>)
    <<c, rest:bits>> if !quoted && { c == 32 || c == 9 || c == 10 || c == 13 } ->
      strip(rest, False, out)
    <<c, rest:bits>> -> strip(rest, quoted, <<out:bits, c>>)
    _ -> out
  }
}

fn render(value: Value, depth: Int, pretty: Bool) -> Result(String, String) {
  case value {
    Null -> Ok("null")
    Bool(b) ->
      Ok(case b {
        True -> "true"
        False -> "false"
      })
    Text(s) | DateTime(s) -> Ok(quote(s))
    Number(n) ->
      case valid_number(n) {
        True -> Ok(n)
        False -> Error("invalid JSON number: " <> n)
      }
    Array(items) -> {
      use items <- result.try(
        list.try_map(items, fn(v) { render(v, depth + 1, pretty) }),
      )
      Ok(collection(items, "[", "]", depth, pretty))
    }
    Object(fields) -> {
      use fields <- result.try(
        gleam_data.entries(fields)
        |> list.try_map(fn(pair) {
          use value <- result.try(render(pair.1, depth + 1, pretty))
          let separator = case pretty {
            True -> ": "
            False -> ":"
          }
          Ok(quote(pair.0) <> separator <> value)
        }),
      )
      Ok(collection(fields, "{", "}", depth, pretty))
    }
  }
}

fn collection(
  items: List(String),
  open: String,
  close: String,
  depth: Int,
  pretty: Bool,
) -> String {
  case items, pretty {
    [], _ -> open <> close
    _, False -> open <> string.join(items, ",") <> close
    _, True -> {
      let pad = string.repeat("  ", depth + 1)
      open
      <> "\n"
      <> pad
      <> string.join(items, ",\n" <> pad)
      <> "\n"
      <> string.repeat("  ", depth)
      <> close
    }
  }
}
