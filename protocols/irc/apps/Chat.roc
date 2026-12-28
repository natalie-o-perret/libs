## Commands for the selected channel. Never forward a raw terminal line.
import irc.Irc

Chat :: [].{
	Action : [Skip, Help, Invalid, Send(Str), Quit]
	help : Str
	help = "Type to chat. /msg nick|#channel text, /nick name, /names, /topic [text], /part [#channel], /join [#channel], /quit. Use // for a leading slash."

	action : Irc.Client.State, Str, Str -> Action
	action = |state, channel, text| {
		# Allow room for the source prefix added by the server.
		send = |command, params| match Irc.Client.send(state, command, params) {
			Ok(line) if line.count_utf8_bytes() <= 470 => Send(line)
			_ => Invalid
		}
		if text.to_utf8().any(|b| b < 32 or b == 127) {
			return Invalid
		}
		match text {
			"" => Skip
			"/help" => Help
			"/quit" => Quit
			"/join" => send("JOIN", [channel])
			"/part" => send("PART", [channel])
			"/names" => send("NAMES", [channel])
			"/topic" => send("TOPIC", [channel])
			_ if text.starts_with("/join ") => {
				name = text.drop_prefix("/join ")
				if (Irc.Room.valid_channel(name)) send("JOIN", [name]) else Invalid
			}
			_ if text.starts_with("/part ") => {
				name = text.drop_prefix("/part ")
				if (Irc.Room.valid_channel(name)) send("PART", [name]) else Invalid
			}
			_ if text.starts_with("/topic ") => send("TOPIC", [channel, text.drop_prefix("/topic ")])
			_ if text.starts_with("/nick ") => {
				nick = text.drop_prefix("/nick ")
				if !Irc.Room.valid_nick(nick) {
					return Invalid
				}
				send("NICK", [nick])
			}
			_ if text.starts_with("/msg ") => {
				match text.drop_prefix("/msg ").split_first(" ") {
					Ok({ before, after }) if (Irc.Room.valid_nick(before) or Irc.Room.valid_channel(before)) and after != "" =>
						send("PRIVMSG", [before, after])
					_ => Invalid
				}
			}
			_ if text.starts_with("//") => send("PRIVMSG", [channel, text.drop_prefix("/")])
			_ if text.starts_with("/") => Invalid
			_ => send("PRIVMSG", [channel, text])
		}
	}
}

user = { nick: "alice", phase: Ready }

expect Chat.action(user, "#roc", "hello there") == Send("PRIVMSG #roc :hello there")
expect Chat.action(user, "#roc", "/msg bob hey there") == Send("PRIVMSG bob :hey there")
expect Chat.action(user, "#roc", "//hey") == Send("PRIVMSG #roc /hey")
expect Chat.action(user, "#roc", "/names") == Send("NAMES #roc")
expect Chat.action(user, "#roc", "/quit") == Quit
expect ["/msg bob", "/join invalid", "/part #bad room", "/nick #roc", "/msg  text", "/nick ", "/nick a b", "/unknown", "bad\rinput", "bad\ninput", Str.repeat("🚀", 120)].all(|text| Chat.action(user, "#roc", text) == Invalid)

expect Chat.action(user, "#two", "hello") == Send("PRIVMSG #two hello")
expect Chat.action(user, "#two", "/join #One") == Send("JOIN #One")
expect Chat.action(user, "#two", "/msg #three hello") == Send("PRIVMSG #three hello")
expect Chat.action(user, "#two", "/topic hello world") == Send("TOPIC #two :hello world")
