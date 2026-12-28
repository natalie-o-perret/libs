## Registration consumes one line per poll, so a silent upstream never
## occupies another profile's registration deadline.
import pf.Monotonic
import pf.Tcp
import irc.Irc
import Net
import BouncerStore
import BouncerProfiles
import BouncerPeer
import Endpoint

BouncerLink :: [].{
	Joining : { socket : Tcp.Connection, core : Irc.Bouncer.State, since : Monotonic }

	seed! : BouncerProfiles.Profile => Try(BouncerPeer.State, _)
	seed! = |profile| {
		initial = start(profile.nick)?.state
		match BouncerStore.load!(profile.store)? {
			Fresh => Ok({ shared: Irc.Bouncer.shared_start(initial), devices: Dict.empty(), peers: Dict.empty() })
			Restore(saved) => {
				upstream = { nick: saved.state.nick, phase: Ready }
				core = { ..initial, upstream, history: saved.state.history, channels: saved.state.channels }
				Ok({ shared: Irc.Bouncer.shared_start(core), devices: saved.devices, peers: Dict.empty() })
			}
		}
	}

	begin! : BouncerProfiles.Profile, Str => Try(Joining, _)
	begin! = |config, nick| {
		started = start(nick)?
		socket = Endpoint.connect_to!(config.host, config.port)?
		registration = if config.credential == "" {
			started.upstream
		} else {
			pass = Irc.format({ command: "PASS", params: [config.credential], prefix: NoPrefix, tags: Dict.empty() })
			started.upstream.prepend(pass)
		}
		_ = Net.write!(socket, registration)?
		Ok({ socket, core: started.state, since: Monotonic.now!() })
	}

	poll! : Joining => Try(Joining, _)
	poll! = |link| {
		if link.since.elapsed!().to_millis() >= 10000 {
			return Err(RegistrationTimeout)
		}
		match Net.read!(link.socket)? {
			Ended => Err(UpstreamEnded)
			Idle => Ok(link)
			Line(line) => {
				msg = Irc.parse(line) ? |_| InvalidLine
				if ["ERROR", "432", "433", "464", "465"].contains(msg.command) {
					return Err(RegistrationRefused)
				}
				out = Irc.Bouncer.upstream(link.core, line)?
				_ = Net.write!(link.socket, out.upstream)?
				Ok({ ..link, core: out.state })
			}
		}
	}

	resume! : Joining, BouncerPeer.State, BouncerStore.Store => Try(BouncerPeer.State, _)
	resume! = |link, previous, store| {
		prior = previous.shared.core
		if prior.upstream.phase == Registering {
			_ = BouncerStore.save!(store, link.core, previous.devices)?
			return Ok(BouncerPeer.resume(previous, link.core, Monotonic.now!()))
		}
		if link.core.upstream.nick != prior.upstream.nick {
			return Err(UpstreamNickChanged)
		}
		# Only server-confirmed JOINs populate the new session's channel map.
		joins = prior.channels.to_list().map(|(_, channel)| "JOIN ${channel}")
		_ = Net.write!(link.socket, joins)?
		core = { ..link.core, history: prior.history }
		Ok(BouncerPeer.resume(previous, core, Monotonic.now!()))
	}
}

start : Str -> Try(Irc.Bouncer.Output, Irc.Bouncer.Err)
start = |nick| Irc.Bouncer.start({ nick, user: "roc", real_name: "roc-libs bouncer" }, "bouncer.local", 100)
