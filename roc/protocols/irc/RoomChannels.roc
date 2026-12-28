import RoomState

RoomChannels :: [].{
	route : RoomState.State, U64, RoomState.Member, Str, Str, List(Str) -> Try(RoomState.Output, RoomState.Err)
	route = |state, id, member, command, name, params| {
		joined = member.channels.contains(name)
		source = RoomState.source(member.nick)
		out = { state, deliveries: [] }
		reply = |code, args| RoomState.reply(state, id, code, args).map_ok(|deliveries| { state, deliveries })
		match (command, params) {
			("JOIN", [_]) if joined => Ok(out)
			("JOIN", [_]) if member.channels.len() >= 32 => reply("405", [name, "Too many channels"])
			("JOIN", [_]) => {
				updated = { ..state, members: state.members.insert(id, { ..member, channels: member.channels.append(name) }) }
				join = RoomState.line(source, "JOIN", [name])?
				names = names_reply(updated, id, name)?
				topic = match state.topics.get(name) {
					Ok(text) if text != "" => RoomState.reply(updated, id, "332", [name, text])?
					_ => []
				}
				Ok({ state: updated, deliveries: RoomState.broadcast(updated, [name], join).concat(topic).concat(names) })
			}
			("PART", [_, ..]) if joined => {
				line = RoomState.line(source, "PART", params)?
				remaining = member.channels.keep_if(|channel| channel != name)
				updated = { ..state, members: state.members.insert(id, { ..member, channels: remaining }) }
				Ok({ state: RoomState.prune(updated, [name]), deliveries: RoomState.broadcast(state, [name], line) })
			}
			("PRIVMSG", [_, text]) | ("NOTICE", [_, text]) if joined and text != "" => {
				line = RoomState.line(source, command, params)?
				Ok({ state, deliveries: RoomState.broadcast(state, [name], line).keep_if(|delivery| delivery.id != id) })
			}
			("NOTICE", _) => Ok(out)
			("NAMES", [_]) => names_reply(state, id, name).map_ok(|deliveries| { state, deliveries })
			("TOPIC", [_]) => match state.topics.get(name) {
				Ok(text) if text != "" => reply("332", [name, text])
				Err(_) if name == "#roc" => reply("332", [name, "roc-libs local room"])
				_ => reply("331", [name, "No topic is set"])
			}
			("TOPIC", [_, text]) if joined => {
				if text.count_utf8_bytes() > 300 {
					return reply("417", ["Topic too long"])
				}
				line = RoomState.line(source, command, params)?
				Ok({ state: { ..state, topics: state.topics.insert(name, text) }, deliveries: RoomState.broadcast(state, [name], line) })
			}
			_ if !joined => reply("442", [name, "You are not on that channel"])
			_ => reply("461", [command, "Invalid parameters"])
		}
	}
}

names_reply : RoomState.State, U64, Str -> Try(List(RoomState.Delivery), RoomState.Err)
names_reply = |state, id, name| {
	nicks = state.members.to_list().keep_if(|(_, member)| member.channels.contains(name)).map(|(_, member)| member.nick)
	first = names_chunk(state, id, name, nicks)?
	last = RoomState.reply(state, id, "366", [name, "End of /NAMES list"])?
	Ok(first.concat(last))
}

## Twelve 24-byte nicks plus the server prefix and channel fit within 510 bytes.
names_chunk : RoomState.State, U64, Str, List(Str) -> Try(List(RoomState.Delivery), RoomState.Err)
names_chunk = |state, id, name, nicks| {
	head = RoomState.reply(state, id, "353", ["=", name, Str.join_with(nicks.take_first(12), " ")])?
	if nicks.len() <= 12 {
		return Ok(head)
	}
	Ok(head.concat(names_chunk(state, id, name, nicks.drop_first(12))?))
}
