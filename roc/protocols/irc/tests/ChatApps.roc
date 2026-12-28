## Run all three executables together. The upstream token cannot attach a client.
import pf.Cmd
import pf.Duration
import pf.OsStr
import pf.Tcp
import AppsPeer
import ChatPeer

ChatApps :: [].{
	run! : OsStr, OsStr, U16, Tcp.Connection => Try({}, _)
	run! = |client, bouncer, upstream, alice| {
		child = Cmd.new(bouncer)
			.args(["0", OsStr.from_str(upstream.to_str()), "chat"])
			.clear_envs()
			.env("IRC_PASSWORD", "private-chat-token")
			.env("IRC_UPSTREAM_PASSWORD", "local-test-token")
			.stdout(Pipe)
			.stderr(Inherit)
			.timeout(Duration.seconds(15))
			.spawn!()?
		result = scenario!(client, child, alice)
		closed = child.close!()
		_ = result?
		closed
	}
}

scenario! : OsStr, Cmd.Child, Tcp.Connection => Try({}, _)
scenario! = |client, child, alice| {
	port = AppsPeer.port!(child)?
	bad = AppsPeer.connect!(port)?
	_ = AppsPeer.write!(bad, "PASS local-test-token")?
	_ = AppsPeer.check(bad.read_line!()? == "ERROR :Access denied", "independent bouncer password")?
	_ = AppsPeer.check(bad.read_line!() == Err(EndOfInput), "refused connection closed")?
	_ = ChatPeer.visit!(client, port, alice, False)?
	_ = AppsPeer.write!(alice, "PRIVMSG Chat :offline direct")?
	_ = AppsPeer.write!(alice, "PING stored")?
	_ = AppsPeer.check(alice.read_line!()? == "PONG stored", "upstream retained")?
	ChatPeer.visit!(client, port, alice, True)
}
