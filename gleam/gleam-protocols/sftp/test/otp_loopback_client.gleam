//// Started by openssh_loopback.py after OpenSSH uploads sample.bin.

import gleam/option.{Some}
import gleam_sftp/client
import gleam_sftp/ssh

@external(erlang, "sftp_test_ffi", "client_args")
fn args() -> #(Int, String)

pub fn main() {
  let #(port, directory) = args()
  let assert Ok(connection) =
    ssh.connect(ssh.ClientConfig("127.0.0.1", port, "test", directory, 5000))
  let assert Ok(c) = client.connect(ssh.channel(connection))
  let assert Ok(#(c, f)) = client.open(c, "/sample.bin")
  let assert Ok(#(c, f, Some(<<0, 1, 2, 3>>))) = client.read(c, f, 4)
  let assert Ok(c) = client.close_file(c, f)
  let assert Ok(#(c, f)) = client.create(c, "/reply.bin")
  let assert Ok(#(c, f)) = client.write(c, f, <<255, 0, 17>>)
  let assert Ok(_) = client.close_file(c, f)
  let assert Ok(_) = ssh.close(connection)
}
