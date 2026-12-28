## The room uses canonical channel keys throughout.
import Wire
import Names

RoomState :: [].{
	Member : { nick : Str, channels : List(Str) }
	State : { members : Dict(U64, Member), topics : Dict(Str, Str) }
	Delivery : { id : U64, line : Str }
	Output : { state : State, deliveries : List(Delivery) }
	Err : [UnknownMember, NickInUse, InvalidNick, RoomFull, InvalidLine, LineTooLong]
	line : Str, Str, List(Str) -> Try(Str, Err)
	line = |prefix, command, params| {
		text = ":${prefix} ${Wire.line(command, params)?}"
		_ = Wire.read(text)?
		Ok(text)
	}
	source : Str -> Str
	source = |nick| "${nick}!roc@localhost"
	reply : State, U64, Str, List(Str) -> Try(List(Delivery), Err)
	reply = |state, id, code, params| {
		member = state.members.get(id) ? |_| UnknownMember
		Ok([{ id, line: line("irc.local", code, params.prepend(member.nick))? }])
	}
	valid_channel : Str -> Bool
	valid_channel = |name| Names.channel(name) and name.count_utf8_bytes() <= 50 and name.to_utf8().all(|byte| byte > 32 and byte != 127)

	## A peer sharing several channels still gets only one NICK or QUIT.
	broadcast : State, List(Str), Str -> List(Delivery)
	broadcast = |state, channels, text| state.members.to_list()
		.keep_if(|(_, member)| member.channels.any(|name| channels.contains(name)))
		.map(|(id, _)| { id, line: text })

	prune : State, List(Str) -> State
	prune = |state, channels| {
		topics = channels.fold(
			state.topics,
			|saved, channel| {
				occupied = state.members.to_list().any(|(_, member)| member.channels.contains(channel))
				if (occupied) saved else saved.remove(channel)
			},
		)
		{ ..state, topics }
	}
}
