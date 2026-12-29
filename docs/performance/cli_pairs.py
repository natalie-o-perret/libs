"""Diagnostic matched comparisons of the two launch configurations on one host."""
import gzip
import json
import os
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import wave
import zipfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "benchmarks"))
from paired import compare  # noqa: E402
from media import ffmpeg  # noqa: E402


def measure(label, before, after, d):
    before, after = Path(before).resolve(), Path(after).resolve()
    envs = [dict(os.environ, LIBS_PREVIEW=str(int(fast)),
                 PATH=str(folder) + os.pathsep + os.environ["PATH"])
            for folder, fast in ((after, True), (before, False))]

    if label == "goapi-gen":
        def generate(i):
            path = d / f"spec-{i}.json"
            path.unlink(missing_ok=True)
            subprocess.run([(after, before)[i] / label, "-out", path, "."], env=envs[i],
                           cwd=ROOT / "benchmarks/go/fixture", check=True, capture_output=True, timeout=60)
            return path.read_bytes()

        expected = generate(1)
        if "get" not in json.loads(expected)["paths"]["/status"]:
            raise ValueError("unexpected generator output")
        compare(2, "Generate and read one spec", "Original generator", lambda: generate(0),
                lambda: generate(1), expected)
        return

    rgb = bytes(range(256)) * 576
    pcm = struct.pack("<hh", 123, -456) * 44100
    png, mkv, wav, zip_path, gz = (d / n for n in ("a.png", "a.mkv", "a.wav", "a.zip", "a.gz"))
    raw = ("-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "256x192", "-framerate", "2", "-i", "pipe:0")
    ffmpeg(*raw, "-frames:v", "1", "-threads", "1", png, data=rgb)
    ffmpeg(*raw, "-c:v", "ffv1", "-pix_fmt", "bgr0", "-threads", "1", mkv, data=rgb + rgb[::-1])
    with wave.open(str(wav), "wb") as w:
        w.setparams((2, 2, 44100, 0, "NONE", "not compressed"))
        w.writeframes(pcm + pcm[:1024])
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("first", rgb)
    gz.write_bytes(gzip.compress(rgb, mtime=0))

    def launch(i, args):
        def run():
            output = subprocess.run([(after, before)[i] / f"{label}-media", *args], env=envs[i],
                                    input=b"", check=True, capture_output=True, timeout=60).stdout
            if args[0] == "info":
                fields = json.loads(output)
                return fields["video_codec"], fields["width"], fields["height"]
            return output
        return run

    start = {"go": 13, "gleam": 10, "roc": 20, "blood": 15, "clojure": 9}[label]
    cases = [("PNG info", ["info", png], ("png", 256, 192)), ("PNG", ["frame", png], rgb),
             ("WAV", ["audio", wav], pcm), ("FFV1", ["frame", mkv], rgb),
             ("ZIP", ["read", zip_path, "0"], rgb), ("gzip", ["read", gz, "0"], rgb)]
    if label == "blood":
        cases[2], cases[3] = cases[3], cases[2]
    for k, (title, args, expected) in enumerate(cases, start):
        if k == start and label in ("clojure", "blood"):
            continue
        compare(k, title, "Previous configuration", launch(0, args), launch(1, args), expected)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as work:
        measure(*sys.argv[1:], Path(work))
