import pf.Duration
import pf.Monotonic
import pf.Stdout
import pf.Tcp
import irc.Irc
import BouncerPeer
import BouncerLink
import Net
import Settings

BouncerApp :: [].{
	run! : U16, U16, Str, Str => Try({}, _)
	run! = |listen_port, upstream_port, nick, password| {
		if upstream_port == 0 {
			return Err(InvalidPort)
		}
		credential = Settings.upstream_password!(password)?
		config = { port: upstream_port, credential }
		link = BouncerLink.connect!(config, nick)?
		listener = Tcp.listen!("127.0.0.1", listen_port, Duration.seconds(2))?
		_ = Stdout.line!("LISTEN ${listener.local_port!()?.to_str()}")?
		loop!(listener, config, link, password)
	}
}

step! : BouncerPeer.State, Tcp.Connection, Str => Try(BouncerPeer.State, _)
step! = |state, upstream, password| {
	updated = match Net.read!(upstream)? {
		Ended => {
			return Err(UpstreamEnded)
		}
		Idle => state
		Line(line) => {
			out = Irc.Bouncer.upstream(state.core, line)?
			next = BouncerPeer.deliver!(state, upstream, out)?
			if out.state.upstream.phase == Closed {
				return Err(UpstreamClosed)
			}
			next
		}
	}
	BouncerPeer.tick!(updated, upstream, password)
}

loop! : Tcp.Listener, BouncerLink.Config, BouncerLink.Link, Str => Try({}, _)
loop! = |listener, config, link, password| {
	var $state = { core: link.core, peer: Detached }
	var $socket = link.socket
	while True {
		match step!($state, $socket, password) {
			Ok(next) => {
				$state = next
			}
			Err(UpstreamEnded) | Err(TcpErr(_)) => {
				resumed = BouncerLink.reconnect!(config, $state.core)?
				$socket = resumed.socket
				$state = { ..$state, core: resumed.core }
			}
			Err(err) => {
				return Err(err)
			}
		}
		free = match $state.peer {
			Detached => True
			Connected(_) => False
		}
		match listener.accept!({ accept_timeout: After(Duration.millis(5)), io_timeout: Duration.seconds(2) }) {
			Ok(connection) if free => {
				now = Monotonic.now!()
				attached = Irc.Bouncer.attach($state.core)?
				$state = { core: attached.state, peer: Connected({ connection: connection.with_line_limit(4608), accepted: now, active: now, ping: False }) }
			}
			Ok(connection) => {
				_ = connection.write_utf8!("ERROR :Bouncer already attached\r\n") ?? {}
			}
			Err(TcpErr(TimedOut)) => {}
			Err(err) => {
				return Err(err)
			}
		}
	}
}
