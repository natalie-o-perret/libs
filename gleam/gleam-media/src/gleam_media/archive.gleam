//// Read regular files by ordinal without extracting anything to disk.

import gleam/bit_array
import gleam/int
import gleam/list
import gleam/result
import gleam/string
import gleam_media/error.{type Error, InvalidIndex, InvalidListing}
import gleam_media/internal/local_file

pub type Entry {
  Entry(size: Int, path: String)
}

const member_limit = 67_108_864

/// The entry's position is the index accepted by read.
pub fn entries(path: String) -> Result(List(Entry), Error) {
  use file <- result.try(local_file.resolve(path))
  use bytes <- result.try(local_file.run(
    "libs-archive",
    ["entries", file],
    1_048_576,
  ))
  parse(bytes)
}

/// Read a zero-based regular file index. An empty file is a successful read.
pub fn read(path: String, index: Int) -> Result(BitArray, Error) {
  case index < 0 {
    True -> Error(InvalidIndex)
    False -> {
      use file <- result.try(local_file.resolve(path))
      local_file.run(
        "libs-archive",
        ["read", file, int.to_string(index)],
        member_limit,
      )
    }
  }
}

@internal
pub fn parse(bytes: BitArray) -> Result(List(Entry), Error) {
  use text <- result.try(
    bit_array.to_string(bytes) |> result.replace_error(InvalidListing),
  )
  case text |> string.split("\n") |> list.reverse {
    ["", ..rows] -> rows |> list.reverse |> list.try_map(entry)
    _ -> Error(InvalidListing)
  }
}

fn entry(line: String) -> Result(Entry, Error) {
  case string.split(line, "\t") {
    [value, path] if path != "" -> {
      use size <- result.try(
        int.parse(value) |> result.replace_error(InvalidListing),
      )
      case size >= 0 && size <= member_limit && !string.contains(path, "\r") {
        True -> Ok(Entry(size, path))
        False -> Error(InvalidListing)
      }
    }
    _ -> Error(InvalidListing)
  }
}
