## A bounded, versioned snapshot of confirmed bouncer state. Never store PASS,
## raw downstream commands, authentication state or server control messages.
import Line
import Names
import Relay
import RoomState
import Wire

Snapshot :: [].{
	State : { nick : Str, channels : Dict(Str, Str), history : List(Str) }
	limit : U64
	limit = 65536

	encode : Str, U16, State -> Try(Str, [InvalidSnapshot])
	encode = |owner, port, state| {
		channels = state.channels.to_list().map(|(_, channel)| channel)
		header = ["roc-irc-v1", owner, port.to_str(), state.nick, channels.len().to_str(), state.history.len().to_str()]
		text = Str.join_with(header.concat(channels).concat(state.history).append(""), "\n")
		if decode(owner, port, text) != Ok(state) {
			return Err(InvalidSnapshot)
		}
		Ok(text)
	}

	decode : Str, U16, Str -> Try(State, [InvalidSnapshot])
	decode = |owner, port, text| {
		if text.count_utf8_bytes() > limit or !text.ends_with("\n") or text.contains("\r") {
			return Err(InvalidSnapshot)
		}
		match text.drop_suffix("\n").split_on("\n") {
			["roc-irc-v1", id, endpoint, nick, rooms, records, .. as lines] => {
				if id != owner or !Names.nick(id) or endpoint != port.to_str() or !Names.nick(nick) or nick.count_utf8_bytes() > 505 {
					return Err(InvalidSnapshot)
				}
				count = U64.from_str(rooms) ? |_| InvalidSnapshot
				size = U64.from_str(records) ? |_| InvalidSnapshot
				if count > 128 or size > 100 or count + size != lines.len() {
					return Err(InvalidSnapshot)
				}
				channels = lines.take_first(count).fold_try(Dict.empty(), add)?
				history = lines.drop_first(count)
				if !history.all(valid_chat) {
					return Err(InvalidSnapshot)
				}
				Ok({ nick, channels, history })
			}
			_ => Err(InvalidSnapshot)
		}
	}
}

add : Dict(Str, Str), Str -> Try(Dict(Str, Str), [InvalidSnapshot])
add = |channels, name| {
	key = Names.key(name)
	if !RoomState.valid_channel(name) or channels.contains(key) {
		return Err(InvalidSnapshot)
	}
	Ok(channels.insert(key, name))
}

valid_chat : Str -> Bool
valid_chat = |text| match Wire.read(text) {
	Ok(msg) => Relay.chat(msg) and msg.tags.is_empty() and Line.format(msg) == text
	Err(_) => False
}

private = ":nick!u@host PRIVMSG new :hello there"

saved = { nick: "new", channels: Dict.from_list([("#room", "#Room")]), history: [private] }

header = "roc-irc-v1\nalice\n6667\nnew\n1\n1\n#Room\n"

expect Snapshot.encode("alice", 6667, saved) == Ok("${header}${private}\n")
expect Snapshot.decode("alice", 6667, "${header}${private}\n") == Ok(saved)
expect Snapshot.decode("other", 6667, "${header}${private}\n").is_err()
expect Snapshot.decode("alice", 6668, "${header}${private}\n").is_err()
expect Snapshot.decode("alice", 6667, "roc-irc-v1\nalice\n6667\nnew\n2\n0\n#a\n#A\n").is_err()
expect Snapshot.encode("alice", 6667, { ..saved, history: List.repeat(private, 101) }).is_err()
expect ["", "PASS token\n", ":s JOIN #room\n", ":s NOTICE test bad\r\n", "@id=x :s NOTICE nick text\n", private, "${private}\nQUIT\n", ":s PRIVMSG nick bad\u(0000)\n"].all(|text| Snapshot.decode("alice", 6667, header.concat(text)).is_err())
