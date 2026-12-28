import pf.Cmd
import pf.Monotonic
import pf.Stdout
import pf.Tcp
import irc.Irc
import Chat
import Console
import Net

Interactive :: [].{
	run! : Tcp.Connection, Irc.Client.State => Try({}, _)
	run! = |connection, session| {
		_ = Net.write!(connection, [Irc.Client.send(session, "JOIN", ["#roc"])?])?
		_ = Stdout.line!(Chat.help)?
		reader = Console.start!({})?
		result = loop!(connection, session, reader)
		closed = reader.close!()
		_ = result?
		closed
	}
}

loop! : Tcp.Connection, Irc.Client.State, Cmd.Child => Try({}, _)
loop! = |connection, initial, reader| {
	var $session = initial
	var $pending = []
	while True {
		match Net.read!(connection)? {
			Ended => {
				return Err(ServerClosed)
			}
			Idle => {}
			Line(line) => {
				out = Irc.Client.receive($session, line)?
				_ = Net.write!(connection, out.send)?
				_ = Stdout.line!(Str.inspect(line))?
				if out.state.phase == Closed {
					return Err(ServerClosed)
				}
				$session = out.state
			}
		}
		match Console.next!(reader, $pending)? {
			Idle(bytes) => {
				$pending = bytes
			}
			Ended => {
				return quit!(connection)
			}
			Line(text, rest) => {
				$pending = rest
				match Chat.action($session, text) {
					Skip => {}
					Help => Stdout.line!(Chat.help)?
					Invalid => Stdout.line!("Invalid or oversized message. Type /help for commands.")?
					Send(line) => Net.write!(connection, [line])?
					Quit => {
						return quit!(connection)
					}
				}
			}
		}
	}
}

## Drain outstanding replies until the peer confirms detachment with EOF.
quit! : Tcp.Connection => Try({}, _)
quit! = |connection| {
	_ = Net.write!(connection, ["QUIT"])?
	started = Monotonic.now!()
	while started.elapsed!().to_millis() < 3000 {
		match Net.read!(connection)? {
			Ended => {
				return Ok({})
			}
			Idle => {}
			Line(line) => Stdout.line!(Str.inspect(line))?
		}
	}
	Err(DetachTimeout)
}
