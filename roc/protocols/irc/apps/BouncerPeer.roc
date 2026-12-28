import pf.Monotonic
import pf.Tcp
import irc.Irc
import Net
import Settings
import BouncerCursor
import BouncerDevice

BouncerPeer :: [].{
	Peer : { connection : Tcp.Connection, accepted : Monotonic, active : Monotonic, ping : Bool }
	State : { shared : Irc.Bouncer.SharedState, peers : Dict(U64, Peer), devices : BouncerCursor.Map }
	Step : [Advanced(State), Lost(State)]

	## Upstream retry waits pause polling. Resume idle timers without extending
	## the original registration deadline for unauthenticated peers.
	resume : State, Irc.Bouncer.State, Monotonic -> State
	resume = |state, core, now| {
		peers = Dict.from_list(state.peers.to_list().map(|(id, peer)| (id, { ..peer, active: now, ping: False })))
		{ ..state, shared: { ..state.shared, core }, peers }
	}

	## A broken writer only detaches its own session.
	deliver! : State, Irc.Bouncer.SharedOutput => State
	deliver! = |state, out| {
		var $shared = out.state
		var $devices = state.devices
		for delivery in out.deliveries {
			match state.peers.get(delivery.id) {
				Ok(target) => {
					if Net.write!(target.connection, delivery.lines).is_err() {
						$shared = Irc.Bouncer.shared_detach($shared, delivery.id)
					} else {
						$devices = BouncerDevice.delivered($shared, $devices, delivery.id)
					}
				}
				Err(_) => {}
			}
		}
		retain({ ..state, devices: $devices }, $shared)
	}

	tick! : State, List(U64), Tcp.Connection, Str => Step
	tick! = |state, ids, upstream, password| match ids {
		[] => Advanced(state)
		[id, .. as rest] => match state.peers.get(id) {
			Err(_) => tick!(state, rest, upstream, password)
			Ok(peer) => match poll!(state, id, peer, upstream, password) {
				Advanced(next) => tick!(next, rest, upstream, password)
				Lost(previous) => Lost(previous)
			}
		}
	}
}

retain : BouncerPeer.State, Irc.Bouncer.SharedState -> BouncerPeer.State
retain = |state, shared| {
	active = state.peers.to_list().keep_if(|(id, _)| shared.sessions.contains(id))
	{ ..state, shared, peers: Dict.from_list(active) }
}

poll! : BouncerPeer.State, U64, BouncerPeer.Peer, Tcp.Connection, Str => BouncerPeer.Step
poll! = |state, id, peer, upstream, password| {
	ready = state.shared.sessions.get(id).map_ok(|session| session.phase == Ready).ok_or(False)
	drop = |_| Advanced(retain(state, Irc.Bouncer.shared_detach(state.shared, id)))
	idle = peer.active.elapsed!().to_millis()
	if (!ready and peer.accepted.elapsed!().to_millis() >= 10000) or idle >= 60000 {
		return drop({})
	}
	match Net.read!(peer.connection).ok_or(Ended) {
		Ended => drop({})
		Idle if ready and !peer.ping and idle >= 30000 => {
			match Net.write!(peer.connection, ["PING keepalive"]) {
				Ok(_) => Advanced({ ..state, peers: state.peers.insert(id, { ..peer, ping: True }) })
				Err(_) => drop({})
			}
		}
		Idle => Advanced(state)
		Line(line) => match process(state.shared, id, line, password) {
			Err(_) => drop({})
			Ok(result) => {
				out = if (ready) result else BouncerDevice.attach(result, state.devices, id)
				if Net.write!(upstream, out.upstream).is_err() {
					return Lost(state)
				}
				updated = state.peers.insert(id, { ..peer, active: Monotonic.now!(), ping: False })
				Advanced(BouncerPeer.deliver!({ ..state, peers: updated }, out))
			}
		}
	}
}

process : Irc.Bouncer.SharedState, U64, Str, Str -> Try(Irc.Bouncer.SharedOutput, Irc.Bouncer.Err)
process = |state, id, line, password| {
	out = Irc.Bouncer.shared_downstream(state, id, line)?
	match out.auth {
		NoAuth => Ok(out)
		Verify(actual) => Irc.Bouncer.shared_authorise(out.state, id, Settings.matches(actual, password))
	}
}
