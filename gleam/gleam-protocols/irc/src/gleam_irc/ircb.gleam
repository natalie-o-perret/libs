import gleam/int
import gleam/io
import gleam/list
import gleam/result
import gleam_irc/auth
import gleam_irc/config
import gleam_irc/internal/journal
import gleam_irc/internal/networks.{type Profile}
import gleam_irc/internal/session
import gleam_irc/internal/storage
import gleam_irc/transport

type Runtime {
  Runtime(
    listener: transport.Listener,
    credential: auth.Credential,
    network: session.Network,
    saved: storage.Snapshot,
    history: journal.Journal,
    announcement: String,
  )
}

/// Bind and authenticate every state file before contacting any upstream.
pub fn main() -> Nil {
  let startup = {
    use profiles <- result.try(networks.load())
    use runtimes <- result.try(list.try_map(profiles, prepare))
    list.each(runtimes, fn(runtime) { io.println(runtime.announcement) })
    supervise(runtimes, launch, cleanup)
  }
  case startup {
    Ok(_) -> Nil
    Error(reason) -> fail(reason)
  }
}

fn prepare(p: Profile) -> Result(Runtime, String) {
  use credential <- result.try(auth.credential(p.password))
  use listener <- result.try(transport.listen(p.listen_port, p.binding))
  use saved <- result.try(storage.open(
    p.path,
    p.password,
    p.host,
    p.port,
    p.tls,
    p.nick,
    p.limit,
    p.name,
  ))
  let label = case p.name {
    "" -> ""
    name -> "[" <> name <> "] "
  }
  let network =
    session.Network(
      label,
      p.host,
      p.port,
      p.tls,
      p.pass,
      p.limit,
      p.ca,
      saved.0,
      p.client_limit,
    )
  let role = case p.name {
    "" -> "bouncer"
    name -> "bouncer [" <> name <> "]"
  }
  let announcement =
    config.listener_name(p.binding, role) <> int.to_string(listener.1)
  Ok(Runtime(listener.0, credential, network, saved.1, saved.2, announcement))
}

fn launch(r: Runtime) -> Result(Nil, String) {
  session.run(r.listener, r.credential, r.network, r.saved, r.history)
  |> result.map_error(fn(reason) { r.network.label <> reason })
}

fn cleanup(r: Runtime) -> Nil {
  transport.close_listener(r.listener)
  storage.close(r.network.store)
}

@external(erlang, "irc_networks_ffi", "supervise")
fn supervise(
  runtimes: List(Runtime),
  launch: fn(Runtime) -> Result(Nil, String),
  cleanup: fn(Runtime) -> Nil,
) -> Result(Nil, String)

@external(erlang, "irc_config_ffi", "fail")
fn fail(message: String) -> Nil
