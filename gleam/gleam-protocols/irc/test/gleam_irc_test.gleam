import gleam/bit_array
import gleam/list
import gleam/option.{Some}
import gleam/result
import gleam/string
import gleam_irc
import gleam_irc/client
import gleam_irc/dcc
import gleam_irc/history
import gleam_irc/mode
import gleam_irc/sasl
import gleam_irc/server
import gleam_irc/transport.{type Socket}
import gleam_irc/xdcc
import gleeunit
import gleeunit/should

pub fn main() {
  gleeunit.main()
}

@external(erlang, "dcc_test_ffi", "loopback")
fn dcc_loopback(
  server: fn(Socket) -> Result(Nil, String),
  client: fn(Socket) -> Result(Nil, String),
) -> Result(Nil, String)

pub fn dcc_transfer_loopback_test() {
  let bytes = bit_array.concat(list.repeat(<<0, 1, 255>>, 10_000))
  dcc_loopback(fn(socket) { dcc.send_data(socket, bytes, 100) }, fn(socket) {
    use received <- result.try(dcc.receive_data(socket, 30_000, 100))
    let assert <<_:bytes-size(100), expected:bits>> = bytes
    case received == expected {
      True -> Ok(Nil)
      False -> Error("DCC transfer differs")
    }
  })
  |> should.equal(Ok(Nil))
}

pub fn mode_test() {
  let changes = mode.parse("+ov-k", ["alice", "bob", "secret"])
  mode.format(changes) |> should.equal(#("+ov-k", ["alice", "bob", "secret"]))
  let #(state, applied) =
    mode.apply(
      mode.new(),
      [
        mode.Change(True, "b", Some("*!*@host")),
        mode.Change(True, "b", Some("*!*@host")),
      ],
      fn(_) { mode.ListMode },
      fn(change) {
        case change.argument {
          Some(arg) -> Ok(arg)
          _ -> Error("missing argument")
        }
      },
    )
  list.length(applied) |> should.equal(1)
  mode.entries(state, "b") |> should.equal(["*!*@host"])
}

@external(erlang, "irc_test_ffi", "loopback")
fn loopback(
  server: fn(Socket) -> Result(Nil, String),
  client: fn(Socket) -> Result(Nil, String),
) -> Result(Nil, String)

pub fn parser_test() {
  let assert Ok(message) =
    gleam_irc.parse(
      "@time=t;label=hello\\sworld :nick!user@host PRIVMSG #test :hello world\r\n",
    )
  message.command |> should.equal("PRIVMSG")
  message.params |> should.equal(["#test", "hello world"])
  let assert Ok(wire) = gleam_irc.format(message)
  gleam_irc.parse(wire) |> should.equal(Ok(message))
  gleam_irc.parse("PRIVMSG #test :x\r\nQUIT")
  |> result.is_error
  |> should.be_true
  gleam_irc.parse("PING :" <> string_repeat("x", 511))
  |> result.is_error
  |> should.be_true
  gleam_irc.format(gleam_irc.message("PRIVMSG", ["#test\r\nQUIT", "hello"]))
  |> result.is_error
  |> should.be_true
  gleam_irc.casefold("[HELLO]^") |> should.equal("{hello}~")
}

pub fn wire_delimiters_test() {
  let assert Ok(message) = gleam_irc.parse(":é!u@host PRIVMSG #é :Hi! @🙂")
  message.params |> should.equal(["#é", "Hi! @🙂"])
  gleam_irc.parse("PING \u{301}token")
  |> should.equal(Ok(gleam_irc.message("PING", ["\u{301}token"])))
  list.each(["\r", "\n", "\u{0}"], fn(control) {
    gleam_irc.parse("PRIVMSG #é :a" <> control <> "b") |> should.be_error
    gleam_irc.ctcp("PING", "a" <> control <> "b") |> should.be_error
  })
}

pub fn command_bytes_test() {
  gleam_irc.casefold("É[\\]^HELLO") |> should.equal("é{|}~hello")
  gleam_irc.parse("pInG") |> should.equal(Ok(gleam_irc.message("PING", [])))
  gleam_irc.parse("001") |> should.equal(Ok(gleam_irc.message("001", [])))
  list.each(["12", "0000", "é", "A1B", "A.B", "@", "A["], fn(c) {
    gleam_irc.parse(c) |> should.be_error
    gleam_irc.format(gleam_irc.message(c, [])) |> should.be_error
  })
}

fn string_repeat(text: String, n: Int) -> String {
  list.repeat(text, n) |> gleam_string_concat
}

fn gleam_string_concat(parts: List(String)) -> String {
  case parts {
    [] -> ""
    [a, ..rest] -> a <> gleam_string_concat(rest)
  }
}

pub fn sasl_test() {
  sasl.plain("", "user", "pass", True) |> should.equal(Ok(["AHVzZXIAcGFzcw=="]))
  sasl.plain("", "user", "pass", False) |> result.is_error |> should.be_true
  sasl.external("") |> should.equal(["+"])
  sasl.chunks(string_repeat("A", 400)) |> list.length |> should.equal(2)
  let #(state, first) = sasl.scram(sasl.Sha256, "user", "pencil")
  let nonce = first |> gleam_string_drop_nonce
  sasl.next(state, "r=" <> nonce <> ",s=c2FsdA==,i=4096")
  |> result.is_error
  |> should.be_true
  let assert Ok(#(state, _)) =
    sasl.next(state, "r=" <> nonce <> "server,s=c2FsdA==,i=4096")
  sasl.next(state, "v=ZmFrZQ==") |> result.is_error |> should.be_true
}

fn gleam_string_drop_nonce(text: String) -> String {
  case string.split_once(text, ",r=") {
    Ok(pair) -> pair.1
    _ -> ""
  }
}

pub fn dcc_and_xdcc_test() {
  let assert Ok(offer) = dcc.parse_send("file.bin 2130706433 1234 99")
  dcc.format_send(offer) |> should.equal(Ok("SEND file.bin 2130706433 1234 99"))
  dcc.parse_send("../escape 2130706433 1234 99")
  |> result.is_error
  |> should.be_true
  dcc.parse_send("file 1 65536 99") |> result.is_error |> should.be_true
  dcc.acknowledgement(4_294_967_297) |> should.equal(Ok(<<1:32>>))
  let assert Ok(pack) = xdcc.parse_notice("#1 10x [12.5M] file.bin")
  pack.size |> should.equal(13_107_200)
}

pub fn history_test() {
  let assert Ok(store) = history.new(2)
  let m = gleam_irc.message("PRIVMSG", ["#test", "hello"])
  let store =
    store
    |> history.append(history.Entry(1, "1", "#test", m))
    |> history.append(history.Entry(2, "2", "#test", m))
    |> history.append(history.Entry(3, "3", "#test", m))
  let assert Ok(#(entries, complete)) =
    history.select(store, "#TEST", history.Latest, 1)
  complete |> should.be_false
  list.map(entries, fn(e) { e.id }) |> should.equal(["3"])
}

pub fn latest_channel_page_test() {
  let assert Ok(store) = history.new(8)
  let m = gleam_irc.message("PRIVMSG", ["#[x]", "hello"])
  let first = history.Entry(2, "2", "#[X]", m)
  let last = history.Entry(4, "4", "#{x}", m)
  let store =
    store
    |> history.append(history.Entry(1, "1", "#other", m))
    |> history.append(first)
    |> history.append(history.Entry(3, "3", "#other", m))
    |> history.append(last)
    |> history.append(history.Entry(5, "5", "#other", m))
  history.select(store, "#{X}", history.Latest, 2)
  |> should.equal(Ok(#([first, last], True)))
  history.select(store, "#[x]", history.Latest, 1)
  |> should.equal(Ok(#([last], False)))
  history.select(store, "#missing", history.Latest, 1)
  |> should.equal(Ok(#([], True)))
}

pub fn nick_alphabet_test() {
  server.valid_nick("AZ[\\]^`_az{|}0-9") |> should.be_true
  server.valid_nick(string.repeat("a", 30)) |> should.be_true
  server.valid_nick(string.repeat("a", 31)) |> should.be_false
  list.each(["", "0nick", "-a", "@", "a:", "a~", "é", "aé", "a.b"], fn(n) {
    server.valid_nick(n) |> should.be_false
  })
}

pub fn history_equal_timestamp_test() {
  let assert Ok(store) = history.new(10)
  let message = gleam_irc.message("PRIVMSG", ["#test", "hello"])
  let store =
    store
    |> history.append(history.Entry(1, "a", "#test", message))
    |> history.append(history.Entry(1, "b", "#test", message))
    |> history.append(history.Entry(1, "c", "#test", message))
  let assert Ok(#(entries, _)) =
    history.select(store, "#test", history.After(history.MessageId("a")), 10)
  list.map(entries, fn(e) { e.id }) |> should.equal(["b", "c"])
  let assert Ok(#(entries, _)) =
    history.select(
      store,
      "#test",
      history.Between(history.MessageId("c"), history.MessageId("a")),
      10,
    )
  list.map(entries, fn(e) { e.id }) |> should.equal(["b"])
}

pub fn routing_test() {
  let state = server.new("test") |> server.attach(1) |> server.attach(2)
  let assert Ok(#(state, _)) =
    server.handle(state, 1, gleam_irc.message("NICK", ["alice"]))
  let assert Ok(#(state, _)) =
    server.handle(state, 1, gleam_irc.message("USER", ["a", "0", "*", "Alice"]))
  let assert Ok(#(state, _)) =
    server.handle(state, 2, gleam_irc.message("NICK", ["bob"]))
  let assert Ok(#(state, _)) =
    server.handle(state, 2, gleam_irc.message("USER", ["b", "0", "*", "Bob"]))
  let assert Ok(#(_, deliveries)) =
    server.handle(state, 1, gleam_irc.message("PRIVMSG", ["bob", "hello"]))
  list.map(deliveries, fn(d) { d.client }) |> should.equal([2])
}

pub fn loopback_test() {
  loopback(fn(socket) { server.serve(socket, "test") }, fn(socket) {
    use _ <- result.try(client.register(socket, "alice", "alice", "Alice"))
    use welcome <- result.try(client.receive(socket))
    use _ <- result.try(case welcome.command {
      "001" -> Ok(Nil)
      _ -> Error("missing welcome")
    })
    use _ <- result.try(client.send(
      socket,
      gleam_irc.message("PING", ["token"]),
    ))
    use pong <- result.try(client.receive(socket))
    use _ <- result.try(case pong.params {
      ["token"] -> Ok(Nil)
      _ -> Error("bad PONG")
    })
    client.send(socket, gleam_irc.message("QUIT", []))
  })
  |> should.equal(Ok(Nil))
}

pub fn line_end_credentials_and_pack_boundaries_test() {
  gleam_irc.parse("pInG\r\n") |> should.equal(Ok(gleam_irc.message("PING", [])))
  gleam_irc.parse("PING\r\r\n") |> should.be_error
  let assert Ok([first, "+"]) =
    sasl.plain("", "a", string.repeat("x", 297), True)
  string.length(first) |> should.equal(400)
  sasl.plain("", "a", "x\u{0}y", True) |> should.be_error
  dcc.parse_send("x\\path 1 1 2") |> should.be_error
  xdcc.parse_notice(" #2 1x [1.5k] café  ")
  |> should.equal(Ok(xdcc.Pack(2, 1, 1536, "café")))
}

pub fn separators_preserve_optional_parts_test() {
  dcc.parse_send("  café   1  2  3   4  ")
  |> should.equal(Ok(dcc.Offer("café", 1, 2, 3, 4)))
  dcc.parse_send("a 1 2 3 4 5") |> should.be_error
  let assert Ok(msg) = gleam_irc.parse("@flag;a=b=c :n@host  piNg   :one two")
  msg.tags |> should.equal([#("flag", ""), #("a", "b=c")])
  msg.prefix |> should.equal(Some(gleam_irc.Prefix("n", "", "host")))
  msg.command |> should.equal("PING")
  msg.params |> should.equal(["one two"])
  gleam_irc.parse(":missing") |> should.be_error
}
