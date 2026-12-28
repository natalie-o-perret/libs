## The cursor is an unread suffix length into one bounded incoming log.
## Checkpoints extend the old snapshot only once a named device is used.
import irc.Irc
import Device

BouncerCursor :: [].{
	Map : Dict(Str, U64)
	Saved : { state : Irc.Snapshot.State, devices : Map }
	limit : U64
	limit = 64

	advance : Map, U64 -> Map
	advance = |devices, size| {
		Dict.from_list(devices.to_list().map(|(id, count)| (id, if (count < size) count + 1 else size)))
	}

	encode : Map -> Str
	encode = |devices| {
		if devices.is_empty() {
			return ""
		}
		items = devices.to_list().map(|(id, count)| "${id}=${count.to_str()}")
		"roc-irc-devices-v1 ${Str.join_with(items, " ")}\n"
	}

	decode : Str, U16, Str -> Try(Saved, [InvalidSnapshot])
	decode = |owner, port, text| {
		if !text.starts_with("roc-irc-devices-v1 ") {
			return Ok({ state: Irc.Snapshot.decode(owner, port, text)?, devices: Dict.empty() })
		}
		{ before: header, after: body } = text.split_first("\n") ? |_| InvalidSnapshot
		state = Irc.Snapshot.decode(owner, port, body)?
		items = header.drop_prefix("roc-irc-devices-v1 ").split_on(" ")
		if items.len() > limit {
			return Err(InvalidSnapshot)
		}
		devices = items.fold_try(
			Dict.empty(),
			|acc, item| {
				{ before: id, after: raw } = item.split_first("=") ? |_| InvalidSnapshot
				count = U64.from_str(raw) ? |_| InvalidSnapshot
				if !Device.valid(id) or acc.contains(id) or count > state.history.len() or raw != count.to_str() {
					return Err(InvalidSnapshot)
				}
				Ok(acc.insert(id, count))
			},
		)?
		Ok({ state, devices })
	}
}

cursors = Dict.from_list([("phone", 0), ("tablet", 1)])

body = "roc-irc-v1\na\n1\na\n0\n1\n:b PRIVMSG a hello\n"

expect BouncerCursor.advance(cursors, 1) == Dict.from_list([("phone", 1), ("tablet", 1)])
expect BouncerCursor.decode("a", 1, body).map_ok(|saved| saved.devices) == Ok(Dict.empty())
expect BouncerCursor.decode("a", 1, BouncerCursor.encode(cursors).concat(body)).map_ok(|saved| saved.devices) == Ok(cursors)
expect ["", "phone=2", "phone=-1", "phone=0 phone=1", "phone=1 invalid", "var!=0", "phone=00"].all(|item| BouncerCursor.decode("a", 1, "roc-irc-devices-v1 ${item}\n${body}").is_err())
