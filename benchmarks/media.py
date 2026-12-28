"""Time complete local commands including process creation and output capture."""
import gzip
import json
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import wave
import zipfile

from paired import compare


def command(*args, data=b""):
    return subprocess.run(args, input=data, capture_output=True, check=True, timeout=60).stdout


def ffmpeg(*args, data=b""):
    return command("ffmpeg", "-v", "error", "-nostdin", "-threads", "1", *args, data=data)


def run(lang, cli, root):
    ids = {
        "blood": (None, 16, 18, 17, 19, 20),
        "clojure": (None, 10, 11, 12, 13, 14),
        "gleam": (10, 11, 12, 13, 14, 15),
        "go": (13, 14, 15, 16, 17, 18),
        "roc": (20, 21, 22, 23, 24, 25),
    }
    info, image, audio, video, archive, stream = ids[lang]
    rgb = bytes(range(256)) * 576  # 256 x 192 x 3
    png, mkv, wav, zip_path, gz = (root / n for n in ("a.png", "a.mkv", "a.wav", "a.zip", "a.gz"))
    raw = ("-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "256x192", "-framerate", "2", "-i", "pipe:0")
    ffmpeg(*raw, "-frames:v", "1", "-threads", "1", png, data=rgb)
    ffmpeg(*raw, "-c:v", "ffv1", "-pix_fmt", "bgr0", "-threads", "1", mkv, data=rgb + rgb[::-1])
    pcm = struct.pack("<hh", 123, -456) * 44100
    with wave.open(str(wav), "wb") as w:
        w.setparams((2, 2, 44100, 0, "NONE", "not compressed"))
        w.writeframes(pcm + pcm[:1024])
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("first", rgb)
    gz.write_bytes(gzip.compress(rgb, mtime=0))

    if info:
        def local():
            data = json.loads(command(*cli, "info", png))
            return data["video_codec"], data["width"], data["height"]

        def probe():
            data = json.loads(command("ffprobe", "-v", "error", "-of", "json", "-show_entries",
                                      "stream=codec_name,width,height", png))["streams"][0]
            return data["codec_name"], data["width"], data["height"]
        compare(info, "CLI PNG codec and dimensions", "ffprobe", local, probe, ("png", 256, 192))

    for key, path, title in ((image, png, "PNG"), (video, mkv, "FFV1 Matroska")):
        compare(key, f"CLI {title} to 256x192 RGB24", "FFmpeg",
                lambda: command(*cli, "frame", path),
                lambda: ffmpeg("-noautorotate", "-i", path, "-map", "0:V:0", "-frames:v", "1",
                               "-pix_fmt", "rgb24", "-threads", "1", "-f", "rawvideo", "pipe:1"), rgb)
    compare(audio, "CLI one second stereo WAV to PCM16", "FFmpeg",
            lambda: command(*cli, "audio", wav),
            lambda: ffmpeg("-i", wav, "-map", "0:a:0", "-t", "1", "-f", "s16le", "pipe:1"), pcm)
    compare(archive, "CLI read only ZIP member (144 KiB)", "bsdtar",
            lambda: command(*cli, "read", zip_path, "0"), lambda: command("bsdtar", "-xOf", zip_path, "first"), rgb)
    compare(stream, "CLI decompress gzip (144 KiB)", "gzip -dc",
            lambda: command(*cli, "read", gz, "0"), lambda: command("gzip", "-dc", gz), rgb)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as d:
        run(sys.argv[1], sys.argv[2:], Path(d))
