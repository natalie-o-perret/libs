import pf.Cmd
import pf.Monotonic
import pf.Stdout
import pf.Tcp
import irc.Irc
import Chat
import Console
import Net

Interactive :: [].{
	run! : Tcp.Connection, Irc.Client.State, Str => Try({}, _)
	run! = |connection, session, channel| {
		if !Irc.Room.valid_channel(channel) {
			return Err(InvalidChannel)
		}
		_ = Net.write!(connection, [Irc.Client.send(session, "JOIN", [channel])?])?
		_ = Stdout.line!(Chat.help)?
		reader = Console.start!({})?
		result = loop!(connection, session, reader, channel)
		closed = reader.close!()
		_ = result?
		closed
	}
}

loop! : Tcp.Connection, Irc.Client.State, Cmd.Child, Str => Try({}, _)
loop! = |connection, initial, reader, channel| {
	var $target = channel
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
				match Chat.action($session, $target, text) {
					Skip => {}
					Help => Stdout.line!(Chat.help)?
					Invalid => Stdout.line!("Invalid or oversized message. Type /help for commands.")?
					Send(line) => {
						_ = Net.write!(connection, [line])?
						if line.starts_with("JOIN ") {
							$target = line.drop_prefix("JOIN ")
						}
					}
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
