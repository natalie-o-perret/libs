## Own upstream registration here. Reconnects never resend user messages.
import pf.Monotonic
import pf.Sleep
import pf.Tcp
import irc.Irc
import Net
import BouncerStore
import Endpoint

BouncerLink :: [].{
	Config : { port : U16, credential : Str, store : BouncerStore.Store }
	Link : { socket : Tcp.Connection, core : Irc.Bouncer.State }

	start! : Config, Str => Try(Link, _)
	start! = |config, nick| match BouncerStore.load!(config.store)? {
		Fresh => {
			link = connect!(config, nick)?
			_ = BouncerStore.save!(config.store, link.core)?
			Ok(link)
		}
		Restore(saved) => {
			link = connect!(config, saved.nick)?
			if link.core.upstream.nick != saved.nick {
				return Err(UpstreamNickChanged)
			}
			_ = Net.write!(link.socket, saved.channels.to_list().map(|(_, channel)| "JOIN ${channel}"))?
			Ok({ ..link, core: { ..link.core, history: saved.history } })
		}
	}

	connect! : Config, Str => Try(Link, _)
	connect! = |config, nick| {
		started = Irc.Bouncer.start({ nick, user: "roc", real_name: "roc-libs bouncer" }, "bouncer.local", 100)?
		socket = Endpoint.connect!(config.port)?
		# Never send the device credential to an external network by default.
		registration = if config.credential == "" {
			started.upstream
		} else {
			pass = Irc.format({ command: "PASS", params: [config.credential], prefix: NoPrefix, tags: Dict.empty() })
			started.upstream.prepend(pass)
		}
		_ = Net.write!(socket, registration)?
		core = register!(started.state, socket, Monotonic.now!())?
		Ok({ socket, core })
	}

	reconnect! : Config, Irc.Bouncer.State => Try(Link, _)
	reconnect! = |config, previous| retry!(config, previous, [100, 200, 400, 800, 1600, 1600])
}

register! : Irc.Bouncer.State, Tcp.Connection, Monotonic => Try(Irc.Bouncer.State, _)
register! = |state, upstream, since| {
	if since.elapsed!().to_millis() >= 10000 {
		return Err(RegistrationTimeout)
	}
	match Net.read!(upstream)? {
		Ended => Err(UpstreamEnded)
		Idle => register!(state, upstream, since)
		Line(line) => {
			msg = Irc.parse(line) ? |_| InvalidLine
			if ["ERROR", "432", "433", "464", "465"].contains(msg.command) {
				return Err(RegistrationRefused)
			}
			out = Irc.Bouncer.upstream(state, line)?
			_ = Net.write!(upstream, out.upstream)?
			match out.state.upstream.phase {
				Ready => Ok(out.state)
				Closed => Err(RegistrationRefused)
				Registering => register!(out.state, upstream, since)
			}
		}
	}
}

retry! : BouncerLink.Config, Irc.Bouncer.State, List(U64) => Try(BouncerLink.Link, _)
retry! = |config, previous, delays| match delays {
	[] => Err(ReconnectExhausted)
	[delay, .. as rest] => {
		_ = Sleep.millis!(delay)?
		match resume!(config, previous) {
			Err(TcpErr(_)) | Err(UpstreamEnded) | Err(RegistrationTimeout) => retry!(config, previous, rest)
			other => other
		}
	}
}

resume! : BouncerLink.Config, Irc.Bouncer.State => Try(BouncerLink.Link, _)
resume! = |config, previous| {
	link = BouncerLink.connect!(config, previous.upstream.nick)?
	if link.core.upstream.nick != previous.upstream.nick {
		return Err(UpstreamNickChanged)
	}
	# Only server-confirmed JOINs populate the new session's channel map.
	joins = previous.channels.to_list().map(|(_, channel)| "JOIN ${channel}")
	_ = Net.write!(link.socket, joins)?
	core = { ..link.core, downstream: previous.downstream, history: previous.history }
	Ok({ ..link, core })
}
