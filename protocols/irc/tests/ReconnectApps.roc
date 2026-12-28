## A local TCP peer deliberately drops two sockets. Keep the same frontend
## throughout recovery, then reattach to check history on both sides of the gap.
import pf.Cmd
import pf.Duration
import pf.Monotonic
import pf.OsStr
import pf.Tcp
import AppsPeer

ReconnectApps :: [].{
	run! : OsStr => Try({}, _)
	run! = |program| {
		listener = Tcp.listen!("127.0.0.1", 0, Duration.seconds(2))?
		port = listener.local_port!()?
		child = AppsPeer.start!(program, ["0", OsStr.from_str(port.to_str()), "initial"])?
		result = scenario!(listener, child)
		closed = child.close!()
		_ = result?
		closed
	}
}

scenario! : Tcp.Listener, Cmd.Child => Try({}, _)
scenario! = |listener, child| {
	started = Monotonic.now!()
	(frontend, port) = first!(listener, child)?
	_ = drop!(listener)?
	upstream = registration!(listener, "retained")?
	_ = AppsPeer.check(started.elapsed!().to_millis() >= 250, "retry delays")?
	_ = AppsPeer.write!(upstream, ":irc.local 001 retained :Welcome again")?
	_ = AppsPeer.check(upstream.read_line!()? == "JOIN #roc", "rejoin confirmed channel")?
	_ = AppsPeer.write!(upstream, ":retained!u@host JOIN #roc\r\n:bob!u@host PRIVMSG retained after")?
	_ = AppsPeer.check(frontend.read_line!()? == ":retained!u@host JOIN #roc", "connected frontend survived")?
	_ = AppsPeer.check(frontend.read_line!()? == ":bob!u@host PRIVMSG retained after", "incoming relay resumed")?
	_ = AppsPeer.write!(frontend, "PRIVMSG #roc resumed")?
	_ = AppsPeer.check(upstream.read_line!()? == "PRIVMSG #roc resumed", "outgoing relay resumed")?
	_ = AppsPeer.write!(frontend, "QUIT")?
	closed = frontend.read_line!()
	_ = AppsPeer.check(closed == Err(EndOfInput), "local detach ${Str.inspect(closed)}")?
	second = login!(port, "retained")?
	_ = AppsPeer.check(upstream.read_line!()? == "NAMES #roc", "refresh names after reconnect")?
	_ = AppsPeer.check(upstream.read_line!()? == "TOPIC #roc", "refresh topic after reconnect")?
	_ = AppsPeer.check(second.read_line!()? == ":retained!bouncer@bouncer.local JOIN #roc", "channel retained")?
	_ = AppsPeer.check(second.read_line!()? == ":bob!u@host PRIVMSG #roc before", "old history")?
	AppsPeer.check(second.read_line!()? == ":bob!u@host PRIVMSG retained after", "new history")
}

first! : Tcp.Listener, Cmd.Child => Try((Tcp.Connection, U16), _)
first! = |listener, child| {
	upstream = registration!(listener, "initial")?
	_ = AppsPeer.write!(upstream, ":irc.local 001 initial :Welcome")?
	port = AppsPeer.port!(child)?
	frontend = login!(port, "initial")?
	_ = AppsPeer.write!(frontend, "JOIN #roc")?
	_ = AppsPeer.check(upstream.read_line!()? == "JOIN #roc", "first join")?
	_ = AppsPeer.write!(upstream, ":initial!u@host JOIN #roc\r\n:initial!u@host NICK retained\r\n:bob!u@host PRIVMSG #roc before")?
	_ = AppsPeer.check(frontend.read_line!()? == ":initial!u@host JOIN #roc", "first join confirmation")?
	_ = AppsPeer.check(frontend.read_line!()? == ":initial!u@host NICK retained", "nick change")?
	_ = AppsPeer.check(frontend.read_line!()? == ":bob!u@host PRIVMSG #roc before", "live before disconnect")?
	Ok((frontend, port))
}

drop! : Tcp.Listener => Try({}, _)
drop! = |listener| {
	_ = registration!(listener, "retained")?
	Ok({})
}

registration! : Tcp.Listener, Str => Try(Tcp.Connection, _)
registration! = |listener, nick| {
	peer = listener.accept!({ accept_timeout: After(Duration.seconds(4)), io_timeout: Duration.seconds(2) })?
	_ = AppsPeer.check(peer.read_line!()? == "PASS local-test-token", "upstream authentication")?
	_ = AppsPeer.check(peer.read_line!()? == "NICK ${nick}", "upstream nickname")?
	_ = AppsPeer.check(peer.read_line!()? == "USER roc 0 * :roc-libs bouncer", "upstream identity")?
	Ok(peer)
}

login! : U16, Str => Try(Tcp.Connection, _)
login! = |port, nick| {
	connection = AppsPeer.connect!(port)?
	_ = AppsPeer.write!(connection, "PASS local-test-token\r\nNICK frontend\r\nUSER roc 0 * Name")?
	_ = AppsPeer.check(connection.read_line!()? == ":bouncer.local 001 ${nick} :Welcome to the bouncer", "welcome")?
	_ = connection.read_line!()?
	Ok(connection)
}
