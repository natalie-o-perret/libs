//// Store confirmed identity, channels, device positions and canonical missed lines.
//// Never persist password commands, channel keys or downstream registration.

import gleam/dict
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam_irc
import gleam_irc/internal/journal.{type Journal}
import gleam_irc/server

pub type Store

pub type Snapshot {
  Snapshot(nick: String, channels: List(String), lines: List(String))
}

@external(erlang, "irc_store_ffi", "open")
fn open_database(
  path: String,
  password: String,
  host: String,
  port: Int,
  tls: Bool,
  nick: String,
  network: String,
) -> Result(#(Store, Snapshot, Journal), String)

@external(erlang, "irc_store_ffi", "write")
pub fn write(
  store: Store,
  snapshot: Snapshot,
  history: Journal,
) -> Result(Nil, String)

@external(erlang, "irc_store_ffi", "close")
fn close_database(store: Store) -> Nil

pub fn close(store: Option(Store)) {
  case store {
    None -> Nil
    Some(db) -> close_database(db)
  }
}

pub fn open(
  path: Option(String),
  password: String,
  host: String,
  port: Int,
  tls: Bool,
  nick: String,
  limit: Int,
  network: String,
) -> Result(#(Option(Store), Snapshot, Journal), String) {
  case path {
    None -> Ok(#(None, Snapshot(nick, [], []), journal.new()))
    Some(path) -> {
      use pair <- result.try(open_database(
        path,
        password,
        host,
        port,
        tls,
        nick,
        network,
      ))
      let #(db, saved, history) = pair
      let loaded = {
        use _ <- result.try(validate(saved))
        use _ <- result.try(validate_history(history))
        let retained = journal.trim(history, limit)
        let trimmed = Snapshot(..saved, lines: list.take(saved.lines, limit))
        use _ <- result.try(case saved == trimmed && history == retained {
          True -> Ok(Nil)
          False -> write(db, trimmed, retained)
        })
        Ok(#(Some(db), trimmed, retained))
      }
      case loaded {
        Error(_) -> close_database(db)
        _ -> Nil
      }
      loaded
    }
  }
}

pub fn validate(saved: Snapshot) -> Result(Nil, String) {
  let channels = list.map(saved.channels, gleam_irc.casefold)
  case
    server.valid_nick(saved.nick)
    && list.length(channels) <= 100
    && list.unique(channels) == channels
    && list.all(saved.channels, server.valid_channel)
    && list.length(saved.lines) <= 1000
    && list.all(saved.lines, valid_line)
  {
    True -> Ok(Nil)
    False -> Error("invalid saved IRC session")
  }
}

pub fn validate_history(history: Journal) -> Result(Nil, String) {
  let first = history.last - list.length(history.lines)
  case
    first >= 0
    && list.length(history.lines) <= 1000
    && list.all(history.lines, valid_line)
    && dict.size(history.positions) <= 64
    && list.all(dict.to_list(history.positions), fn(pair) {
      journal.valid_id(pair.0) && pair.1 >= first && pair.1 <= history.last
    })
  {
    True -> Ok(Nil)
    False -> Error("invalid saved device history")
  }
}

fn valid_line(line: String) -> Bool {
  case gleam_irc.parse(line) {
    Ok(gleam_irc.Message(command: "PRIVMSG", params: [_, _], ..) as m)
    | Ok(gleam_irc.Message(command: "NOTICE", params: [_, _], ..) as m) ->
      gleam_irc.format(m) == Ok(line)
    _ -> False
  }
}
