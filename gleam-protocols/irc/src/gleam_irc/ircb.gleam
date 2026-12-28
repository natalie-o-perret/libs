import gleam/int
import gleam/io
import gleam/option.{None, Some}
import gleam/result
import gleam_irc
import gleam_irc/auth
import gleam_irc/config
import gleam_irc/internal/session
import gleam_irc/server
import gleam_irc/transport

/// Maintain a single upstream identity across local terminal sessions.
pub fn main() -> Nil {
  let startup = {
    use password <- result.try(config.environment("IRC_PASSWORD"))
    use _ <- result.try(gleam_irc.format(gleam_irc.message("PASS", [password])))
    use credential <- result.try(auth.credential(password))
    use host <- result.try(config.environment("IRC_UPSTREAM_HOST"))
    use port <- result.try(number("IRC_UPSTREAM_PORT", 1, 65_535))
    use listen_port <- result.try(number("IRC_LISTEN_PORT", 0, 65_535))
    use setting <- result.try(config.optional("IRC_UPSTREAM_TLS"))
    use tls <- result.try(case setting {
      None | Some("true") -> Ok(True)
      Some("false") if host == "127.0.0.1" -> Ok(False)
      _ -> Error("Only 127.0.0.1 permits IRC_UPSTREAM_TLS=false")
    })
    use name <- result.try(config.optional("IRC_UPSTREAM_NICK"))
    let nick = option.unwrap(name, "bouncer")
    use _ <- result.try(case server.valid_nick(nick) {
      True -> Ok(Nil)
      False -> Error("invalid IRC_UPSTREAM_NICK")
    })
    use pass <- result.try(config.optional("IRC_UPSTREAM_PASSWORD"))
    use _ <- result.try(case pass {
      None -> Ok("")
      Some(secret) -> gleam_irc.format(gleam_irc.message("PASS", [secret]))
    })
    use size <- result.try(config.optional("IRC_HISTORY_LIMIT"))
    use limit <- result.try(bounded(option.unwrap(size, "100"), 0, 1000))
    let network = session.Network(host, port, tls, pass, limit)
    use listener <- result.try(transport.listen_loopback(listen_port))
    io.println(
      "IRC loopback bouncer started on 127.0.0.1:" <> int.to_string(listener.1),
    )
    session.run(listener.0, credential, network, nick)
  }
  case startup {
    Ok(_) -> Nil
    Error(reason) -> fail(reason)
  }
}

fn number(name: String, low: Int, high: Int) -> Result(Int, String) {
  use text <- result.try(config.environment(name))
  bounded(text, low, high)
}

fn bounded(text: String, low: Int, high: Int) -> Result(Int, String) {
  case int.parse(text) {
    Ok(n) if n >= low && n <= high -> Ok(n)
    _ -> Error("invalid IRC port or history limit")
  }
}

@external(erlang, "irc_config_ffi", "fail")
fn fail(message: String) -> Nil
