## One upstream and bounded recent history. Use shared_start for simultaneous devices.
# shortcut: recent incoming replay has no delivery cursor, add tracking before promising lossless or exactly-once history.
import BouncerDown
import BouncerShared
import BouncerUp
import BouncerState
import Client
import Server

Bouncer :: [].{

	## Simultaneous devices. Process each upstream event once, then write
	## deliveries to their connection IDs. Verify every attachment separately.
	SharedState : BouncerShared.State
	SharedOutput : BouncerShared.Output
	shared_start : State -> SharedState
	shared_start = BouncerShared.start
	shared_attach : SharedState, U64 -> Try(SharedState, Err)
	shared_attach = BouncerShared.attach
	shared_detach : SharedState, U64 -> SharedState
	shared_detach = BouncerShared.detach
	shared_upstream : SharedState, Str -> Try(SharedOutput, Err)
	shared_upstream = BouncerShared.upstream
	shared_downstream : SharedState, U64, Str -> Try(SharedOutput, Err)
	shared_downstream = BouncerShared.downstream
	shared_authorise : SharedState, U64, Bool -> Try(SharedOutput, Err)
	shared_authorise = BouncerShared.authorise

	State : BouncerState.State
	Output : BouncerState.Output
	Err : BouncerState.Err
	start : Client.Config, Str, U64 -> Try(Output, Err)
	start = |config, server, limit| {
		_ = Server.start(server)?
		client = Client.start(config)?
		state = { upstream: client.state, downstream: Detached, server, channels: Dict.empty(), history: [], limit }
		Ok({ ..BouncerState.output(state), upstream: client.send })
	}

	attach : State -> Try(Output, Err)
	attach = |state| {
		if state.downstream != Detached {
			return Err(AlreadyAttached)
		}
		if state.upstream.phase != Ready {
			return Err(NotReady)
		}
		Ok(BouncerState.output({ ..state, downstream: Attached(Server.start(state.server)?) }))
	}
	detach : State -> State
	detach = |state| { ..state, downstream: Detached }

	downstream : State, Str -> Try(Output, Err)
	downstream = |state, text| match state.downstream {
		Detached => Err(NoDownstream)
		Attached(session) => BouncerDown.apply(state, BouncerDown.receive(session, text)?)
	}
	authorise : State, Bool -> Try(Output, Err)
	authorise = |state, accepted| match state.downstream {
		Detached => Err(NoDownstream)
		Attached(session) => BouncerDown.apply(state, Server.authorise(session, accepted)?)
	}

	upstream : State, Str -> Try(Output, Err)
	upstream = |state, text| BouncerUp.read(state, text, False)
	disconnect : State -> Output
	disconnect = BouncerState.disconnect
}

base = { upstream: { nick: "nick", phase: Ready }, downstream: Detached, server: "bouncer.local", channels: Dict.from_list([("#roc", "#Roc")]), history: [], limit: 2 }

session = { server: "bouncer.local", nick: "local", user: "user", phase: Registering, auth: Pending, cap_pending: False }

pending = { ..base, downstream: Attached(session) }

active = { ..base, downstream: Attached({ ..session, nick: "nick", phase: Ready, auth: Verified }) }

chat = ":other!u@h PRIVMSG #Roc hello"

expect Bouncer.start({ nick: "nick", user: "user", real_name: "Name" }, "bouncer.local", 2).map_ok(|out| (out.state.upstream.phase, out.upstream)) == Ok((Registering, ["NICK nick", "USER user 0 * Name"]))
expect Bouncer.attach({ ..base, upstream: { ..base.upstream, phase: Registering } }) == Err(NotReady)
expect Bouncer.attach(active) == Err(AlreadyAttached)
expect Bouncer.downstream(base, "JOIN #c") == Err(NoDownstream)
expect Bouncer.authorise(base, True) == Err(NoDownstream)
expect Bouncer.authorise(pending, False).map_ok(|out| (out.close, out.state.downstream, out.upstream)) == Ok((True, Detached, []))
expect Bouncer.authorise(pending, True).map_ok(|out| (out.downstream.first(), out.downstream.len(), out.upstream)) == Ok((Ok(":bouncer.local 001 nick :Welcome to the bouncer"), 3, ["NAMES #Roc", "TOPIC #Roc"]))
expect Bouncer.detach(active) == base
expect Bouncer.downstream(active, "QUIT :gone").map_ok(|out| (out.close, out.upstream, out.state.upstream)) == Ok((True, [], base.upstream))
expect Bouncer.downstream(pending, "PRIVMSG #c :secret").map_ok(|out| out.upstream) == Ok([])
expect Bouncer.upstream(base, "PING token").map_ok(|out| (out.upstream, out.downstream)) == Ok((["PONG token"], []))
expect Bouncer.upstream(pending, chat).map_ok(|out| (out.downstream, out.state.history)) == Ok(([], [chat]))
expect Bouncer.upstream(active, "@time=ignored ${chat}").map_ok(|out| out.downstream) == Ok([chat])
expect Bouncer.upstream({ ..base, history: [chat, chat] }, chat).map_ok(|out| out.state.history.len()) == Ok(2)
expect Bouncer.upstream({ ..base, limit: 0 }, chat).map_ok(|out| out.state.history) == Ok([])
expect Bouncer.upstream(active, ":NiCK!u@h NICK next").map_ok(|out| (out.state.upstream.nick, out.state.downstream)) == Ok(("next", Attached({ ..session, nick: "next", phase: Ready, auth: Verified })))
expect Bouncer.upstream(active, "ERROR :reason").map_ok(|out| (out.close, out.state.upstream.phase, out.state.channels, out.downstream)) == Ok((True, Closed, Dict.empty(), ["ERROR :Upstream disconnected"]))
expect Bouncer.upstream(active, "CAP nick LS :sasl").map_ok(|out| out.downstream) == Ok([])
