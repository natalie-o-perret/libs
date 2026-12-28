//// The session process owns the upstream, the terminal registry and the optional
//// state database. Commit durable changes before consuming the next event.

import gleam/int
import gleam/io
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam_irc.{type Message, casefold, message}
import gleam_irc/auth.{type Credential}
import gleam_irc/client
import gleam_irc/internal/journal.{type Journal}
import gleam_irc/internal/storage.{type Snapshot, type Store, Snapshot}
import gleam_irc/internal/terminals.{type Group, type Terminal}
import gleam_irc/server
import gleam_irc/transport.{type Listener, type Socket}

pub type Network {
  Network(
    label: String,
    host: String,
    port: Int,
    tls: Bool,
    password: Option(String),
    limit: Int,
    ca: Option(String),
    store: Option(Store),
    client_limit: Int,
  )
}

type Acceptor

type Event {
  Attached(Terminal, Bool, Option(String))
  Confirmed(Terminal, Int)
  Local(Terminal, Message)
  Detached(Terminal)
  Replayed(Terminal)
  Incoming(Message)
  Closed
  Tick
  Stopped
}

@external(erlang, "irc_session_ffi", "start")
fn start(listener: Listener, credential: Credential) -> Acceptor

@external(erlang, "irc_session_ffi", "event")
fn event(acceptor: Acceptor, up: Option(Socket)) -> Event

@external(erlang, "irc_session_ffi", "arm")
fn arm(socket: Socket) -> Bool

@external(erlang, "irc_session_ffi", "now_seconds")
fn now() -> Int

type State {
  State(
    label: String,
    up: Option(Socket),
    group: Group,
    registered: Bool,
    nick: String,
    channels: List(String),
    pending: List(String),
    // Rejoin intent survives transport loss while a JOIN is unconfirmed.
    wanted: List(String),
    retry_at: Int,
    delay: Int,
    ping_at: Int,
    upstream_deadline: Int,
  )
}

pub fn run(
  listener: Listener,
  credential: Credential,
  network: Network,
  saved: Snapshot,
  history: Journal,
) -> Result(Nil, String) {
  let acceptor = start(listener, credential)
  let time = now()
  let state =
    State(
      label: network.label,
      up: None,
      group: terminals.restore(saved.lines, history, network.limit),
      registered: False,
      nick: saved.nick,
      channels: [],
      pending: saved.channels,
      wanted: saved.channels,
      retry_at: time,
      delay: 1,
      ping_at: time,
      upstream_deadline: time,
    )
  loop(acceptor, network, connect(state, network))
}

fn loop(a: Acceptor, n: Network, s: State) -> Result(Nil, String) {
  use next <- result.try(step(a, n, s))
  let next = State(..next, group: terminals.resume(next.group, next.nick))
  let committed = case n.store {
    Some(store)
      if s.nick != next.nick
      || s.wanted != next.wanted
      || s.group.missed != next.group.missed
      || s.group.history != next.group.history
    ->
      storage.write(
        store,
        Snapshot(next.nick, next.wanted, next.group.missed),
        next.group.history,
      )
    _ -> Ok(Nil)
  }
  case committed {
    Ok(_) -> loop(a, n, next)
    Error(reason) -> {
      close(next.up)
      terminals.close_all(next.group)
      Error(reason)
    }
  }
}

fn step(a: Acceptor, n: Network, s: State) -> Result(State, String) {
  case event(a, s.up) {
    Stopped -> {
      close(s.up)
      terminals.close_all(s.group)
      Error("bouncer listener stopped")
    }
    Tick -> Ok(tick(s, n))
    Confirmed(id, position) ->
      Ok(State(..s, group: terminals.confirmed(s.group, id, position)))
    Attached(id, echo_enabled, label) ->
      Ok(
        State(
          ..s,
          group: terminals.attach_device(
            s.group,
            id,
            echo_enabled,
            label,
            n.client_limit,
            now(),
            s.registered,
            s.nick,
            s.channels,
          ),
        ),
      )
    Detached(id) -> Ok(State(..s, group: terminals.detach(s.group, id)))
    Replayed(id) -> Ok(State(..s, group: terminals.replayed(s.group, id)))
    Local(id, m) -> Ok(local(s, id, m))
    Closed -> Ok(retry(s))
    Incoming(m) -> {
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
  }
}

fn close(socket: Option(Socket)) {
  case socket {
    None -> Nil
    Some(s) -> transport.close(s)
  }
}

fn retry(s: State) -> State {
  close(s.up)
  let group = case s.registered {
    True -> terminals.offline(s.group, s.nick)
    False -> s.group
  }
  io.println(
    s.label
    <> "IRC upstream unavailable, retrying in "
    <> int.to_string(s.delay)
    <> "s",
  )
  State(
    ..s,
    group: group,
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
  let s = State(..s, group: terminals.tick(s.group, time))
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
          io.println(s.label <> "IRC upstream registered")
          State(
            ..s,
            group: terminals.connected(s.group, s.nick, nick),
            registered: True,
            nick: nick,
            delay: 1,
            ping_at: now() + 45,
            upstream_deadline: now() + 120,
          )
        }
      }
    }
    _, "432", _ | _, "433", _ | _, "464", _ | _, "465", _ if !s.registered ->
      retry(s)
    _, _, _ if !s.registered -> s
    _, _, _ -> {
      let s = track(s, m)
      State(..s, group: terminals.incoming(s.group, m, limit))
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

fn local(s: State, id: Terminal, m: Message) -> State {
  let #(group, command) =
    terminals.command(s.group, id, m, s.nick, s.registered, now())
  let s = State(..s, group: group)
  case s.up, command {
    Some(up), Some(clean) ->
      case client.send(up, clean) {
        Ok(_) -> State(..s, group: terminals.outgoing(group, id, s.nick, clean))
        Error(_) -> retry(s)
      }
    _, _ -> s
  }
}
