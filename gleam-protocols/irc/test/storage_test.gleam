import gleam/list
import gleam/result
import gleam_irc/internal/storage.{Snapshot, validate}
import gleeunit/should

pub fn stored_identity_test() {
  let session = Snapshot("owner", ["#a", "&b"], [])
  validate(session) |> should.equal(Ok(Nil))
  validate(Snapshot(..session, nick: "bad nick"))
  |> result.is_error
  |> should.be_true
  validate(Snapshot(..session, channels: ["#a", "#A"]))
  |> result.is_error
  |> should.be_true
  validate(Snapshot(..session, channels: ["#a\r\nJOIN #b"]))
  |> result.is_error
  |> should.be_true
  validate(Snapshot(..session, channels: ["#a,key"]))
  |> result.is_error
  |> should.be_true
}

pub fn stored_message_test() {
  let m = ":a!user@host PRIVMSG #b :some text\r\n"
  let session = Snapshot("owner", [], [m, ":test NOTICE owner hello\r\n"])
  validate(session) |> should.equal(Ok(Nil))
  list.each(["PING fake\r\n", "PRIVMSG\r\n", m <> m, "NOTICE x hi\n"], fn(line) {
    validate(Snapshot(..session, lines: [line]))
    |> result.is_error
    |> should.be_true
  })
  validate(Snapshot(..session, lines: list.repeat(m, 1001)))
  |> result.is_error
  |> should.be_true
}
