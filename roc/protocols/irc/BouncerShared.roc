## One authoritative upstream, one independently verified session per socket.
## Deliveries are addressed by caller-supplied connection IDs. Remove sockets
## absent from the returned sessions after writing their final replies.
import BouncerDown
import BouncerState
import BouncerUp
import Server

BouncerShared :: [].{
	State : { core : BouncerState.State, sessions : Dict(U64, Server.State) }
	Delivery : { id : U64, lines : List(Str) }
	Output : { state : State, upstream : List(Str), deliveries : List(Delivery), auth : [NoAuth, Verify(Str)] }
	start : BouncerState.State -> State
	start = |core| { core: { ..core, downstream: Detached }, sessions: Dict.empty() }

	attach : State, U64 -> Try(State, BouncerState.Err)
	attach = |state, id| {
		if state.sessions.contains(id) {
			return Err(AlreadyAttached)
		}
		if state.core.upstream.phase != Ready {
			return Err(NotReady)
		}
		session = Server.start(state.core.server)?
		Ok({ ..state, sessions: state.sessions.insert(id, session) })
	}
	detach : State, U64 -> State
	detach = |state, id| { ..state, sessions: state.sessions.remove(id) }

	downstream : State, U64, Str -> Try(Output, BouncerState.Err)
	downstream = |state, id, text| {
		session = state.sessions.get(id) ? |_| NoDownstream
		apply(state, id, session, BouncerDown.receive(session, text)?)
	}
	authorise : State, U64, Bool -> Try(Output, BouncerState.Err)
	authorise = |state, id, accepted| {
		session = state.sessions.get(id) ? |_| NoDownstream
		apply(state, id, session, Server.authorise(session, accepted)?)
	}

	upstream : State, Str -> Try(Output, BouncerState.Err)
	upstream = |state, text| {
		out = BouncerUp.read(state.core, text, True)?
		closed = out.state.upstream.phase == Closed
		lines = if (closed) ["ERROR :Upstream disconnected"] else out.downstream
		deliveries = fanout(state.sessions, lines)
		sessions = if (closed) Dict.empty() else Dict.from_list(
			state.sessions.to_list().map(
				|(id, session)| {
					nick = if (session.phase == Ready) out.state.upstream.nick else session.nick
					(id, { ..session, nick })
				},
			),
		)
		Ok({ state: { core: out.state, sessions }, upstream: out.upstream, deliveries, auth: NoAuth })
	}
}

fanout : Dict(U64, Server.State), List(Str) -> List(BouncerShared.Delivery)
fanout = |sessions, lines| {
	if lines.is_empty() {
		return []
	}
	sessions.to_list()
		.keep_if(|(_, session)| session.phase == Ready)
		.map(|(id, _)| { id, lines })
}

apply : BouncerShared.State, U64, Server.State, Server.Output -> Try(BouncerShared.Output, BouncerState.Err)
apply = |state, id, session, result| {
	core = { ..state.core, downstream: Attached(session) }
	out = BouncerDown.apply(core, result)?
	sessions = match out.state.downstream {
		Detached => state.sessions.remove(id)
		Attached(next) => state.sessions.insert(id, next)
	}
	local = if (out.downstream.is_empty()) [] else [{ id, lines: out.downstream }]
	mirror = BouncerDown.mirror(core.upstream.nick, result.forward)?
	others = fanout(sessions.remove(id), mirror)
	Ok({ state: { ..state, sessions }, upstream: out.upstream, deliveries: local.concat(others), auth: out.auth })
}

fresh = { server: "bouncer.local", nick: "test", user: "one", phase: Registering, auth: Pending, cap_pending: False }

ready = { ..fresh, nick: "me", phase: Ready, auth: Verified }

base = { upstream: { nick: "me", phase: Ready }, downstream: Detached, server: "bouncer.local", channels: Dict.empty(), history: [], limit: 2 }

shared = { core: base, sessions: Dict.from_list([(1, ready), (2, ready), (3, fresh)]) }

expect BouncerShared.attach(shared, 1) == Err(AlreadyAttached)
expect BouncerShared.downstream(shared, 4, "PING local") == Err(NoDownstream)
expect BouncerShared.downstream(shared, 1, "PING local").map_ok(|out| out.deliveries) == Ok([{ id: 1, lines: ["PONG local"] }])
expect BouncerShared.downstream(shared, 1, "PRIVMSG bob hi").map_ok(|out| (out.deliveries, out.upstream)) == Ok(([{ id: 2, lines: [":me PRIVMSG bob hi"] }], ["PRIVMSG bob hi"]))
expect BouncerShared.upstream(shared, "PING remote").map_ok(|out| (out.upstream, out.deliveries)) == Ok((["PONG remote"], []))
expect BouncerShared.upstream(shared, ":bob PRIVMSG me hi").map_ok(|out| (out.state.core.history, out.deliveries.len())) == Ok(([":bob PRIVMSG me hi"], 2))
expect BouncerShared.authorise(shared, 3, False).map_ok(|out| out.state) == Ok(BouncerShared.detach(shared, 3))
expect BouncerShared.downstream(shared, 2, "QUIT").map_ok(|out| out.state) == Ok(BouncerShared.detach(shared, 2))
expect BouncerShared.downstream(shared, 2, "detach") == BouncerShared.downstream(shared, 2, "QUIT")
