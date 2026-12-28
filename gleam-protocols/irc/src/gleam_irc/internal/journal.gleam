//// A network stores each message once. Device positions refer to the same
//// newest-first window, so a reconnect cannot drain a sibling's backlog.

import gleam/dict.{type Dict}
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string

pub type Journal {
  Journal(last: Int, lines: List(String), positions: Dict(String, Int))
}

pub fn new() -> Journal {
  Journal(0, [], dict.new())
}

pub fn valid_id(label: String) -> Bool {
  label != ""
  && string.length(label) <= 32
  && list.all(string.to_graphemes(label), fn(c) {
    string.contains(
      "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-",
      c,
    )
  })
}

pub fn username(nick: String, label: Option(String)) -> Result(String, String) {
  case label {
    // Reserve the marker for explicit opt-in even if a nick has that prefix.
    None ->
      case nick {
        "device-" <> _ -> Ok("ircx")
        _ -> Ok(nick)
      }
    Some(name) ->
      case valid_id(name) {
        True -> Ok("device-" <> name)
        False -> Error("invalid IRC_DEVICE_ID")
      }
  }
}

pub fn identify(user: String) -> Result(Option(String), String) {
  case user {
    "device-" <> name ->
      case valid_id(name) {
        True -> Ok(Some(name))
        False -> Error("invalid device label")
      }
    _ -> Ok(None)
  }
}

pub fn register(j: Journal, name: String) -> Result(Journal, String) {
  case valid_id(name), dict.has_key(j.positions, name), dict.size(j.positions) {
    False, _, _ -> Error("Invalid device label")
    True, True, _ -> Ok(j)
    True, _, n if n >= 64 -> Error("Device limit reached")
    True, _, _ ->
      // Only a new label starts at the beginning of the retained window.
      Ok(
        Journal(
          ..j,
          positions: dict.insert(
            j.positions,
            name,
            j.last - list.length(j.lines),
          ),
        ),
      )
  }
}

pub fn backlog(j: Journal, name: String) -> List(String) {
  case dict.get(j.positions, name) {
    Error(_) -> []
    Ok(position) -> list.take(j.lines, j.last - position) |> list.reverse
  }
}

/// Retain a bounded window for new devices even when every known ID is current.
pub fn trim(j: Journal, limit: Int) -> Journal {
  let oldest = int.max(0, j.last - limit)
  let positions = dict.map_values(j.positions, fn(_, n) { int.max(oldest, n) })
  Journal(j.last, list.take(j.lines, limit), positions)
}

pub fn record(j: Journal, line: String, limit: Int) -> Journal {
  case limit <= 0 {
    True -> j
    False -> trim(Journal(j.last + 1, [line, ..j.lines], j.positions), limit)
  }
}

/// Each writer is FIFO. A completed write confirms all earlier batches too.
pub fn confirm(j: Journal, name: String, position: Int) -> Journal {
  case dict.get(j.positions, name) {
    Ok(previous) if position > previous && position <= j.last ->
      Journal(..j, positions: dict.insert(j.positions, name, position))
    _ -> j
  }
}
