import gleam/bit_array
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/order
import gleam/result

pub type Value {
  Integer(Int)
  Bytes(BitArray)
  Items(List(Value))
  Dictionary(List(#(BitArray, Value)))
}

pub fn decode(data: BitArray) -> Result(Value, String) {
  use _ <- result.try(case bit_array.byte_size(data) <= 16_777_216 {
    True -> Ok(Nil)
    False -> Error("bencode input exceeds 16 MiB")
  })
  use pair <- result.try(parse(data, 0))
  case pair {
    #(value, <<>>) -> Ok(value)
    _ -> Error("trailing bencode data")
  }
}

fn parse(data: BitArray, depth: Int) -> Result(#(Value, BitArray), String) {
  case depth > 128 {
    True -> Error("bencode nesting exceeds 128")
    False ->
      case data {
        // Short unsigned integers and length prefixes need no intermediate
        // tail or decimal accumulator. Leading zeroes still fall through.
        <<105, a, 101, tail:bits>> if a >= 48 && a <= 57 ->
          Ok(#(Integer(a - 48), tail))
        <<105, a, b, 101, tail:bits>>
          if a >= 49 && a <= 57 && b >= 48 && b <= 57
        -> Ok(#(Integer({ a - 48 } * 10 + b - 48), tail))
        <<105, rest:bits>> -> {
          let #(negative, input) = case rest {
            <<45, tail:bits>> -> #(True, tail)
            _ -> #(False, rest)
          }
          use #(magnitude, tail) <- result.try(decimal(input, 101, 19))
          case negative {
            True if magnitude > 0 && magnitude <= 9_223_372_036_854_775_808 ->
              Ok(#(Integer(0 - magnitude), tail))
            False if magnitude <= 9_223_372_036_854_775_807 ->
              Ok(#(Integer(magnitude), tail))
            _ -> Error("noncanonical or overflowing integer")
          }
        }
        <<108, rest:bits>> -> items(rest, depth + 1, [])
        <<100, rest:bits>> -> {
          use #(items, tail, _) <- result.try(dictionary(
            rest,
            depth + 1,
            [],
            None,
            None,
          ))
          Ok(#(items, tail))
        }
        <<n, _:bits>> if n >= 48 && n <= 57 -> {
          use pair <- result.try(read_bytes(data))
          Ok(#(Bytes(pair.0), pair.1))
        }
        _ -> Error("invalid bencode value")
      }
  }
}

// Read canonical ASCII decimals in place. A zero must be the only digit.
fn decimal(
  data: BitArray,
  end: Int,
  limit: Int,
) -> Result(#(Int, BitArray), String) {
  case data {
    <<d, n, rest:bits>> if n == end && d >= 48 && d <= 57 -> Ok(#(d - 48, rest))
    <<n, rest:bits>> if n >= 49 && n <= 57 ->
      digits(rest, end, n - 48, limit - 1)
    _ -> Error("invalid or noncanonical number")
  }
}

fn digits(
  data: BitArray,
  end: Int,
  acc: Int,
  left: Int,
) -> Result(#(Int, BitArray), String) {
  case data {
    <<n, rest:bits>> if n == end -> Ok(#(acc, rest))
    <<n, rest:bits>> if left > 0 && n >= 48 && n <= 57 ->
      digits(rest, end, acc * 10 + n - 48, left - 1)
    _ -> Error("unterminated or oversized number")
  }
}

fn read_bytes(data: BitArray) -> Result(#(BitArray, BitArray), String) {
  use #(size, tail) <- result.try(decimal(data, 58, 8))
  case tail {
    <<value:bytes-size(size), rest:bits>> -> Ok(#(value, rest))
    _ -> Error("truncated string")
  }
}

fn items(
  data: BitArray,
  depth: Int,
  acc: List(Value),
) -> Result(#(Value, BitArray), String) {
  case data {
    <<101, rest:bits>> -> Ok(#(Items(list.reverse(acc)), rest))
    _ -> {
      use pair <- result.try(parse(data, depth))
      items(pair.1, depth, [pair.0, ..acc])
    }
  }
}

/// Decode a top-level dictionary and retain one encoded value directly
/// from the input. All keys and values are still validated exactly once.
pub fn decode_with_field(
  data: BitArray,
  field: String,
) -> Result(#(Value, BitArray), String) {
  case bit_array.byte_size(data) > 16_777_216 {
    True -> Error("bencode input exceeds 16 MiB")
    False ->
      case data {
        <<100, rest:bits>> -> {
          use got <- result.try(dictionary(
            rest,
            1,
            [],
            Some(bit_array.from_string(field)),
            None,
          ))
          case got {
            #(_, <<>>, None) -> Error("missing key: " <> field)
            #(items, <<>>, Some(encoded)) -> Ok(#(items, encoded))
            _ -> Error("trailing bencode data")
          }
        }
        _ -> {
          use _ <- result.try(decode(data))
          Error("expected dictionary")
        }
      }
  }
}

fn dictionary(
  data: BitArray,
  depth: Int,
  acc: List(#(BitArray, Value)),
  target: Option(BitArray),
  found: Option(BitArray),
) -> Result(#(Value, BitArray, Option(BitArray)), String) {
  case data {
    <<101, rest:bits>> -> Ok(#(Dictionary(list.reverse(acc)), rest, found))
    _ -> {
      use key <- result.try(read_bytes(data))
      use _ <- result.try(case acc {
        [#(previous, _), ..] ->
          case compare_bytes(previous, key.0) {
            order.Lt -> Ok(Nil)
            _ -> Error("dictionary keys must be unique and sorted")
          }
        [] -> Ok(Nil)
      })
      use pair <- result.try(parse(key.1, depth))
      let found = case target {
        Some(want) if want == key.0 -> {
          let count = bit_array.bit_size(key.1) - bit_array.bit_size(pair.1)
          let assert <<raw:bits-size(count), _:bits>> = key.1
          Some(raw)
        }
        _ -> found
      }
      dictionary(pair.1, depth, [#(key.0, pair.0), ..acc], target, found)
    }
  }
}

pub fn encode(value: Value) -> Result(BitArray, String) {
  case value {
    Integer(n)
      if n >= -9_223_372_036_854_775_808 && n <= 9_223_372_036_854_775_807
    -> Ok(<<105, int.to_string(n):utf8, 101>>)
    Integer(_) -> Error("integer exceeds int64")
    Bytes(data) ->
      case bit_array.bit_size(data) % 8 == 0 {
        True ->
          Ok(<<int.to_string(bit_array.byte_size(data)):utf8, 58, data:bits>>)
        False -> Error("bencode strings must contain whole bytes")
      }
    Items(values) -> {
      use encoded <- result.try(list.try_map(values, encode))
      Ok(<<108, bit_array.concat(encoded):bits, 101>>)
    }
    Dictionary(pairs) -> {
      let pairs = list.sort(pairs, fn(a, b) { compare_bytes(a.0, b.0) })
      use _ <- result.try(unique(pairs))
      use encoded <- result.try(
        list.try_map(pairs, fn(pair) {
          use key <- result.try(encode(Bytes(pair.0)))
          use value <- result.try(encode(pair.1))
          Ok(<<key:bits, value:bits>>)
        }),
      )
      Ok(<<100, bit_array.concat(encoded):bits, 101>>)
    }
  }
}

fn unique(pairs: List(#(BitArray, Value))) -> Result(Nil, String) {
  case pairs {
    [a, b, ..] if a.0 == b.0 -> Error("duplicate dictionary key")
    [_, ..rest] -> unique(rest)
    [] -> Ok(Nil)
  }
}

/// Find an optional field in a decoded dictionary without constructing a
/// diagnostic string for a missing key.
@external(erlang, "torrent_ffi", "lookup")
pub fn lookup(
  fields: List(#(BitArray, Value)),
  key: String,
) -> Result(Value, Nil)

pub fn get(value: Value, key: String) -> Result(Value, String) {
  case value {
    Dictionary(pairs) ->
      lookup(pairs, key)
      |> result.map_error(fn(_) { "missing key: " <> key })
    _ -> Error("expected dictionary")
  }
}

pub fn bytes(value: Value) -> Result(BitArray, String) {
  case value {
    Bytes(data) -> Ok(data)
    _ -> Error("expected bytes")
  }
}

pub fn text(value: Value) -> Result(String, String) {
  use data <- result.try(bytes(value))
  bit_array.to_string(data) |> result.map_error(fn(_) { "invalid UTF-8" })
}

pub fn integer(value: Value) -> Result(Int, String) {
  case value {
    Integer(n) -> Ok(n)
    _ -> Error("expected integer")
  }
}

pub fn compare_bytes(a: BitArray, b: BitArray) -> order.Order {
  case a, b {
    <<>>, <<>> -> order.Eq
    <<>>, _ -> order.Lt
    _, <<>> -> order.Gt
    <<x, xs:bits>>, <<y, ys:bits>> ->
      case int.compare(x, y) {
        order.Eq -> compare_bytes(xs, ys)
        other -> other
      }
    _, _ -> order.Eq
  }
}
