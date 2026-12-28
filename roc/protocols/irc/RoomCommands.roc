import Names
import RoomChannels
import RoomState

RoomCommands :: [].{
	read : RoomState.State, U64, Str, List(Str) -> Try(RoomState.Output, RoomState.Err)
	read = |state, id, command, params| {
		member = state.members.get(id) ? |_| UnknownMember
		out = { state, deliveries: [] }
		reply = |code, args| RoomState.reply(state, id, code, args).map_ok(|deliveries| { state, deliveries })
		match (command, params) {
			("PRIVMSG", [_, ""]) => reply("412", ["No text to send"])
			("JOIN", [name, ..]) | ("PART", [name, ..]) | ("TOPIC", [name, ..]) | ("NAMES", [name, ..]) | ("PRIVMSG", [name, ..]) | ("NOTICE", [name, ..]) if RoomState.valid_channel(name) =>
				RoomChannels.route(state, id, member, command, name, params)
			("PRIVMSG", [nick, text]) | ("NOTICE", [nick, text]) if Names.nick(nick) and text != "" =>
				direct(state, id, member.nick, command, nick, text)
			("NOTICE", _) => Ok(out)
			("NICK", [nick]) => rename(state, id, nick)
			("JOIN", _) | ("PART", _) | ("NAMES", _) | ("TOPIC", _) => reply("403", ["*", "Invalid channel"])
			("PRIVMSG", _) => reply("401", ["*", "Use a channel or a nickname and a message"])
			_ => reply("421", [command, "Unknown command"])
		}
	}
}

rename : RoomState.State, U64, Str -> Try(RoomState.Output, RoomState.Err)
rename = |state, id, nick| {
	member = state.members.get(id) ? |_| UnknownMember
	valid = Names.nick(nick) and nick.count_utf8_bytes() <= 24
	used = state.members.to_list().any(|(other, value)| other != id and Names.key(value.nick) == Names.key(nick))
	if !valid or used {
		deliveries = RoomState.reply(state, id, if (valid) "433" else "432", [nick, "Nickname unavailable"])?
		return Ok({ state, deliveries })
	}
	line = RoomState.line(RoomState.source(member.nick), "NICK", [nick])?
	deliveries = if (!member.channels.is_empty()) RoomState.broadcast(state, member.channels, line) else [{ id, line }]
	Ok({ state: { ..state, members: state.members.insert(id, { ..member, nick }) }, deliveries })
}

## Address a logical member so account delivery can outlive a socket.
direct : RoomState.State, U64, Str, Str, Str, Str -> Try(RoomState.Output, RoomState.Err)
direct = |state, id, sender, command, nick, text| {
	key = Names.key(nick)
	found = state.members.to_list().find_first(|(_, member)| Names.key(member.nick) == key)
	match found {
		Ok((recipient, member)) => {
			line = RoomState.line(RoomState.source(sender), command, [member.nick, text])?
			Ok({ state, deliveries: [{ id: recipient, line }] })
		}
		Err(_) if command == "NOTICE" => Ok({ state, deliveries: [] })
		Err(_) => {
			deliveries = RoomState.reply(state, id, "401", [nick, "No such nick"])?
			Ok({ state, deliveries })
		}
	}
}
