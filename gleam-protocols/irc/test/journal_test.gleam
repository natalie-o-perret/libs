import gleam/dict
import gleam/int
import gleam/list
import gleam/option.{None, Some}
import gleam/string
import gleam_irc/internal/journal.{Journal}
import gleam_irc/internal/networks
import gleam_irc/internal/storage
import gleeunit/should

pub fn labels_test() {
  journal.username("device-phone", None) |> should.equal(Ok("ircx"))
  journal.identify("regular") |> should.equal(Ok(None))
  journal.username("other", Some("desk-1_A"))
  |> should.equal(Ok("device-desk-1_A"))
  journal.identify("device-desk-1_A") |> should.equal(Ok(Some("desk-1_A")))
  journal.valid_id(string.repeat("a", 32)) |> should.be_true
  list.each(["", "a.b", "😊", "a b", "a\n", string.repeat("a", 33)], fn(bad) {
    journal.identify("device-" <> bad) |> should.be_error
    journal.username("nick", Some(bad)) |> should.be_error
  })
}

pub fn independent_cursors_test() {
  let assert Ok(first) = journal.register(journal.new(), "one")
  let assert Ok(second) = journal.register(first, "two")
  let history =
    second
    |> journal.record("discarded", 2)
    |> journal.record("earlier", 2)
    |> journal.record("later", 2)
    |> journal.confirm("one", 2)
  journal.backlog(history, "two") |> should.equal(["earlier", "later"])
  journal.backlog(history, "one") |> should.equal(["later"])
  let assert Ok(joined) = journal.register(history, "three")
  journal.backlog(joined, "three") |> should.equal(["earlier", "later"])
  journal.confirm(joined, "one", 4) |> should.equal(joined)
  journal.confirm(joined, "unknown", 3) |> should.equal(joined)
  journal.confirm(joined, "one", 1) |> should.equal(joined)
  journal.trim(joined, 0).lines |> should.equal([])
  journal.record(joined, "disabled", 0) |> should.equal(joined)
  let done = joined |> journal.confirm("two", 3) |> journal.confirm("one", 3)
  journal.backlog(done, "one") |> should.equal([])
  journal.backlog(done, "two") |> should.equal([])
  journal.backlog(done, "three") |> should.equal(["earlier", "later"])
  let assert Ok(seen) = journal.register(done, "one")
  journal.backlog(seen, "one") |> should.equal([])
  let anonymous = journal.new() |> journal.record("before", 2)
  let assert Ok(fresh) = journal.register(anonymous, "fresh")
  journal.backlog(fresh, "fresh") |> should.equal(["before"])
}

pub fn registration_bound_test() {
  let history =
    int.range(1, 65, journal.new(), fn(history, number) {
      let assert Ok(updated) = journal.register(history, int.to_string(number))
      updated
    })
  journal.register(history, "existing-typo") |> should.be_error
  journal.register(history, "1") |> should.equal(Ok(history))
}

pub fn validated_history_test() {
  let line = "PRIVMSG #room saved\r\n"
  let positions = dict.from_list([#("phone", 2)])
  storage.validate_history(Journal(3, [line], positions)) |> should.be_ok
  list.each(
    [
      Journal(4, [line], positions),
      Journal(1, [line], positions),
      Journal(2, ["PASS secret\r\n"], positions),
      Journal(3, [line], dict.from_list([#("bad.id", 2)])),
      Journal(-1, [], dict.new()),
    ],
    fn(history) { storage.validate_history(history) |> should.be_error },
  )
}

pub fn reject_unsafe_configuration_test() {
  let table =
    "[[network]]\nname='one'\nupstream_host='irc.invalid'\nupstream_port=6697\nlisten_port=0\n"
  list.each(
    [
      "",
      "network=[]",
      table <> "password='literal'",
      table <> "password_env='PATH'\nupstream_tls=false",
      table <> "password_env='PATH'\nlisten_host='0.0.0.0'",
      table <> "password_env='PATH'\nlisten_por=0",
      table <> "password_env='PATH'\nhistory_limit='5'",
      table <> "password_env='PATH'\nupstream_password='secret'",
    ],
    fn(text) { networks.parse(text) |> should.be_error },
  )
}
