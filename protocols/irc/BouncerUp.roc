## Reduce each upstream event once, including PING, channels and history.
import BouncerState
import Client
import Line
import Relay
import Wire

BouncerUp :: [].{
	read : BouncerState.State, Str, Bool -> Try(BouncerState.Output, BouncerState.Err)
	read = |state, text, shared| {
		client = Client.receive(state.upstream, text)?
		if client.state.phase == Closed {
			return Ok(BouncerState.disconnect(state))
		}
		msg = Wire.read(text)?
		plain = Line.format({ ..msg, tags: Dict.empty() })
		history = if (Relay.chat(msg)) state.history.append(plain).take_last(state.limit) else state.history
		channels = Relay.track(state.channels, state.upstream.nick, msg)
		active = match state.downstream {
			Attached(session) => session.phase == Ready
			Detached => False
		}
		downstream_state = match state.downstream {
			Attached(session) => Attached({ ..session, nick: if (active) client.state.nick else session.nick })
			Detached => Detached
		}
		updated = { ..state, upstream: client.state, downstream: downstream_state, history, channels }
		visible = !["PING", "PONG", "CAP", "AUTHENTICATE", "001"].contains(msg.command)
		Ok({ ..BouncerState.output(updated), upstream: client.send, downstream: if ((shared or active) and visible) [plain] else [] })
	}
}
