"""Recheck Roc in-memory changes on one CPU using two optimised drivers."""
from pathlib import Path
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "benchmarks"))
from reference import cases  # noqa: E402


def measure(binary, key, source, expected, count):
    run = subprocess.run([binary, key, source, str(count)], capture_output=True, timeout=60, check=True)
    ns, result = run.stdout.split(b"\n", 1)
    if result != expected or int(ns) <= 0:
        raise ValueError(f"{key} invalid result or timer")
    return int(ns) / count


def main(before, after):
    workloads = cases()
    for number in (12, 19, 39, 57, 60, 61):
        key = f"{number:02}"
        task, _, source, fn = workloads[number]
        expected = fn(source).encode()
        drivers = (after, before)
        times = [[], []]
        for i in range(22):
            for j in (i % 2, 1 - i % 2):
                elapsed = measure(drivers[j], key, source, expected, 12000)
                if i >= 2:
                    times[j].append(elapsed)
        print(key, task, "Original Roc", *(",".join(f"{n:.3f}" for n in group) for group in times),
              sep="\t", flush=True)


if __name__ == "__main__":
    main(*sys.argv[1:])
