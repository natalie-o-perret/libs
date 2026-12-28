//// Store only confirmed identity and channel names, and canonical missed lines.
//// Never persist password commands, channel keys or downstream registration.

import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam_irc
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
) -> Result(#(Store, Snapshot), String)

@external(erlang, "irc_store_ffi", "write")
pub fn write(store: Store, snapshot: Snapshot) -> Result(Nil, String)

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
) -> Result(#(Option(Store), Snapshot), String) {
  case path {
    None -> Ok(#(None, Snapshot(nick, [], [])))
    Some(path) -> {
      use pair <- result.try(open_database(
        path,
        password,
        host,
        port,
        tls,
        nick,
      ))
      let #(db, saved) = pair
      let loaded = {
        use _ <- result.try(validate(saved))
        let trimmed = Snapshot(..saved, lines: list.take(saved.lines, limit))
        use _ <- result.try(case saved == trimmed {
          True -> Ok(Nil)
          False -> write(db, trimmed)
        })
        Ok(#(Some(db), trimmed))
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

fn valid_line(line: String) -> Bool {
  case gleam_irc.parse(line) {
    Ok(gleam_irc.Message(command: "PRIVMSG", params: [_, _], ..) as m)
    | Ok(gleam_irc.Message(command: "NOTICE", params: [_, _], ..) as m) ->
      gleam_irc.format(m) == Ok(line)
    _ -> False
  }
}
