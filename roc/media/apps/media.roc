app [main!] {
	files: "../main.roc",
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
}

import files.Media
import files.Archive
import pf.Env
import pf.OsStr
import pf.Path
import pf.Stdout

main! : List(OsStr) => Try({}, _)
main! = |args| match args {
	[command, raw] => {
		path = Path.from_os_str(raw)
		op = command.to_str_try().ok_or("")
		if (op == "info" or op == "frame" or op == "audio") and Env.var!("LIBS_PREVIEW").ok_or("") == "1" {
			bytes = Media.preview!(op, path)?
			if !bytes.is_empty() {
				return Stdout.write_bytes!(bytes)
			}
		}
		match op {
			"info" => Stdout.line!(json(Media.open!(path)?.info()))
			"frame" => Stdout.write_bytes!(Media.open!(path)?.frame!()?)
			"audio" => Stdout.write_bytes!(Media.open!(path)?.audio!()?)
			"entries" => {
				for entry in Archive.entries!(path)? {
					_ = Stdout.line!("${entry.size.to_str()}\t${entry.path}")?
				}
				Ok({})
			}
			_ => Err(UnknownCommand)
		}
	}
	[command, raw, value] if command.to_str_try() == Ok("read") => {
		text = value.to_str_try() ? |_| InvalidIndex
		if text == "" or !text.to_utf8().all(|byte| byte >= '0' and byte <= '9') {
			return Err(InvalidIndex)
		}
		index = U64.from_str(text) ? |_| InvalidIndex
		Stdout.write_bytes!(Archive.read!(Path.from_os_str(raw), index)?)
	}
	_ => Err(Usage("roc-media (info|frame|audio|entries) PATH or roc-media read PATH INDEX"))
}

## Codec names were restricted to safe ASCII characters by the probe parser.
json : Media.Info -> Str
json = |info| {
	kind = match info.kind {
		Image => "image"
		Audio => "audio"
		Video => "video"
	}
	parts = [
		"\"kind\":\"${kind}\"",
		"\"width\":${info.width.to_str()}",
		"\"height\":${info.height.to_str()}",
		"\"sample_rate\":${info.sample_rate.to_str()}",
		"\"channels\":${info.channels.to_str()}",
		"\"video_codec\":\"${info.video_codec}\"",
		"\"audio_codec\":\"${info.audio_codec}\"",
	]
	"{${Str.join_with(parts, ",")}}"
}
