## One pass over an online network. Record chat before delivery, and
## checkpoint only the device writes that actually completed.
import pf.Duration
import pf.Monotonic
import pf.Tcp
import irc.Irc
import BouncerPeer
import BouncerCursor
import BouncerProfiles
import BouncerStore
import Net

BouncerRelay :: [].{
	step! : BouncerPeer.State, Tcp.Connection, BouncerProfiles.Profile => Try(BouncerPeer.Step, _)
	step! = |state, upstream, profile| {
		updated = match Net.read!(upstream) {
			Err(TcpErr(_)) | Ok(Ended) => {
				return Ok(Lost(state))
			}
			Err(err) => {
				return Err(err)
			}
			Ok(Idle) => state
			Ok(Line(line)) => {
				out = Irc.Bouncer.shared_upstream(state.shared, line)?
				if out.state.core.upstream.phase == Closed {
					# Keep the original sessions and channel map across a named
					# server's shutdown notice, exactly as for transport EOF.
					if profile.name != "" {
						return Ok(Lost(state))
					}
					_ = BouncerPeer.deliver!(state, out)
					return Err(UpstreamClosed)
				}
				record = Irc.Bouncer.records(Irc.parse(line) ? |_| InvalidLine)
				devices = if (record) BouncerCursor.advance(state.devices, out.state.core.history.len()) else state.devices
				before = state.shared.core
				after = out.state.core
				if record or before.channels != after.channels or before.upstream.nick != after.upstream.nick {
					_ = BouncerStore.save!(profile.store, after, devices)?
				}
				if Net.write!(upstream, out.upstream).is_err() {
					return Ok(Lost(state))
				}
				delivered = BouncerPeer.deliver!({ ..state, devices }, out)
				_ = checkpoint!(profile.store, devices, delivered)?
				delivered
			}
		}
		next = BouncerPeer.tick!(updated, updated.peers.keys(), upstream, profile.password)
		match next {
			Advanced(result) | Lost(result) => {
				_ = checkpoint!(profile.store, updated.devices, result)?
				Ok(next)
			}
		}
	}

	accept! : BouncerPeer.State, Tcp.Listener, List(U64) => Try(BouncerPeer.State, _)
	accept! = |state, listener, slots| match listener.accept!({ accept_timeout: After(Duration.millis(5)), io_timeout: Duration.millis(250) }) {
		Ok(connection) => match slots.find_first(|id| !state.peers.contains(id)) {
			Ok(id) => {
				now = Monotonic.now!()
				shared = Irc.Bouncer.shared_attach(state.shared, id)?
				peer = { connection: connection.with_line_limit(4608), accepted: now, active: now, ping: False }
				Ok({ ..state, shared, peers: state.peers.insert(id, peer) })
			}
			Err(_) => {
				_ = connection.with_timeout(Duration.millis(20)).write_utf8!("ERROR :Bouncer full\r\n") ?? {}
				Ok(state)
			}
		}
		Err(TcpErr(TimedOut)) => Ok(state)
		Err(err) => Err(err)
	}
}

checkpoint! : BouncerStore.Store, BouncerCursor.Map, BouncerPeer.State => Try({}, _)
checkpoint! = |store, prior, next| {
	if (prior == next.devices) Ok({}) else BouncerStore.save!(store, next.shared.core, next.devices)
}
