## Commands for the local #roc room. Never forward a raw terminal line.
import irc.Irc

Chat :: [].{
	Action : [Skip, Help, Invalid, Send(Str), Quit]
	help : Str
	help = "Type to chat in #roc. /msg nick text, /nick name, /names, /topic, /part, /join, /quit. Use // for a leading slash."

	action : Irc.Client.State, Str -> Action
	action = |state, text| {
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
			"/join" => send("JOIN", ["#roc"])
			"/part" => send("PART", ["#roc"])
			"/names" => send("NAMES", ["#roc"])
			"/topic" => send("TOPIC", ["#roc"])
			_ if text.starts_with("/nick ") => {
				nick = text.drop_prefix("/nick ")
				if !Irc.Room.valid_nick(nick) {
					return Invalid
				}
				send("NICK", [nick])
			}
			_ if text.starts_with("/msg ") => {
				match text.drop_prefix("/msg ").split_first(" ") {
					Ok({ before, after }) if Irc.Room.valid_nick(before) and after != "" =>
						send("PRIVMSG", [before, after])
					_ => Invalid
				}
			}
			_ if text.starts_with("//") => send("PRIVMSG", ["#roc", text.drop_prefix("/")])
			_ if text.starts_with("/") => Invalid
			_ => send("PRIVMSG", ["#roc", text])
		}
	}
}

user = { nick: "alice", phase: Ready }

expect Chat.action(user, "hello there") == Send("PRIVMSG #roc :hello there")
expect Chat.action(user, "/msg bob hey there") == Send("PRIVMSG bob :hey there")
expect Chat.action(user, "//hey") == Send("PRIVMSG #roc /hey")
expect Chat.action(user, "/names") == Send("NAMES #roc")
expect Chat.action(user, "/quit") == Quit
expect ["/msg bob", "/msg #roc private", "/nick #roc", "/msg  text", "/nick ", "/nick a b", "/unknown", "bad\rinput", "bad\ninput", Str.repeat("🚀", 120)].all(|text| Chat.action(user, text) == Invalid)
