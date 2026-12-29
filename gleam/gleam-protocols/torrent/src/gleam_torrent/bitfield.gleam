import gleam/bit_array
import gleam/int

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
  case pieces < 0 || pieces > max_pieces {
    True -> Error("invalid bitfield size")
    False -> {
      // The exact match checks both the total length and all zero pad bits.
      // Only a failed match needs a second check to report the specific error.
      let padding = int.bitwise_and(0 - pieces, 7)
      case field {
        <<_:size(pieces), 0:size(padding)>> -> Ok(Nil)
        _ ->
          case bit_array.bit_size(field) == pieces + padding {
            True -> Error("nonzero padding bits")
            False -> Error("wrong bitfield length")
          }
      }
    }
  }
}
