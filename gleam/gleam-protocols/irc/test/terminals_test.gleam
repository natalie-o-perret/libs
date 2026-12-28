import gleam/dict
import gleam/list
import gleam/option.{None, Some}
import gleam/string
import gleam_irc.{message}
import gleam_irc/internal/journal
import gleam_irc/internal/terminals.{type Terminal}
import gleeunit/should

@external(erlang, "irc_terminals_test_ffi", "blocked")
fn blocked() -> Terminal

@external(erlang, "irc_terminals_test_ffi", "responsive")
fn responsive() -> Terminal

@external(erlang, "irc_terminals_test_ffi", "drained")
fn drained(id: Terminal) -> List(String)

fn connect(group, id) {
  terminals.attach(group, id, False, 16, 0, True, "shared", ["#a"])
}

pub fn stalled_device_isolated_test() {
  let slow = blocked()
  let fast = responsive()
  let group = terminals.new([]) |> connect(slow) |> connect(fast)
  let _ = drained(fast)
  let m = message("PRIVMSG", ["#a", "sample"])
  let group =
    list.fold(list.repeat(Nil, 80), group, fn(group, _) {
      let group = terminals.incoming(group, m, 2)
      drained(fast) |> should.equal(["PRIVMSG #a sample\r\n"])
      group
    })
  dict.keys(group.clients) |> should.equal([fast])
  group.missed |> should.equal([])
  terminals.close_all(group)
}

pub fn failed_replay_handoff_test() {
  let line = "PRIVMSG #a saved\r\n"
  let first = responsive()
  let second = responsive()
  let group = terminals.new([line]) |> connect(first) |> connect(second)
  group.replaying |> should.equal(Some(first))
  list.contains(drained(first), line) |> should.be_true
  list.contains(drained(second), line) |> should.be_false
  let group = group |> terminals.detach(first) |> terminals.resume("shared")
  list.contains(drained(second), line) |> should.be_true
  let stale = terminals.replayed(group, first)
  stale.missed |> should.equal([line])
  let done = terminals.replayed(stale, second)
  done.missed |> should.equal([])
  done.replaying |> should.equal(None)
  terminals.close_all(done)
}

pub fn keepalive_and_rate_limits_test() {
  let flood = responsive()
  let normal = responsive()
  let group = terminals.new([]) |> connect(flood) |> connect(normal)
  let pong = message("PONG", ["ircb"])
  let group =
    list.fold(list.repeat(Nil, 41), group, fn(group, _) {
      terminals.command(group, flood, pong, "shared", True, 0).0
    })
  dict.keys(group.clients) |> should.equal([normal])
  let group = terminals.tick(group, 60)
  list.contains(drained(normal), "PING ircb\r\n") |> should.be_true
  let assert #(group, None) =
    terminals.command(group, normal, pong, "shared", True, 61)
  let group = terminals.tick(group, 120)
  dict.size(group.clients) |> should.equal(1)
  let group = terminals.tick(group, 181)
  dict.size(group.clients) |> should.equal(0)
}

pub fn long_outgoing_text_test() {
  let first = responsive()
  let second = responsive()
  let group = terminals.new([]) |> connect(first) |> connect(second)
  let _ = drained(first)
  let _ = drained(second)
  let m = message("PRIVMSG", ["#a", string.repeat("x", 490)])
  let group = terminals.outgoing(group, first, "shared", m)
  drained(first) |> should.equal([])
  let assert [wire] = drained(second)
  string.starts_with(wire, ":shared!ircb@localhost PRIVMSG #a x")
  |> should.be_true
  { string.length(wire) <= 512 } |> should.be_true
  terminals.close_all(group)
}

pub fn changed_nick_on_reconnect_test() {
  let attached = responsive()
  let waiting = responsive()
  let group = terminals.new([]) |> connect(attached)
  let _ = drained(attached)
  let group =
    terminals.attach(group, waiting, False, 16, 0, False, "shared", [])
  let group = terminals.connected(group, "shared", "renamed")
  let assert [change, notice] = drained(attached)
  change |> should.equal(":shared!ircb@localhost NICK renamed\r\n")
  string.contains(notice, " NOTICE renamed ") |> should.be_true
  let assert [welcome, _] = drained(waiting)
  string.contains(welcome, " 001 renamed ") |> should.be_true
  terminals.close_all(group)
}

pub fn self_messages_arrive_once_test() {
  let first = responsive()
  let other = responsive()
  let group =
    terminals.attach(terminals.new([]), first, True, 16, 0, True, "shared", [])
    |> connect(other)
  let _ = drained(first)
  let _ = drained(other)
  list.each(["NOTICE", "PRIVMSG"], fn(command) {
    let m = message(command, ["{Me}", "self"])
    let group = terminals.outgoing(group, first, "[mE]", m)
    let _ = terminals.incoming(group, m, 10)
    drained(first) |> should.equal([command <> " {Me} self\r\n"])
    drained(other) |> should.equal([command <> " {Me} self\r\n"])
  })
  terminals.close_all(group)
}

fn named(group, id) {
  terminals.attach_device(
    group,
    id,
    False,
    Some("phone"),
    16,
    0,
    True,
    "shared",
    [],
  )
}

pub fn stale_ack_and_legacy_queue_test() {
  let first = responsive()
  let replacement = responsive()
  let old = "PRIVMSG #room shared\r\n"
  let fresh = "PRIVMSG #room new\r\n"
  let group = terminals.new([old]) |> named(first) |> terminals.resume("shared")
  list.contains(drained(first), old) |> should.be_false
  let group =
    group
    |> terminals.incoming(message("PRIVMSG", ["#room", "new"]), 10)
    |> terminals.detach(first)
    |> named(replacement)
    |> terminals.confirmed(first, 1)
  journal.backlog(group.history, "phone") |> should.equal([fresh])
  let replay = drained(replacement)
  list.contains(replay, old) |> should.be_false
  list.contains(replay, fresh) |> should.be_true
  let group = terminals.confirmed(group, replacement, 1)
  journal.backlog(group.history, "phone") |> should.equal([])
  let legacy = responsive()
  let group = connect(group, legacy)
  list.contains(drained(legacy), old) |> should.be_true
  terminals.close_all(group)
}
