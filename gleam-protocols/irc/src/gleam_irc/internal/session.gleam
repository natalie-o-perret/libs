//// The dedicated bouncer process owns both sockets. Only the local acceptor
//// and the socket event selection need BEAM-specific code.

import gleam/int
import gleam/io
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam_irc.{type Message, Message, Prefix, casefold, message}
import gleam_irc/auth.{type Credential}
import gleam_irc/bouncer
import gleam_irc/client
import gleam_irc/transport.{type Listener, type Socket}

pub type Network {
  Network(
    host: String,
    port: Int,
    tls: Bool,
    password: Option(String),
    limit: Int,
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
    missed: List(Message),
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
  nick: String,
) -> Result(Nil, String) {
  let acceptor = start(listener, credential)
  let time = now()
  let state =
    State(
      up: None,
      down: None,
      registered: False,
      nick: nick,
      channels: [],
      pending: [],
      missed: [],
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
  case event(a, s.up, s.down) {
    Stopped -> {
      close(s.up)
      close(s.down)
      Error("bouncer listener stopped")
    }
    Tick -> loop(a, n, tick(s, n))
    Attached(socket) -> loop(a, n, attach(s, socket))
    Closed(True) -> loop(a, n, retry(s))
    Closed(False) -> loop(a, n, detach(s))
    Incoming(True, m) -> {
      let next = upstream(s, m, n.limit)
      loop(a, n, case next.up {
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
      loop(a, n, case next.down {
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
    pending: list.take(list.append(s.channels, s.pending), 100),
    channels: [],
    retry_at: now() + s.delay,
    delay: int.min(30, s.delay * 2),
  )
}

fn connect(s: State, n: Network) -> State {
  case transport.connect(n.host, n.port, n.tls) {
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
          list.try_each(list.reverse(s.missed), fn(m) { client.send(socket, m) }),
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
      case s.down, m.command {
        None, "PRIVMSG" | None, "NOTICE" ->
          State(..s, missed: list.take([m, ..s.missed], limit))
        _, _ -> s
      }
    }
  }
}

fn without(channels: List(String), channel: String) {
  list.filter(channels, fn(c) { casefold(c) != casefold(channel) })
}

fn track(s: State, m: Message) -> State {
  let own = case m.prefix {
    Some(p) -> casefold(p.nick) == casefold(s.nick)
    None -> False
  }
  case m.command, m.params {
    "NICK", [nick] if own -> State(..s, nick: nick)
    "JOIN", [channel, ..] if own ->
      State(
        ..s,
        channels: list.take([channel, ..without(s.channels, channel)], 100),
        pending: without(s.pending, channel),
      )
    "PART", [channel, ..] if own ->
      State(..s, channels: without(s.channels, channel))
    "KICK", [channel, target, ..] ->
      case casefold(target) == casefold(s.nick) {
        True -> State(..s, channels: without(s.channels, channel))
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
