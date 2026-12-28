import gleam_irc/server.{type Server}
import gleam_irc/transport

pub type Daemon

/// Concurrent loopback listener. Public embedding state is rejected.
pub fn start(state: Server, port: Int) -> Result(#(Daemon, Int), String) {
  start_on(state, port, transport.Loopback)
}

/// Start an authenticated daemon with a loopback or TLS listener.
pub fn start_on(
  state: Server,
  port: Int,
  binding: transport.Binding,
) -> Result(#(Daemon, Int), String) {
  case server.is_private(state) {
    False -> Error("daemon requires a password")
    True -> start_listener(state, port, binding)
  }
}

@external(erlang, "irc_daemon_ffi", "start")
fn start_listener(
  state: Server,
  port: Int,
  binding: transport.Binding,
) -> Result(#(Daemon, Int), String)

@external(erlang, "irc_daemon_ffi", "stop")
pub fn stop(daemon: Daemon) -> Nil

@external(erlang, "irc_daemon_ffi", "wait")
pub fn wait(daemon: Daemon) -> Nil
