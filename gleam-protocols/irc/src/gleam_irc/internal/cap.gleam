//// CAP is local to one terminal. The shared upstream never requests echoes.

import gleam/option.{type Option, None, Some}
import gleam_irc.{type Message, message}

pub fn negotiate(
  nick: String,
  echo_enabled: Bool,
  params: List(String),
) -> #(Bool, Option(Message)) {
  case params {
    ["LS", ..] -> #(echo_enabled, reply(nick, "LS", "echo-message"))
    ["LIST"] -> {
      let enabled = case echo_enabled {
        True -> "echo-message"
        False -> ""
      }
      #(echo_enabled, reply(nick, "LIST", enabled))
    }
    ["REQ", "echo-message"] -> #(True, reply(nick, "ACK", "echo-message"))
    ["REQ", "-echo-message"] -> #(False, reply(nick, "ACK", "-echo-message"))
    ["REQ", requested] -> #(echo_enabled, reply(nick, "NAK", requested))
    ["END"] -> #(echo_enabled, None)
    _ -> #(echo_enabled, reply(nick, "NAK", ""))
  }
}

fn reply(nick: String, verb: String, caps: String) {
  Some(message("CAP", [nick, verb, caps]))
}
