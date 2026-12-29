"""Fresh CLI process plus argument handling and exit, with no input file."""
from pathlib import Path
import statistics
import subprocess
import sys
import time


def measure(label, command):
    generator = label == "goapi-gen"
    expected = 0 if generator else (2 if label == "blood" else 1)
    marker = b"invalid_arguments" if label == "gleam" else b"usage"
    samples = []
    for _ in range(8):
        start = time.perf_counter_ns()
        result = subprocess.run(command, input=b"", capture_output=True, timeout=30)
        elapsed = time.perf_counter_ns() - start
        if result.returncode != expected or result.stdout or marker not in result.stderr.lower():
            raise ValueError(f"{label} unexpected usage response ({result.returncode})")
        samples.append(elapsed)
    return samples[1:]


if __name__ == "__main__":
    output, label, *command = sys.argv[1:]
    if label == "goapi-gen":
        command.append("-h")
    series = measure(label, command)
    with Path(output).open("a", encoding="ascii") as f:
        print(label, ",".join(map(str, series)), sep="\t", file=f)
    print(f"{label} usage median {statistics.median(series) / 1e6:.2f} ms", file=sys.stderr)
