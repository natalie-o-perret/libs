"""Paired, alternately ordered wall-clock observations with checked outputs."""
import time


def compare(key, title, name, local, other, expected):
    samples = [[], []]
    for i in range(8):
        for j in (i % 2, 1 - i % 2):
            start = time.perf_counter_ns()
            value = (local, other)[j]()
            elapsed = time.perf_counter_ns() - start
            if value != expected:
                raise ValueError(f"{title} side {j}: {str(value)[:80]} != {str(expected)[:80]}")
            if i:
                samples[j].append(elapsed)
    print(f"{key:02}", title, name, *(",".join(map(str, group)) for group in samples),
          sep="\t", flush=True)
