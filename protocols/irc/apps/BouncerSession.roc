## Each profile owns its sockets, retry deadline, authentication and history.
## No sleeps or registration loops inside a profile's turn.
import pf.Monotonic
import pf.Tcp
import BouncerLink
import BouncerProfiles
import BouncerRelay
import BouncerPeer

BouncerSession :: [].{
	Network : {
		profile : BouncerProfiles.Profile,
		state : BouncerPeer.State,
		status : [Waiting(Monotonic, U64), Joining(BouncerLink.Joining), Online(Tcp.Connection)],
		listener : [Unbound, Bound(Tcp.Listener)],
		delays : List(U64),
	}

	start! : BouncerProfiles.Profile => Try(Network, _)
	start! = |profile| {
		state = BouncerLink.seed!(profile)?
		Ok({ profile, state, status: Waiting(Monotonic.now!(), 0), listener: Unbound, delays })
	}

	step! : Network, List(U64) => Try(Network, _)
	step! = |net, slots| match (net.status, net.listener) {
		(Online(upstream), Bound(listener)) => match BouncerRelay.step!(net.state, upstream, net.profile)? {
			Advanced(state) => Ok({ ..net, state: BouncerRelay.accept!(state, listener, slots)? })
			Lost(state) => retry!({ ..net, state })
		}
		(Online(_), Unbound) => Err(MissingListener)
		(Waiting(since, delay), _) if since.elapsed!().to_millis() < delay => Ok(net)
		(_, Unbound) if net.profile.name == "" => register!(net)
		_ => match register!(net) {
			Err(TcpErr(_)) | Err(UpstreamEnded) | Err(RegistrationTimeout) => retry!(net)
			Err(err) => Err(err)
			Ok(updated) => Ok(updated)
		}
	}
}

delays : List(U64)
delays = [100, 200, 400, 800, 1600, 1600]

retry! : BouncerSession.Network => Try(BouncerSession.Network, [ReconnectExhausted])
retry! = |net| match net.delays {
	[delay, .. as rest] => Ok({ ..net, status: Waiting(Monotonic.now!(), delay), delays: rest })
	[] if net.profile.name != "" => Ok({ ..net, status: Waiting(Monotonic.now!(), 5000) })
	[] => Err(ReconnectExhausted)
}

register! : BouncerSession.Network => Try(BouncerSession.Network, _)
register! = |net| {
	link = match net.status {
		Waiting(_, _) => BouncerLink.begin!(net.profile, net.state.shared.core.upstream.nick)?
		Joining(pending) => BouncerLink.poll!(pending)?
		Online(_) => {
			return Err(AlreadyOnline)
		}
	}
	if link.core.upstream.phase != Ready {
		return Ok({ ..net, status: Joining(link) })
	}
	state = BouncerLink.resume!(link, net.state, net.profile.store)?
	Ok({ ..net, state, status: Online(link.socket), delays })
}
