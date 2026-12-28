import gleam/option.{type Option}

pub type Socket

pub type Listener

@external(erlang, "irc_transport_ffi", "connect")
pub fn connect(host: String, port: Int, tls: Bool) -> Result(Socket, String)

@external(erlang, "irc_transport_ffi", "send")
pub fn send(socket: Socket, data: BitArray) -> Result(Nil, String)

@external(erlang, "irc_transport_ffi", "receive_line")
pub fn receive_line(socket: Socket) -> Result(String, String)

@external(erlang, "irc_transport_ffi", "close")
pub fn close(socket: Socket) -> Nil

@external(erlang, "irc_transport_ffi", "listen")
pub fn listen_loopback(port: Int) -> Result(#(Listener, Int), String)

@external(erlang, "irc_transport_ffi", "accept")
pub fn accept(listener: Listener) -> Result(Socket, String)

@external(erlang, "irc_transport_ffi", "close_listener")
pub fn close_listener(listener: Listener) -> Nil

/// Only the fixed IPv4 loopback listener permits unencrypted connections.
pub type Binding {
  Loopback
  Encrypted(address: String, certificate: String, key: String)
}

@external(erlang, "irc_transport_ffi", "listen_on")
pub fn listen(port: Int, binding: Binding) -> Result(#(Listener, Int), String)

/// Verify both the hostname and the chain. An explicit CA file replaces system roots.
@external(erlang, "irc_transport_ffi", "connect_tls")
pub fn connect_tls(
  host: String,
  port: Int,
  ca_file: Option(String),
) -> Result(Socket, String)
