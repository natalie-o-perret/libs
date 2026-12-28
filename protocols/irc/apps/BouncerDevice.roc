## Registration alone can claim a device. Reject duplicate claims before
## writing any welcome, chat or channel refresh requests.
import irc.Irc
import BouncerCursor
import Device

BouncerDevice :: [].{
	attach : Irc.Bouncer.SharedOutput, BouncerCursor.Map, U64 -> Irc.Bouncer.SharedOutput
	attach = |out, devices, id| {
		user = name(out.state, id)
		if !user.starts_with("device-") {
			return out
		}
		key = user.drop_prefix("device-")
		others = out.state.sessions.remove(id)
		if !Device.valid(key) {
			return refuse(out, id, "Invalid device ID")
		}
		if others.to_list().any(|(_, peer)| peer.phase == Ready and peer.user == user) {
			return refuse(out, id, "Device already attached")
		}
		if !devices.contains(key) and devices.len() >= BouncerCursor.limit {
			return refuse(out, id, "Device limit reached")
		}
		history = out.state.core.history
		unread = history.take_last(devices.get(key).ok_or(history.len()))
		deliveries = out.deliveries.map(
			|delivery| {
				lines = delivery.lines.drop_last(history.len()).concat(unread)
				{ ..delivery, lines }
			},
		)
		{ ..out, deliveries }
	}

	## Only a completed write to an authenticated peer consumes its backlog.
	delivered : Irc.Bouncer.SharedState, BouncerCursor.Map, U64 -> BouncerCursor.Map
	delivered = |shared, devices, id| {
		user = name(shared, id)
		if (user.starts_with("device-")) devices.insert(user.drop_prefix("device-"), 0) else devices
	}
}

name : Irc.Bouncer.SharedState, U64 -> Str
name = |shared, id| match shared.sessions.get(id) {
	Ok(session) if session.phase == Ready => session.user
	_ => ""
}

refuse : Irc.Bouncer.SharedOutput, U64, Str -> Irc.Bouncer.SharedOutput
refuse = |out, id, reason| {
	state = Irc.Bouncer.shared_detach(out.state, id)
	{ state, auth: NoAuth, deliveries: [{ id, lines: ["ERROR :${reason}"] }], upstream: [] }
}
