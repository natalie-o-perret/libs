## Parse only the explicitly requested ffprobe fields. No file tags are involved.
Probe :: [].{
	Info : { kind : [Audio, Image, Video], width : U64, height : U64, sample_rate : U64, channels : U64, video_codec : Str, audio_codec : Str }

	parse : Str -> Try(Info, [InvalidProbe, NoMedia])
	parse = |text| {
		var $info = empty
		var $format = ""
		for line in text.split_on("\n") {
			match line.trim().split_on("|") {
				["stream", .. as pairs] => {
					$info = stream($info, fields(pairs))?
				}
				["format", .. as pairs] => {
					$format = fields(pairs).get("format_name").ok_or("")
				}
				_ => {}
			}
		}
		if $info.video_codec == "" and $info.audio_codec == "" {
			return Err(NoMedia)
		}
		if $format == "" {
			return Err(InvalidProbe)
		}
		kind = if ($info.video_codec == "") Audio else if ($format.ends_with("_pipe")) Image else Video
		Ok({ ..$info, kind })
	}
}

empty : Probe.Info
empty = { kind: Audio, width: 0, height: 0, sample_rate: 0, channels: 0, video_codec: "", audio_codec: "" }

fields : List(Str) -> Dict(Str, Str)
fields = |pairs| pairs.fold(
	Dict.empty(),
	|values, pair| match pair.split_first("=") {
		Ok({ before, after }) => values.insert(before, after)
		Err(_) => values
	},
)

stream : Probe.Info, Dict(Str, Str) -> Try(Probe.Info, [InvalidProbe])
stream = |info, values| match values.get("codec_type").ok_or("") {
	"video" if info.video_codec == "" and values.get("disposition:attached_pic").ok_or("0") == "0" => {
		width = positive(values, "width")?
		height = positive(values, "height")?
		Ok({ ..info, width, height, video_codec: codec(values)? })
	}
	"audio" if info.audio_codec == "" => {
		sample_rate = positive(values, "sample_rate")?
		channels = positive(values, "channels")?
		Ok({ ..info, sample_rate, channels, audio_codec: codec(values)? })
	}
	_ => Ok(info)
}

positive = |values, key| {
	value = U32.from_str(Dict.get(values, key).ok_or("")) ? |_| InvalidProbe
	if value == 0 {
		return Err(InvalidProbe)
	}
	Ok(value.to_u64())
}

codec = |values| {
	name = Dict.get(values, "codec_name").ok_or("")
	if name == "" or name == "unknown" or !name.to_utf8().all(valid_byte) {
		return Err(InvalidProbe)
	}
	Ok(name)
}

valid_byte = |b| (b >= '0' and b <= '9') or (b >= 'A' and b <= 'Z') or (b >= 'a' and b <= 'z') or "-_.".to_utf8().contains(b)

still = "stream|codec_name=png|codec_type=video|width=10|height=5|disposition:attached_pic=0\n"

sound = "stream|codec_name=flac|codec_type=audio|sample_rate=8000|channels=1\n"

cover = "stream|codec_type=video|disposition:attached_pic=1|codec_name=mjpeg|width=9|height=9\n"

expect Probe.parse(still.concat("format|format_name=png_pipe\n")) == Ok({ ..empty, kind: Image, width: 10, height: 5, video_codec: "png" })
expect Probe.parse(cover.concat(sound).concat("format|format_name=flac\n")) == Ok({ ..empty, kind: Audio, channels: 1, sample_rate: 8000, audio_codec: "flac" })
expect Probe.parse(cover.concat(still).concat(sound).concat("format|format_name=matroska,webm\n")).map_ok(|info| (info.kind, info.width, info.channels)) == Ok((Video, 10, 1))
expect Probe.parse(cover) == Err(NoMedia)
expect Probe.parse("stream|codec_type=video|width=0|height=7\nformat|format_name=png_pipe") == Err(InvalidProbe)
expect Probe.parse("stream|codec_type=audio|codec_name=x\"|channels=1|sample_rate=10\nformat|format_name=wav") == Err(InvalidProbe)
