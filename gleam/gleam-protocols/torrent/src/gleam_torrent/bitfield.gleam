import gleam/bit_array

const max_pieces = 134_217_728

fn padded_bits(count: Int) -> Int {
  { count + 7 } / 8 * 8
}

pub fn new(count: Int) -> Result(BitArray, String) {
  case count >= 0 && count <= max_pieces {
    True -> Ok(<<0:size(padded_bits(count))>>)
    False -> Error("invalid bitfield size")
  }
}

pub fn has(field: BitArray, index: Int) -> Bool {
  case index >= 0 {
    False -> False
    True ->
      case field {
        <<_:size(index), value:1, _:bits>> -> value == 1
        _ -> False
      }
  }
}

pub fn set(
  field: BitArray,
  index: Int,
  present: Bool,
) -> Result(BitArray, String) {
  case index >= 0 {
    False -> Error("negative piece index")
    True ->
      case field {
        <<before:bits-size(index), _:1, after:bits>> ->
          Ok(<<
            before:bits,
            {
              case present {
                True -> 1
                False -> 0
              }
            }:1,
            after:bits,
          >>)
        _ -> Error("piece index outside bitfield")
      }
  }
}

pub fn count(field: BitArray) -> Int {
  count_bits(field, 0)
}

fn count_bits(field: BitArray, acc: Int) -> Int {
  case field {
    <<n:1, rest:bits>> -> count_bits(rest, acc + n)
    _ -> acc
  }
}

pub fn validate(field: BitArray, pieces: Int) -> Result(Nil, String) {
  let size = bit_array.bit_size(field)
  let padding = size - pieces
  // Only the final byte can contain padding. Never allocate a second field.
  case pieces {
    n if n < 0 || n > max_pieces -> Error("invalid bitfield size")
    _ if padding < 0 || padding > 7 || size % 8 != 0 ->
      Error("wrong bitfield length")
    _ ->
      case field {
        <<_:size(pieces), 0:size(padding)>> -> Ok(Nil)
        _ -> Error("nonzero padding bits")
      }
  }
}
