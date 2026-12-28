## One server, multiple channels and a shared nickname namespace.
import Names
import RoomCommands
import RoomState
import Wire

Room :: [].{
	State : RoomState.State
	Output : RoomState.Output
	Err : RoomState.Err
	capacity : U64
	capacity = 64
	empty : State
	empty = { topics: Dict.empty(), members: Dict.empty() }
	valid_channel : Str -> Bool
	valid_channel = RoomState.valid_channel
	valid_nick : Str -> Bool
	valid_nick = |nick| Names.nick(nick) and nick.count_utf8_bytes() <= 24

	add : State, U64, Str -> Try(State, Err)
	add = |state, id, nick| {
		if !valid_nick(nick) {
			return Err(InvalidNick)
		}
		if state.members.len() >= capacity {
			return Err(RoomFull)
		}
		if state.members.contains(id) {
			return Err(NickInUse)
		}
		if state.members.to_list().any(|(_, member)| Names.key(member.nick) == Names.key(nick)) {
			return Err(NickInUse)
		}
		Ok({ ..state, members: state.members.insert(id, { nick, channels: [] }) })
	}
	receive : State, U64, Str -> Try(Output, Err)
	receive = |state, id, text| {
		msg = Wire.read(text)?
		if msg.prefix != NoPrefix or !msg.tags.is_empty() {
			return Err(InvalidLine)
		}
		params = msg.params.map_with_index(|part, index| if (index == 0 and msg.command != "NICK" and valid_channel(part)) Names.key(part) else part)
		RoomCommands.read(state, id, msg.command, params)
	}
	remove : State, U64 -> Try(Output, Err)
	remove = |state, id| {
		removed = { ..state, members: state.members.remove(id) }
		updated = RoomState.prune(removed, state.members.get(id).map_ok(|member| member.channels).ok_or([]))
		deliveries = match state.members.get(id) {
			Ok(member) => RoomState.broadcast(updated, member.channels, RoomState.line(RoomState.source(member.nick), "QUIT", ["Disconnected"])?)
			_ => []
		}
		Ok({ state: updated, deliveries })
	}
}

room = { topics: Dict.empty(), members: Dict.from_list([(1, { nick: "alice", channels: ["#roc"] }), (2, { nick: "bob", channels: ["#roc"] }), (3, { nick: "eve", channels: [] })]) }

full = { topics: Dict.empty(), members: Dict.from_list(List.repeat(0, Room.capacity).map_with_index(|_, id| (id, { nick: "abcdefghijklmnopqrstu${id.to_str()}", channels: ["#wide"] }))) }

expect Room.add(Room.empty, 1, "alice").map_ok(|state| state.members.len()) == Ok(1)
expect Room.add(room, 4, "ALICE") == Err(NickInUse)
expect Room.add(room, 1, "other") == Err(NickInUse)
expect Room.add(Room.empty, 1, "bad nick") == Err(InvalidNick)
expect Room.add(Room.empty, 1, Str.repeat("a", 25)) == Err(InvalidNick)
expect Room.add(full, 99, "extra") == Err(RoomFull)
expect Room.add(full, 99, "bad nick") == Err(InvalidNick)
expect Room.receive(room, 1, "PRIVMSG #roc :hello").map_ok(|out| out.deliveries) == Ok([{ id: 2, line: ":alice!roc@localhost PRIVMSG #roc hello" }])
expect Room.receive(room, 1, "PRIVMSG #ROC :hello") == Room.receive(room, 1, "PRIVMSG #roc :hello")
expect Room.receive(room, 3, "NOTICE #roc :hello").map_ok(|out| out.deliveries) == Ok([])
expect Room.receive(room, 3, "PRIVMSG #roc :hello").map_ok(|out| out.deliveries.first().map_ok(|delivery| delivery.line)) == Ok(Ok(":irc.local 442 eve #roc :You are not on that channel"))
expect Room.receive(room, 3, "JOIN #roc").map_ok(|out| (out.state.members.get(3), out.deliveries.len())) == Ok((Ok({ nick: "eve", channels: ["#roc"] }), 5))
expect Room.receive(room, 1, "PART #roc").map_ok(|out| (out.state.members.get(1), out.deliveries.len())) == Ok((Ok({ nick: "alice", channels: [] }), 2))
expect Room.receive(room, 1, "NICK next").map_ok(|out| out.state.members.get(1)) == Ok(Ok({ nick: "next", channels: ["#roc"] }))
expect Room.receive(room, 1, "NICK BOB").map_ok(|out| out.state) == Ok(room)
expect Room.receive(room, 99, "NAMES #roc") == Err(UnknownMember)
expect Room.receive(room, 1, "TOPIC #roc").map_ok(|out| out.deliveries.first().map_ok(|delivery| delivery.line)) == Ok(Ok(":irc.local 332 alice #roc :roc-libs local room"))
expect Room.receive(room, 1, ":admin PRIVMSG #roc :spoof") == Err(InvalidLine)
expect Room.receive(room, 1, "PRIVMSG #roc :${Str.repeat("x", 490)}") == Err(LineTooLong)
expect Room.remove(room, 1).map_ok(|out| (out.state.members.len(), out.deliveries)) == Ok((2, [{ id: 2, line: ":alice!roc@localhost QUIT Disconnected" }]))
expect Room.remove(room, 99).map_ok(|out| out.state) == Ok(room)

expect Room.receive(room, 1, "PRIVMSG Eve :for you").map_ok(|out| out.deliveries) == Ok([{ id: 3, line: ":alice!roc@localhost PRIVMSG eve :for you" }])
expect Room.receive(room, 3, "NOTICE ALICE hi").map_ok(|out| out.deliveries) == Ok([{ id: 1, line: ":eve!roc@localhost NOTICE alice hi" }])
expect Room.receive(room, 3, "NOTICE outsider hi").map_ok(|out| out.deliveries) == Ok([])
expect Room.receive(room, 3, "PRIVMSG outsider hi").map_ok(|out| out.deliveries) == Ok([{ id: 3, line: ":irc.local 401 eve outsider :No such nick" }])

multi = { topics: Dict.empty(), members: Dict.from_list([(1, { nick: "one", channels: ["#red", "#blue"] }), (2, { nick: "two", channels: ["#red", "#blue"] }), (3, { nick: "three", channels: ["#blue"] })]) }

expect Room.receive(full, 0, "NAMES #wide").map_ok(|out| (out.deliveries.len(), out.deliveries.all(|item| item.line.count_utf8_bytes() <= 510))) == Ok((7, True))
expect Room.receive(multi, 1, "PRIVMSG #Red hello").map_ok(|out| out.deliveries) == Ok([{ id: 2, line: ":one!roc@localhost PRIVMSG #red hello" }])
expect Room.receive(multi, 3, "NOTICE #red hi").map_ok(|out| out.deliveries) == Ok([])
expect Room.receive(multi, 1, "NICK new").map_ok(|out| out.deliveries.len()) == Ok(3)
expect Room.remove(multi, 1).map_ok(|out| out.deliveries.len()) == Ok(2)
expect Room.receive(multi, 1, "TOPIC #red :a new topic").map_ok(|out| (out.state.topics.get("#red"), out.deliveries.len())) == Ok((Ok("a new topic"), 2))
expect Room.receive(multi, 3, "TOPIC #red :forbidden").map_ok(|out| out.state) == Ok(multi)
expect Room.receive(multi, 1, "PART #red").map_ok(|out| out.state.members.get(1)) == Ok(Ok({ nick: "one", channels: ["#blue"] }))
expect !Room.valid_channel("#${Str.repeat("x", 50)}")
