//// All terminals share one upstream identity. Authentication, capabilities,
//// flow control and timeouts are local to each terminal.

import gleam/dict.{type Dict}
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam_irc.{type Message, Message, Prefix, message}
import gleam_irc/bouncer
import gleam_irc/internal/cap
import gleam_irc/server

pub type Terminal

pub opaque type Device {
  Device(
    welcomed: Bool,
    echo_enabled: Bool,
    deadline: Int,
    ping_at: Int,
    window: Int,
    count: Int,
  )
}

pub type Group {
  Group(
    clients: Dict(Terminal, Device),
    missed: List(String),
    replaying: Option(Terminal),
  )
}

@external(erlang, "irc_session_ffi", "output")
fn enqueue(id: Terminal, lines: List(String), replay: Bool) -> Bool

@external(erlang, "irc_session_ffi", "ready")
fn ready(id: Terminal) -> Nil

@external(erlang, "irc_session_ffi", "disconnect")
fn disconnect(id: Terminal) -> Nil

pub fn new(missed: List(String)) -> Group {
  Group(dict.new(), missed, None)
}

pub fn close_all(group: Group) {
  list.each(dict.keys(group.clients), disconnect)
}

pub fn detach(group: Group, id: Terminal) -> Group {
  disconnect(id)
  let replaying = case group.replaying == Some(id) {
    True -> None
    False -> group.replaying
  }
  Group(..group, clients: dict.delete(group.clients, id), replaying:)
}

fn update(group: Group, id: Terminal, device: Device) -> Group {
  Group(..group, clients: dict.insert(group.clients, id, device))
}

fn output(
  group: Group,
  id: Terminal,
  lines: List(String),
  replay: Bool,
) -> Group {
  case enqueue(id, lines, replay) {
    True -> group
    False -> detach(group, id)
  }
}

fn send(group: Group, id: Terminal, m: Message) -> Group {
  case gleam_irc.format(m) {
    Ok(wire) -> output(group, id, [wire], False)
    Error(_) -> group
  }
}

fn local(command: String, params: List(String)) {
  Message([], Some(Prefix("ircb.local", "", "")), command, params)
}

fn identity(nick: String, command: String, params: List(String)) {
  Message([], Some(Prefix(nick, "ircb", "localhost")), command, params)
}

pub fn attach(
  group: Group,
  id: Terminal,
  echo_enabled: Bool,
  limit: Int,
  time: Int,
  online: Bool,
  nick: String,
  channels: List(String),
) -> Group {
  case dict.size(group.clients) >= limit {
    True -> {
      let _ = enqueue(id, ["ERROR :Terminal limit reached\r\n"], False)
      disconnect(id)
      group
    }
    False -> {
      let device = Device(False, echo_enabled, time + 120, time + 60, time, 0)
      let group = update(group, id, device)
      ready(id)
      case online {
        True -> welcome(group, id, device, nick, channels)
        False -> group
      }
    }
  }
}

fn welcome(
  group: Group,
  id: Terminal,
  device: Device,
  nick: String,
  channels: List(String),
) {
  let joins =
    list.map(channels, fn(channel) { identity(nick, "JOIN", [channel]) })
  let greeting = local("001", [nick, "Attached to bouncer"])
  case list.try_map([greeting, ..joins], gleam_irc.format) {
    Error(_) -> detach(group, id)
    Ok(lines) -> {
      let group = update(group, id, Device(..device, welcomed: True))
      let group = output(group, id, lines, False)
      case dict.has_key(group.clients, id) {
        False -> group
        True -> playback(group, id, nick)
      }
    }
  }
}

fn playback(group: Group, id: Terminal, nick: String) {
  let done = local("NOTICE", [nick, "Replay complete"])
  case group.replaying, group.missed {
    None, [_, ..] -> {
      let assert Ok(end) = gleam_irc.format(done)
      let lines = list.reverse([end, ..group.missed])
      output(Group(..group, replaying: Some(id)), id, lines, True)
    }
    _, _ -> send(group, id, done)
  }
}

/// If the replay writer failed, offer the still-durable backlog to another
/// attached terminal. An old acknowledgement cannot clear a newer replay.
pub fn resume(group: Group, nick: String) -> Group {
  case group.replaying, group.missed {
    None, [_, ..] ->
      case
        list.find(dict.to_list(group.clients), fn(pair) { pair.1.welcomed })
      {
        Ok(#(id, _)) -> playback(group, id, nick)
        Error(_) -> group
      }
    _, _ -> group
  }
}

pub fn replayed(group: Group, id: Terminal) -> Group {
  case group.replaying == Some(id) {
    True -> Group(..group, missed: [], replaying: None)
    False -> group
  }
}

pub fn connected(group: Group, previous: String, nick: String) -> Group {
  dict.fold(group.clients, group, fn(group, id, device) {
    case device.welcomed {
      False -> welcome(group, id, device, nick, [])
      True -> {
        let notice = local("NOTICE", [nick, "Upstream reconnected"])
        let changes = case previous == nick {
          True -> [notice]
          False -> [identity(previous, "NICK", [nick]), notice]
        }
        case list.try_map(changes, gleam_irc.format) {
          Ok(lines) -> output(group, id, lines, False)
          Error(_) -> detach(group, id)
        }
      }
    }
  })
}

pub fn offline(group: Group, nick: String) -> Group {
  dict.fold(group.clients, group, fn(group, id, _) {
    send(
      group,
      id,
      local("NOTICE", [nick, "Upstream disconnected, reconnecting"]),
    )
  })
}

pub fn tick(group: Group, time: Int) -> Group {
  dict.fold(group.clients, group, fn(group, id, device) {
    case time {
      t if t >= device.deadline -> detach(group, id)
      t if t >= device.ping_at ->
        group
        |> update(id, Device(..device, ping_at: time + 60))
        |> send(id, message("PING", ["ircb"]))
      _ -> group
    }
  })
}

pub fn incoming(group: Group, m: Message, limit: Int) -> Group {
  case gleam_irc.format(m) {
    Error(_) -> group
    Ok(line) -> {
      let group =
        dict.fold(group.clients, group, fn(group, id, _) {
          output(group, id, [line], False)
        })
      case dict.size(group.clients), m.command, m.params {
        0, "PRIVMSG", [_, _] | 0, "NOTICE", [_, _] if limit > 0 ->
          Group(..group, missed: list.take([line, ..group.missed], limit))
        _, _, _ -> group
      }
    }
  }
}

/// Upstream echo-message is never negotiated. Only approved chat commands
/// are echoed, after a successful upstream write with untrusted tags removed.
pub fn outgoing(
  group: Group,
  sender: Terminal,
  nick: String,
  m: Message,
) -> Group {
  case m.command, m.params {
    "PRIVMSG", [target, _] | "NOTICE", [target, _] -> {
      // A message to ourselves returns through normal incoming delivery.
      case gleam_irc.casefold(target) == gleam_irc.casefold(nick) {
        True -> group
        False -> mirror(group, sender, nick, m)
      }
    }
    _, _ -> group
  }
}

fn mirror(group: Group, sender: Terminal, nick: String, m: Message) -> Group {
  let copy = identity(nick, m.command, m.params) |> server.fit_output
  case copy.command == m.command, gleam_irc.format(copy) {
    True, Ok(line) ->
      dict.fold(group.clients, group, fn(group, id, device) {
        case sender != id || device.echo_enabled {
          True -> output(group, id, [line], False)
          False -> group
        }
      })
    _, _ -> group
  }
}

pub fn command(
  group: Group,
  id: Terminal,
  m: Message,
  nick: String,
  online: Bool,
  time: Int,
) {
  case dict.get(group.clients, id) {
    Error(_) -> #(group, None)
    Ok(device) -> {
      let device = case time - device.window >= 2 {
        True -> Device(..device, window: time, count: 1, deadline: time + 120)
        False -> Device(..device, count: device.count + 1, deadline: time + 120)
      }
      let group = update(group, id, device)
      case m.command {
        _ if device.count > 40 -> #(detach(group, id), None)
        "QUIT" | "DETACH" -> #(detach(group, id), None)
        _ -> {
          ready(id)
          route(group, id, device, m, nick, online)
        }
      }
    }
  }
}

fn route(
  group: Group,
  id: Terminal,
  device: Device,
  m: Message,
  nick: String,
  online: Bool,
) {
  case m.command {
    "PING" -> #(send(group, id, message("PONG", m.params)), None)
    "PONG" -> #(group, None)
    "CAP" -> {
      let #(echo_enabled, reply) =
        cap.negotiate(nick, device.echo_enabled, m.params)
      let group =
        update(group, id, Device(..device, echo_enabled: echo_enabled))
      case reply {
        Some(response) -> #(send(group, id, response), None)
        None -> #(group, None)
      }
    }
    _ if !online -> #(
      send(
        group,
        id,
        local("NOTICE", [nick, "Upstream offline, command not sent"]),
      ),
      None,
    )
    _ ->
      case bouncer.filter(m) {
        Ok(clean) -> #(group, Some(clean))
        Error(_) -> #(
          send(group, id, local("NOTICE", [nick, "Command blocked by bouncer"])),
          None,
        )
      }
  }
}
