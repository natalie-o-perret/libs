import gleam/int
import gleam/io
import gleam/result
import gleam_irc/config
import gleam_irc/daemon

/// Run with IRC_CONFIG pointing to a TOML configuration file.
pub fn main() -> Nil {
  let started = {
    use path <- result.try(config.environment("IRC_CONFIG"))
    use settings <- result.try(config.load(path))
    use binding <- result.try(config.binding())
    use listener <- result.try(daemon.start_on(
      settings.state,
      settings.port,
      binding,
    ))
    Ok(#(listener.0, listener.1, binding))
  }
  case started {
    Ok(#(listener, port, binding)) -> {
      io.println(
        config.listener_name(binding, "listener") <> int.to_string(port),
      )
      daemon.wait(listener)
    }
    Error(reason) -> fail(reason)
  }
}

@external(erlang, "irc_config_ffi", "fail")
fn fail(message: String) -> Nil
