//// The session process owns the upstream, the attached terminal and the optional
//// state database. Commit durable changes before consuming the next event.

import gleam/bit_array
import gleam/int
import gleam/io
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam_irc.{type Message, Message, Prefix, casefold, message}
import gleam_irc/auth.{type Credential}
import gleam_irc/bouncer
import gleam_irc/client
import gleam_irc/internal/storage.{type Snapshot, type Store, Snapshot}
import gleam_irc/server
import gleam_irc/transport.{type Listener, type Socket}

pub type Network {
  Network(
    host: String,
    port: Int,
    tls: Bool,
    password: Option(String),
    limit: Int,
    ca: Option(String),
    store: Option(Store),
  )
}

type Acceptor

type Event {
  Attached(Socket)
  Incoming(upstream: Bool, message: Message)
  Closed(upstream: Bool)
  Tick
  Stopped
}

@external(erlang, "irc_session_ffi", "start")
fn start(listener: Listener, credential: Credential) -> Acceptor

@external(erlang, "irc_session_ffi", "event")
fn event(acceptor: Acceptor, up: Option(Socket), down: Option(Socket)) -> Event

@external(erlang, "irc_session_ffi", "arm")
fn arm(socket: Socket) -> Bool

@external(erlang, "irc_session_ffi", "now_seconds")
fn now() -> Int

type State {
  State(
    up: Option(Socket),
    down: Option(Socket),
    registered: Bool,
    nick: String,
    channels: List(String),
    pending: List(String),
    // Rejoin intent survives transport loss while a JOIN is unconfirmed.
    wanted: List(String),
    missed: List(String),
    retry_at: Int,
    delay: Int,
    ping_at: Int,
    upstream_deadline: Int,
    local_deadline: Int,
    window: Int,
    count: Int,
  )
}

pub fn run(
  listener: Listener,
  credential: Credential,
  network: Network,
  saved: Snapshot,
) -> Result(Nil, String) {
  let acceptor = start(listener, credential)
  let time = now()
  let state =
    State(
      up: None,
      down: None,
      registered: False,
      nick: saved.nick,
      channels: [],
      pending: saved.channels,
      wanted: saved.channels,
      missed: saved.lines,
      retry_at: time,
      delay: 1,
      ping_at: time,
      upstream_deadline: time,
      local_deadline: time,
      window: time,
      count: 0,
    )
  loop(acceptor, network, connect(state, network))
}

fn loop(a: Acceptor, n: Network, s: State) -> Result(Nil, String) {
  use next <- result.try(step(a, n, s))
  let committed = case n.store {
    Some(store)
      if s.nick != next.nick
      || s.wanted != next.wanted
      || s.missed != next.missed
    -> storage.write(store, Snapshot(next.nick, next.wanted, next.missed))
    _ -> Ok(Nil)
  }
  case committed {
    Ok(_) -> loop(a, n, next)
    Error(reason) -> {
      close(next.up)
      close(next.down)
      Error(reason)
    }
  }
}

fn step(a: Acceptor, n: Network, s: State) -> Result(State, String) {
  case event(a, s.up, s.down) {
    Stopped -> {
      close(s.up)
      close(s.down)
      Error("bouncer listener stopped")
    }
    Tick -> Ok(tick(s, n))
    Attached(socket) -> Ok(attach(s, socket))
    Closed(True) -> Ok(retry(s))
    Closed(False) -> Ok(detach(s))
    Incoming(True, m) -> {
      let next = upstream(s, m, n.limit)
      Ok(case next.up {
        Some(socket) ->
          case arm(socket) {
            True -> next
            False -> retry(next)
          }
        None -> next
      })
    }
    Incoming(False, m) -> {
      let next = local(s, m)
      Ok(case next.down {
        Some(socket) ->
          case arm(socket) {
            True -> next
            False -> detach(next)
          }
        None -> next
      })
    }
  }
}

fn close(socket: Option(Socket)) {
  case socket {
    None -> Nil
    Some(s) -> transport.close(s)
  }
}

fn detach(s: State) -> State {
  close(s.down)
  State(..s, down: None)
}

fn retry(s: State) -> State {
  close(s.up)
  case s.down {
    Some(socket) -> {
      let _ =
        client.send(
          socket,
          message("ERROR", ["Upstream disconnected, retry later"]),
        )
      Nil
    }
    None -> Nil
  }
  io.println(
    "IRC upstream unavailable, retrying in " <> int.to_string(s.delay) <> "s",
  )
  State(
    ..detach(s),
    up: None,
    registered: False,
    pending: s.wanted,
    channels: [],
    retry_at: now() + s.delay,
    delay: int.min(30, s.delay * 2),
  )
}

fn connect(s: State, n: Network) -> State {
  let result = case n.tls {
    True -> transport.connect_tls(n.host, n.port, n.ca)
    False -> transport.connect(n.host, n.port, False)
  }
  case result {
    Error(_) -> retry(s)
    Ok(socket) -> {
      let opening = State(..s, up: Some(socket), upstream_deadline: now() + 30)
      let registration = {
        use _ <- result.try(case n.password {
          Some(pass) -> client.send(socket, message("PASS", [pass]))
          None -> Ok(Nil)
        })
        client.register(socket, s.nick, "ircb", s.nick)
      }
      case registration == Ok(Nil) && arm(socket) {
        True -> opening
        False -> retry(opening)
      }
    }
  }
}

fn tick(s: State, n: Network) -> State {
  let time = now()
  let s = case s.down != None && time >= s.local_deadline {
    True -> detach(s)
    False -> s
  }
  case s.up {
    None if time >= s.retry_at -> connect(s, n)
    None -> s
    Some(_) if time >= s.upstream_deadline -> retry(s)
    Some(_) if !s.registered -> s
    Some(socket) if time >= s.ping_at ->
      case client.send(socket, message("PING", ["ircb"])) {
        Ok(_) -> State(..s, ping_at: time + 45)
        Error(_) -> retry(s)
      }
    Some(socket) ->
      case s.pending {
        [] -> s
        [channel, ..rest] ->
          case client.send(socket, message("JOIN", [channel])) {
            Ok(_) -> State(..s, pending: rest)
            Error(_) -> retry(s)
          }
      }
  }
}

fn from_server(command: String, params: List(String)) -> Message {
  Message([], Some(Prefix("ircb.local", "", "")), command, params)
}

fn attach(s: State, socket: Socket) -> State {
  case s.down {
    Some(_) -> {
      let _ = client.send(socket, message("ERROR", ["Already attached"]))
      transport.close(socket)
      s
    }
    None -> {
      let s =
        State(
          ..s,
          down: Some(socket),
          local_deadline: now() + 120,
          window: now(),
          count: 0,
        )
      case arm(socket), s.registered {
        False, _ -> detach(s)
        True, False -> s
        True, True -> welcome(s)
      }
    }
  }
}

fn welcome(s: State) -> State {
  case s.down {
    None -> s
    Some(socket) -> {
      let output = {
        use _ <- result.try(client.send(
          socket,
          from_server("001", [s.nick, "Attached to bouncer"]),
        ))
        use _ <- result.try(
          list.try_each(s.channels, fn(channel) {
            client.send(
              socket,
              Message([], Some(Prefix(s.nick, "ircb", "localhost")), "JOIN", [
                channel,
              ]),
            )
          }),
        )
        use _ <- result.try(
          list.try_each(list.reverse(s.missed), fn(line) {
            transport.send(socket, bit_array.from_string(line))
          }),
        )
        client.send(socket, from_server("NOTICE", [s.nick, "Replay complete"]))
      }
      case output {
        Ok(_) -> State(..s, missed: [])
        Error(_) -> detach(s)
      }
    }
  }
}

fn upstream(s: State, m: Message, limit: Int) -> State {
  let s = case s.registered {
    True -> State(..s, upstream_deadline: now() + 120)
    False -> s
  }
  case s.up, m.command, m.params {
    None, _, _ -> s
    Some(socket), "PING", params ->
      case client.send(socket, message("PONG", params)) {
        Ok(_) -> s
        Error(_) -> retry(s)
      }
    _, "PONG", _ -> s
    _, "ERROR", _ -> retry(s)
    _, "001", [nick, ..] if !s.registered -> {
      case server.valid_nick(nick) {
        False -> retry(s)
        True -> {
          io.println("IRC upstream registered")
          welcome(
            State(
              ..s,
              registered: True,
              nick: nick,
              delay: 1,
              ping_at: now() + 45,
              upstream_deadline: now() + 120,
            ),
          )
        }
      }
    }
    _, "432", _ | _, "433", _ | _, "464", _ | _, "465", _ if !s.registered ->
      retry(s)
    _, _, _ if !s.registered -> s
    _, _, _ -> {
      let s = track(s, m)
      let s = case s.down {
        None -> s
        Some(socket) ->
          case client.send(socket, m) {
            Ok(_) -> s
            Error(_) -> detach(s)
          }
      }
      case s.down, m.command, m.params {
        None, "PRIVMSG", [_, _] | None, "NOTICE", [_, _] if limit > 0 ->
          case gleam_irc.format(m) {
            Ok(line) -> State(..s, missed: list.take([line, ..s.missed], limit))
            Error(_) -> s
          }
        _, _, _ -> s
      }
    }
  }
}

fn without(channels: List(String), channel: String) {
  list.filter(channels, fn(c) { casefold(c) != casefold(channel) })
}

fn forget(s: State, channel: String) -> State {
  State(
    ..s,
    channels: without(s.channels, channel),
    wanted: without(s.wanted, channel),
    pending: without(s.pending, channel),
  )
}

fn track(s: State, m: Message) -> State {
  let own = case m.prefix {
    Some(p) -> casefold(p.nick) == casefold(s.nick)
    None -> False
  }
  case m.command, m.params {
    "NICK", [nick] if own ->
      case server.valid_nick(nick) {
        True -> State(..s, nick: nick)
        False -> s
      }
    "JOIN", [channel, ..] if own ->
      case server.valid_channel(channel) {
        False -> s
        True ->
          State(
            ..s,
            wanted: list.take([channel, ..without(s.wanted, channel)], 100),
            channels: list.take([channel, ..without(s.channels, channel)], 100),
            pending: without(s.pending, channel),
          )
      }
    "PART", [channel, ..] if own -> forget(s, channel)
    "KICK", [channel, target, ..] ->
      case casefold(target) == casefold(s.nick) {
        True -> forget(s, channel)
        False -> s
      }
    _, _ -> s
  }
}

fn local(s: State, m: Message) -> State {
  let time = now()
  let s = case time - s.window >= 2 {
    True -> State(..s, window: time, count: 1, local_deadline: time + 120)
    False -> State(..s, count: s.count + 1, local_deadline: time + 120)
  }
  case s.down, m.command {
    None, _ -> s
    _, _ if s.count > 40 -> detach(s)
    _, "QUIT" | _, "DETACH" -> detach(s)
    Some(socket), "PING" ->
      case client.send(socket, message("PONG", m.params)) {
        Ok(_) -> s
        Error(_) -> detach(s)
      }
    _, "PONG" -> s
    _, _ if !s.registered -> detach(s)
    Some(socket), _ ->
      case s.up, bouncer.filter(m) {
        Some(up), Ok(clean) ->
          case client.send(up, clean) {
            Ok(_) -> s
            Error(_) -> retry(s)
          }
        _, _ -> {
          let _ =
            client.send(
              socket,
              from_server("NOTICE", [s.nick, "Command blocked by bouncer"]),
            )
          s
        }
      }
  }
}
