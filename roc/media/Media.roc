## A local media source with validated stream metadata. No file descriptor is retained.
import pf.OsStr
import pf.Path
import LocalFile
import Probe

Media :: { source : OsStr, metadata : Probe.Info }.{
	Info : Probe.Info

	## Probe the first non-cover video stream and the first audio stream.
	open! : Path => Try(Media, _)
	open! = |path| {
		source = LocalFile.resolve!(path)?
		args = options.concat([
			"-of",
			"compact=nk=0:p=1",
			"-show_entries",
			"stream=codec_name,codec_type,width,height,sample_rate,channels:stream_disposition=attached_pic:format=format_name",
			"-i",
			source,
		])
		bytes = LocalFile.run!("ffprobe", args, 1_048_576)?
		text = Str.from_utf8(bytes) ? |_| InvalidProbe
		Ok(Media.{ source, metadata: Probe.parse(text)? })
	}

	## Empty success means this stream needs the normal FFmpeg filters.
	preview! : Str, Path => Try(List(U8), _)
	preview! = |operation, path| {
		source = LocalFile.resolve!(path)?
		cap = if (operation == "info") 1_048_576 else limit
		LocalFile.run!("libs-preview", [OsStr.from_str(operation), source], cap)
	}

	info : Media -> Info
	info = |media| media.metadata

	## Return the first frame in row-major RGB24, without autorotation.
	frame! : Media => Try(List(U8), _)
	frame! = |media| {
		details = media.metadata
		if details.video_codec == "" {
			return Err(NoVideo)
		}
		if details.width > limit // 3 // details.height {
			return Err(FrameTooLarge)
		}
		args = decoder(media.source).concat(["-map", "0:V:0", "-frames:v", "1", "-pix_fmt", "rgb24", "-f", "rawvideo", "-threads", "1", "pipe:1"])
		size = details.width * details.height * 3
		bytes = LocalFile.run!("ffmpeg", args, size)?
		if bytes.len() != size {
			return Err(IncompleteFrame)
		}
		Ok(bytes)
	}

	## Interleaved signed 16-bit little-endian PCM at the original rate, up to one second.
	audio! : Media => Try(List(U8), _)
	audio! = |media| {
		details = media.metadata
		if details.audio_codec == "" {
			return Err(NoAudio)
		}
		stride = details.channels * 2
		if details.sample_rate > limit // stride {
			return Err(AudioTooLarge)
		}
		args = decoder(media.source).concat(["-map", "0:a:0", "-t", "1", "-c:a", "pcm_s16le", "-f", "s16le", "pipe:1"])
		bytes = LocalFile.run!("ffmpeg", args, details.sample_rate * stride)?
		if bytes.is_empty() or bytes.len() % stride != 0 {
			return Err(IncompleteAudio)
		}
		Ok(bytes)
	}
}

limit : U64
limit = 134_217_728

options : List(OsStr)
options = [
	"-v",
	"error",
	"-threads",
	"1",
	"-protocol_whitelist",
	"file",
	"-format_whitelist",
	"png_pipe,jpeg_pipe,webp_pipe,wav,flac,mp3,ogg,mov,matroska,webm,avi",
]

decoder : OsStr -> List(OsStr)
decoder = |source| options.concat(["-nostdin", "-xerror", "-noautorotate", "-i", source])
