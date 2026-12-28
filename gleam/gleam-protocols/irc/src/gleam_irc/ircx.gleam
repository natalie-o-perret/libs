import gleam/int
import gleam/result
import gleam_irc
import gleam_irc/client
import gleam_irc/config
import gleam_irc/internal/journal
import gleam_irc/transport.{type Socket}

/// A raw-line interactive IRC client. TLS is enabled unless explicitly disabled.
pub fn main() -> Nil {
  let output = {
    use host <- result.try(config.environment("IRC_HOST"))
    use port_text <- result.try(config.environment("IRC_PORT"))
    use port <- result.try(
      int.parse(port_text) |> result.map_error(fn(_) { "invalid IRC_PORT" }),
    )
    use nick <- result.try(config.environment("IRC_NICK"))
    use label <- result.try(config.optional("IRC_DEVICE_ID"))
    use user <- result.try(journal.username(nick, label))
    use tls <- result.try(case config.environment("IRC_TLS") {
      Ok("false") if host == "127.0.0.1" -> Ok(False)
      Ok("true") | Error(_) -> Ok(True)
      _ -> Error("IRC_TLS=false requires 127.0.0.1")
    })
    use ca <- result.try(config.optional("IRC_CA_FILE"))
    use socket <- result.try(case tls {
      True -> transport.connect_tls(host, port, ca)
      False -> transport.connect(host, port, False)
    })
    let output = {
      use _ <- result.try(case config.environment("IRC_PASSWORD") {
        Ok(password) ->
          client.send(socket, gleam_irc.message("PASS", [password]))
        Error(_) -> Ok(Nil)
      })
      use _ <- result.try(client.register(socket, nick, user, nick))
      interactive(socket)
    }
    transport.close(socket)
    output
  }
  case output {
    Ok(_) -> Nil
    Error(reason) -> fail(reason)
  }
}

@external(erlang, "irc_interactive_ffi", "interactive")
fn interactive(socket: Socket) -> Result(Nil, String)

@external(erlang, "irc_config_ffi", "fail")
fn fail(message: String) -> Nil
