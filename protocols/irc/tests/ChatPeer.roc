import pf.Cmd
import pf.Duration
import pf.OsStr
import pf.Tcp
import AppsPeer

ChatPeer :: [].{
	visit! : OsStr, U16, Tcp.Connection, Bool => Try({}, _)
	visit! = |client, port, alice, returning| {
		child = Cmd.new(client)
			.args([OsStr.from_str(port.to_str()), "frontend", "--interactive"])
			.clear_envs()
			.env("IRC_PASSWORD", "private-chat-token")
			.stdin(Pipe)
			.stdout(Pipe)
			.stderr(Inherit)
			.manage_tree(True)
			.timeout(Duration.seconds(8))
			.spawn!()?
		result = check!(child, alice, returning)
		closed = child.close!()
		_ = result?
		closed
	}
}

check! : Cmd.Child, Tcp.Connection, Bool => Try({}, _)
check! = |child, alice, returning| {
	if returning {
		_ = until!(child, "PRIVMSG chat :offline direct", [])?
		_ = child.write_bytes!("/msg alice back".to_utf8(), Duration.seconds(2))?
		_ = child.close_stdin!()?
		_ = AppsPeer.check(alice.read_line!()? == ":chat!roc@localhost PRIVMSG alice back", "final line before EOF")?
	} else {
		_ = AppsPeer.check(alice.read_line!()? == ":chat!roc@localhost JOIN #roc", "automatic join")?
		_ = until!(child, " 366 chat ", [])?
		_ = child.write_bytes!(['h', 0xC3], Duration.seconds(2))?
		_ = AppsPeer.write!(alice, "PRIVMSG #roc :while typing")?
		_ = until!(child, "PRIVMSG #roc :while typing", [])?
		_ = child.write_bytes!([0xA9, 'y', 10].concat("/msg alice :test\r\n/quit\nignored\n".to_utf8()), Duration.seconds(2))?
		_ = AppsPeer.check(alice.read_line!()? == ":chat!roc@localhost PRIVMSG #roc héy", "fragmented UTF-8 input")?
		_ = AppsPeer.check(alice.read_line!()? == ":chat!roc@localhost PRIVMSG alice ::test", "direct reply")?
	}
	output = child.wait!()?
	_ = output.require_success()?
	Ok({})
}

until! : Cmd.Child, Str, List(U8) => Try({}, _)
until! = |child, wanted, bytes| {
	if Str.from_utf8_lossy(bytes).contains(wanted) {
		return Ok({})
	}
	_ = AppsPeer.check(bytes.len() < 16384, "bounded interactive output")?
	match child.read!(Duration.seconds(3))? {
		Stdout(more) => until!(child, wanted, bytes.concat(more))
		Stderr(_) => Err(UnexpectedStderr)
	}
}
