import BouncerState
import Relay
import Names
import Server
import Wire

BouncerDown :: [].{

	## DETACH is local to the bouncer. It has the same effect as QUIT here.
	receive : Server.State, Str -> Try(Server.Output, Server.Err)
	receive = |session, text| {
		line = if (text.with_ascii_uppercased() == "DETACH") "QUIT" else text
		Server.receive(session, line)
	}

	apply : BouncerState.State, Server.Output -> Try(BouncerState.Output, BouncerState.Err)
	apply = |state, result| {
		out = BouncerState.output(state)
		previously_ready = match state.downstream {
			Attached(session) => session.phase == Ready
			Detached => False
		}
		match result.state.phase {
			Closed => Ok({ ..out, state: { ..state, downstream: Detached }, downstream: result.send, close: True })
			Ready if !previously_ready => {
				if state.upstream.phase != Ready {
					return Err(NotReady)
				}
				session = { ..result.state, nick: state.upstream.nick }
				replay = Relay.replay(session, state.channels, state.history)?
				Ok({ ..out, state: { ..state, downstream: Attached(session) }, upstream: replay.upstream, downstream: replay.downstream })
			}
			_ => Ok({ ..out, state: { ..state, downstream: Attached(result.state) }, upstream: result.forward, downstream: result.send, auth: result.auth })
		}
	}

	## A sibling receives chat only once the transport has forwarded it.
	## Never copy PASS, replay requests, or replies local to one device.
	mirror : Str, List(Str) -> Try(List(Str), BouncerState.Err)
	mirror = |nick, lines| match lines {
		[line] => {
			msg = Wire.read(line)?
			if !["PRIVMSG", "NOTICE"].contains(msg.command) or msg.params.len() != 2 {
				return Ok([])
			}
			if Names.key(msg.params.get(0).ok_or("")) == Names.key(nick) {
				return Ok([])
			}
			copy = ":${nick} ${line}"
			_ = Wire.read(copy)?
			Ok([copy])
		}
		_ => Ok([])
	}
}

expect BouncerDown.mirror("Me", ["PRIVMSG mE hello"]) == Ok([])
expect BouncerDown.mirror("Me", ["NOTICE bob hello"]) == Ok([":Me NOTICE bob hello"])
