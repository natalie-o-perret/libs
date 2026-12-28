#!/usr/bin/env python3
"""Run the same byte-level media and archive checks against any language CLI.

Usage: python3 tools/check_media.py COMMAND [ARG ...]
Requires Python 3, ffmpeg, zstd, bsdtar and the built libs-archive on PATH.
All inputs and reference outputs are generated locally.
"""
import bz2
import gzip
import io
import json
import lzma
from pathlib import Path
import struct
import subprocess
import sys
import tarfile
import tempfile
import time
import wave
import zipfile


def tool(*command, data=b""):
    return subprocess.run(command, input=data, stdout=subprocess.PIPE,
                          timeout=30, check=True).stdout


def ffmpeg(*args, data=b""):
    return tool("ffmpeg", "-v", "error", "-nostdin", "-threads", "1",
                *args, data=data)


class CLI:
    def __init__(self, command):
        self.command = command
        self.count = 0

    def check(self, *args, expected=None):
        """None requires an ordinary error exit and no partial stdout."""
        self.count += 1
        p = subprocess.run([*self.command, *args], input=b"", capture_output=True,
                           timeout=75)
        name = " ".join(map(str, args))
        if p.returncode < 0 or (p.returncode == 0) != (expected is not None):
            raise AssertionError(f"{name}: exit {p.returncode}, stderr {p.stderr[-500:]!r}")
        if isinstance(expected, dict):
            actual = json.loads(p.stdout)
            if actual != expected:
                raise AssertionError(f"{name}: got {actual}, expected {expected}")
            return
        wanted = b"" if expected is None else expected
        if p.stdout != wanted:
            raise AssertionError(f"{name}: got {len(p.stdout)} bytes {p.stdout[:40]!r}, "
                                 f"expected {len(wanted)} bytes {wanted[:40]!r}")


WIDTH, HEIGHT, RATE = 32, 18, 44100


def media(cli, root):
    # Identifiable RGB rows and isolated stereo impulses, including one past
    # the one-second audio cutoff. Lossless formats must match source bytes.
    rgb = bytes((37 * i + 13) % 256 for i in range(WIDTH * HEIGHT * 3))
    pcm = bytearray(4 * (RATE + RATE // 4))
    for i in (0, 37, RATE - 1, RATE + 7):
        struct.pack_into("<hh", pcm, i * 4, 1234, -7890)
    wav = root / "source.wav"
    with wave.open(str(wav), "wb") as w:
        w.setparams((2, 2, RATE, 0, "NONE", "not compressed"))
        w.writeframes(pcm)

    def verify(path, kind, video="", audio="", *, exact_rgb=False, source_pcm=None):
        cli.check("info", path, expected={
            "kind": kind, "video_codec": video, "audio_codec": audio,
            "width": WIDTH if video else 0, "height": HEIGHT if video else 0,
            "sample_rate": RATE if audio else 0, "channels": 2 if audio else 0,
        })
        if video:
            frame = rgb if exact_rgb else ffmpeg(
                "-noautorotate", "-i", path, "-map", "0:V:0", "-frames:v", "1",
                "-pix_fmt", "rgb24", "-threads", "1", "-f", "rawvideo", "pipe:1")
            cli.check("frame", path, expected=frame)
        if audio:
            samples = source_pcm if source_pcm is not None else ffmpeg(
                "-i", path, "-map", "0:a:0", "-t", "1", "-f", "s16le", "pipe:1")
            cli.check("audio", path, expected=samples)

    raw = ("-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{WIDTH}x{HEIGHT}",
           "-framerate", "2", "-i", "pipe:0")
    png = root / "image.png"
    for extension, codec in (("png", "png"), ("jpg", "mjpeg"), ("webp", "webp")):
        path = png.with_suffix("." + extension)
        ffmpeg(*raw, "-frames:v", "1", "-threads", "1", path, data=rgb)
        verify(path, "image", codec, exact_rgb=extension == "png")

    verify(wav, "audio", audio="pcm_s16le", source_pcm=pcm[:4 * RATE])
    flac = root / "short.flac"
    ffmpeg("-i", wav, "-af", "atrim=end_sample=997", flac)
    verify(flac, "audio", audio="flac", source_pcm=pcm[:4 * 997])
    ogg = root / "source.ogg"
    ffmpeg("-i", wav, "-c:a", "libvorbis", ogg)
    verify(ogg, "audio", audio="vorbis")
    mp3 = root / "cover.mp3"
    ffmpeg("-i", wav, "-i", png, "-map", "0:a", "-map", "1:v", "-c:a", "libmp3lame",
           "-c:v", "copy", "-disposition:v", "attached_pic", mp3)
    verify(mp3, "audio", audio="mp3")

    # The first audio stream precedes the video. A different audio stream is
    # flagged as default so implicit stream selection cannot pass by accident.
    mkv = root / "-l'été & [démo] $1.mkv"
    frames = rgb + rgb[::-1]
    ffmpeg(*raw, "-i", wav, "-map", "1:a", "-map", "0:v", "-map", "1:a",
           "-c:v", "ffv1", "-pix_fmt", "bgr0", "-threads", "1", "-c:a", "pcm_s16le",
           "-ac:a:1", "1", "-ar:a:1", "8000", "-disposition:a:0", "0",
           "-disposition:a:1", "default", mkv, data=frames)
    verify(mkv, "video", "ffv1", "pcm_s16le", exact_rgb=True, source_pcm=pcm[:4 * RATE])
    mp4 = root / "clip.mp4"
    ffmpeg(*raw, "-i", wav, "-c:v", "libx264", "-pix_fmt", "yuv420p",
           "-threads", "1", "-c:a", "aac", mp4, data=frames)
    verify(mp4, "video", "h264", "aac")
    # Rotation metadata changes presentation, never the promised coded frame.
    # FFmpeg 5 sets the display matrix through output metadata instead.
    mov = root / "rotated.mov"
    if b"-display_rotation" in ffmpeg("-h", "full"):
        ffmpeg("-display_rotation:v:0", "90", "-i", mp4, "-an", "-c:v", "copy", mov)
    else:
        ffmpeg("-i", mp4, "-an", "-c:v", "copy", "-metadata:s:v:0", "rotate=90", mov)
    verify(mov, "video", "h264")
    for extension, codec, encoder in (("webm", "vp9", "libvpx-vp9"), ("avi", "mpeg4", "mpeg4")):
        path = mp4.with_suffix("." + extension)
        ffmpeg(*raw, "-c:v", encoder, "-threads", "1", path, data=frames)
        verify(path, "video", codec)

    cli.check("audio", png)
    cli.check("frame", mp3)
    broken = root / "broken.png"
    broken.write_bytes(png.read_bytes()[:32])
    cli.check("frame", broken)
    playlist = root / "list.ffconcat"
    playlist.write_text("ffconcat version 1.0\nfile source.wav\n", encoding="ascii")
    cli.check("info", playlist)
    cli.check("info", root)
    cli.check("info", "/dev/null")
    cli.check("info", root / "missing.mp4")
    cli.check("info", "https://example.invalid/clip.mp4")


def archives(cli, root):
    payload = bytes(range(256)) * 300
    name = "été/données '1'.bin"
    archive = root / "-dossier & [α].zip"
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("été/", b"")
        z.writestr("empty", b"")
        z.writestr(name, payload)
    cli.check("entries", archive, expected=f"0\tempty\n{len(payload)}\t{name}\n".encode())
    cli.check("read", archive, "0", expected=b"")
    cli.check("read", archive, "1", expected=payload)
    for index in ("+0", "-1", "2"):
        cli.check("read", archive, index)
    cli.check("entries", root)

    # Repeated names are distinct ordinals. Reading the first member must
    # still validate all subsequent headers and data before returning bytes.
    tar = root / "members.tar"
    with tarfile.open(tar, "w") as t:
        for data in (b"first", payload):
            entry = tarfile.TarInfo("item")
            entry.size = len(data)
            t.addfile(entry, io.BytesIO(data))
    cli.check("entries", tar, expected=f"5\titem\n{len(payload)}\titem\n".encode())
    cli.check("read", tar, "1", expected=payload)
    compressed = root / "members.tar.gz"
    compressed.write_bytes(gzip.compress(tar.read_bytes(), mtime=0))
    cli.check("entries", compressed, expected=f"5\titem\n{len(payload)}\titem\n".encode())
    cli.check("read", compressed, "0", expected=b"first")
    broken = root / "broken.tar"
    broken.write_bytes(tar.read_bytes()[:2048])
    cli.check("read", broken, "0")
    cli.check("entries", broken)

    member = root / "item.bin"
    member.write_bytes(payload)
    seven = root / "members.7z"
    tool("bsdtar", "-cf", seven, "--format=7zip", "-C", root, member.name)
    cli.check("entries", seven, expected=f"{len(payload)}\titem.bin\n".encode())
    cli.check("read", seven, "0", expected=payload)
    cli.check("entries", member)
    for ext, data in (("gz", gzip.compress(payload, mtime=0)), ("bz2", bz2.compress(payload)),
                      ("xz", lzma.compress(payload)), ("zst", tool("zstd", "-qc", data=payload))):
        path = root / f"payload.{ext}"
        path.write_bytes(data)
        cli.check("entries", path, expected=f"{len(payload)}\tdata\n".encode())
        cli.check("read", path, "0", expected=payload)

    unsafe = root / "unsafe.zip"
    with zipfile.ZipFile(unsafe, "w") as z:
        z.writestr("valid", b"first")
        z.writestr("../outside", b"invalid")
    cli.check("entries", unsafe)
    cli.check("read", unsafe, "0")
    corrupt = root / "bad-crc.zip"
    with zipfile.ZipFile(corrupt, "w", zipfile.ZIP_STORED) as z:
        z.writestr("valid", b"first")
        z.writestr("corrupt", b"original")
    corrupt.write_bytes(corrupt.read_bytes().replace(b"original", b"modified"))
    cli.check("read", corrupt, "0")
    link = root / "link.tar"
    with tarfile.open(link, "w") as t:
        entry = tarfile.TarInfo("link")
        entry.type = tarfile.SYMTYPE
        entry.linkname = "item.bin"
        t.addfile(entry)
    cli.check("entries", link)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit("Usage: python3 tools/check_media.py COMMAND [ARG ...]")
    started = time.monotonic()
    runner = CLI(sys.argv[1:])
    with tempfile.TemporaryDirectory(prefix="media-") as directory:
        for group in (media, archives):
            group(runner, Path(directory).resolve())
            print(f"PASS {group.__name__}", flush=True)
    print(f"Passed {runner.count} checks in {time.monotonic() - started:.1f}s")
