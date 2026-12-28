import data.Base64
import ui.Tui
import ftp.Ftp
import http.Http
import irc.Irc
import mail.Mail
import sftp.Sftp
import torrent.Torrent

Protocols :: [].{
	operation : Str -> (Str -> Str)
	operation = |name| match name {
		"26" => |s| Tui.Keys.feed(Ready, s.to_utf8()).keys.len().to_str()
		"27" => |s| Tui.Editor.update(Tui.Editor.empty, Text(s)).text
		"28" => |s| Tui.Screen.frame({ width: 4, height: 2 }, [s, s], Hidden).map_ok(|f| Str.join_with(f.rows, "\n")).ok_or("ERROR")
		"29" => |s| Tui.Style.line([Tui.Style.span(s, { fg: Red })], 12)
		"30" => |s| Tui.Mouse.read(s.to_utf8()).map_ok(|event| "${event.x.to_str()},${event.y.to_str()}").ok_or("ERROR")
		"31" => |s| Ftp.Reply.read(s.to_utf8()).map_ok(|v| v.reply.code.to_str()).ok_or("ERROR")
		"32" => |s| Ftp.Passive.parse_pasv({ code: 227, lines: [s] }).map_ok(|v| "${v.host}:${v.port.to_str()}").ok_or("ERROR")
		"33" => |s| Http.Form.encode([("name", s), ("n", "42")])
		"34" => |s| Http.Links.parse(s).map_ok(|links| Str.join_with(links.map(|link| link.uri), ",")).ok_or("ERROR")
		"35" => |s| Http.Retry.delay([("Retry-After", s)], 1, 60000, 0).to_str()
		"36" => |s| Str.join_with(Http.Parameters.cookies("tag", True, Array([s, "two"])), "&")
		"37" => |s| Irc.parse(s).map_ok(Irc.format).ok_or("ERROR")
		"38" => |s| Irc.Modes.format(Irc.Modes.parse(s, ["alice", "bob"])).modes
		"39" => |s| {
			msg = Irc.parse(s)
			msg.map_ok(|m| Irc.History.select(List.repeat({ msg: m, time: "2026-09-01T00:00:00.000Z" }, 32), "LATEST", ["*"], 5).map_ok(|v| v.entries.len().to_str()).ok_or("ERROR")).ok_or("ERROR")
		}
		"40" => |s| Base64.encode(Irc.Sasl.plain("", "guest", s))
		"41" => |s| Irc.Ctcp.decode(s).map_ok(|v| v.args).ok_or("ERROR")
		"42" => |s| Irc.Xdcc.request(U64.from_str(s).ok_or(0))
		"43" => |s| Irc.Client.start({ nick: s, user: "user", real_name: "Real Name" }).map_ok(|v| Str.join_with(v.send, "\n")).ok_or("ERROR")
		"44" => |s| Irc.Server.start("local").map_ok(|state| Irc.Server.receive(state, s).map_ok(|v| v.state.user).ok_or("ERROR")).ok_or("ERROR")
		"45" => |s| Irc.ServerSessions.attach(Irc.ServerSessions.empty, 1, Account("account"), s).map_ok(|v| v.nick).ok_or("ERROR")
		"46" => |s| Irc.Bouncer.start({ nick: s, user: "user", real_name: "Real Name" }, "local", 50).map_ok(|v| Str.join_with(v.upstream, "\n")).ok_or("ERROR")
		"47" => |s| Irc.Snapshot.decode("account", 6667, s).map_ok(|v| v.nick).ok_or("ERROR")
		"49" => |s| Mail.Smtp.read(s.to_utf8()).map_ok(|v| v.reply.code.to_str()).ok_or("ERROR")
		"50" => |s| Mail.Pop3.read(s.to_utf8()).map_ok(|v| v.reply.text).ok_or("ERROR")
		"51" => |s| Mail.Message.read(s.to_utf8()).map_ok(|v| v.headers.len().to_str()).ok_or("ERROR")
		"52" => |s| Sftp.encode({ kind: 103, payload: s.to_utf8() }).map_ok(Base64.encode).ok_or("ERROR")
		"53" => |s| Sftp.Attributes.encode({ ..Sftp.Attributes.empty, size: Present(U64.from_str(s).ok_or(0)) }).map_ok(Base64.encode).ok_or("ERROR")
		"54" => |s| Sftp.Request.encode({ id: 7, body: Stat(s.to_utf8()) }).map_ok(binary).ok_or("ERROR")
		"55" => |s| Sftp.Response.encode({ id: 7, body: Data(s.to_utf8()) }).map_ok(binary).ok_or("ERROR")
		"56" => |s| Torrent.decode(s.to_utf8()).map_ok(|v| Str.from_utf8(Torrent.encode(v)).ok_or("ERROR")).ok_or("ERROR")
		"57" => |s| Torrent.read_metainfo(s.to_utf8()).map_ok(|v| Torrent.info_hash_hex(v)).ok_or("ERROR")
		"58" => |s| Torrent.read_bitfield(s.to_utf8(), s.count_utf8_bytes() * 8).map_ok(|b| b.count().to_str()).ok_or("ERROR")
		"59" => |s| Base64.encode(Torrent.handshake(s.to_utf8(), s.to_utf8()))
		"60" => |s| Torrent.read_announce(s.to_utf8()).map_ok(|v| v.interval.to_str()).ok_or("ERROR")
		"61" => |s| {
			hash = [169, 153, 62, 54, 71, 6, 129, 106, 186, 62, 37, 113, 120, 80, 194, 108, 156, 208, 216, 157]
			fresh = Torrent.piece(0, hash, s.count_utf8_bytes())
			flag(fresh.store(0, s.to_utf8()).ok_or(fresh).verify().is_ok())
		}
		_ => |_| "ERROR"
	}
}

binary = |s| Base64.encode(s.payload)

flag = |yes| if yes {
	"1"
} else {
	"0"
}
