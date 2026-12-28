import pf.Duration
import pf.Monotonic
import pf.Stdout
import pf.Tcp
import irc.Irc
import BouncerPeer
import BouncerLink
import Net
import BouncerStore
import Endpoint
import Settings

BouncerApp :: [].{
	run! : U16, U16, Str, Str => Try({}, _)
	run! = |listen_port, upstream_port, nick, password| {
		if upstream_port == 0 {
			return Err(InvalidPort)
		}
		limit = Endpoint.client_limit!({})?
		fallback = if (Endpoint.upstream!({})?.starts_with("tls://")) "" else password
		credential = Settings.upstream_password!(fallback)?
		store = BouncerStore.open!(nick, upstream_port)?
		config = { port: upstream_port, credential, store }
		link = BouncerLink.start!(config, nick)?
		listener = Endpoint.listen!(listen_port)?
		_ = Stdout.line!("LISTEN ${listener.local_port!()?.to_str()}")?
		loop!(listener, config, link, password, limit)
	}
}

step! : BouncerPeer.State, Tcp.Connection, Str, BouncerStore.Store => Try(BouncerPeer.Step, _)
step! = |state, upstream, password, store| {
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
			if out.state.core.upstream.phase == Ready {
				_ = BouncerStore.update!(store, state.shared.core, out.state.core)?
			}
			if Net.write!(upstream, out.upstream).is_err() {
				return Ok(Lost(state))
			}
			next = BouncerPeer.deliver!(state, out)
			if out.state.core.upstream.phase == Closed {
				return Err(UpstreamClosed)
			}
			next
		}
	}
	Ok(BouncerPeer.tick!(updated, updated.peers.keys(), upstream, password))
}

loop! : Tcp.Listener, BouncerLink.Config, BouncerLink.Link, Str, U64 => Try({}, _)
loop! = |listener, config, link, password, limit| {
	var $state = { shared: Irc.Bouncer.shared_start(link.core), peers: Dict.empty() }
	var $socket = link.socket
	slots = List.repeat(0, limit).map_with_index(|_, index| index)
	while True {
		match step!($state, $socket, password, config.store)? {
			Advanced(next) => {
				$state = next
			}
			Lost(previous) => {
				resumed = BouncerLink.reconnect!(config, previous.shared.core)?
				$socket = resumed.socket
				$state = BouncerPeer.resume(previous, resumed.core, Monotonic.now!())
			}
		}
		match listener.accept!({ accept_timeout: After(Duration.millis(5)), io_timeout: Duration.millis(250) }) {
			Ok(connection) => {
				peers = $state.peers
				match slots.find_first(|id| !peers.contains(id)) {
					Ok(id) => {
						now = Monotonic.now!()
						shared = Irc.Bouncer.shared_attach($state.shared, id)?
						peer = { connection: connection.with_line_limit(4608), accepted: now, active: now, ping: False }
						$state = { shared, peers: peers.insert(id, peer) }
					}
					Err(_) => {
						_ = connection.with_timeout(Duration.millis(20)).write_utf8!("ERROR :Bouncer full\r\n") ?? {}
					}
				}
			}
			Err(TcpErr(TimedOut)) => {}
			Err(err) => {
				return Err(err)
			}
		}
	}
}
