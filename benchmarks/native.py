"""Measure runtime-input operations in compiled drivers against Python APIs."""
import subprocess
import sys
import time

from reference import cases


def run(program, workloads, selected):
    failures = []
    for key, (title, alt, source, reference) in sorted(workloads.items()):
        if selected and str(key) not in selected and f"{key:02}" not in selected:
            continue

        def compiled(n):
            proc = subprocess.run([program, f"{key:02}", source, str(n)], capture_output=True, timeout=60)
            if proc.returncode:
                raise RuntimeError(proc.stderr[-200:] or proc.returncode)
            ns, result = proc.stdout.split(b"\n", 1)
            return int(ns), result

        def python(n):
            total = 0
            start = time.perf_counter_ns()
            for _ in range(n):
                result = reference(source)
                total += len(result)
            ns = time.perf_counter_ns() - start
            if total != n * len(result):
                raise ValueError("unstable output")
            return ns, result.encode()

        try:
            expected = reference(source).encode()
            if expected == b"ERROR":
                raise ValueError("invalid oracle")
            def measure(fn, n):
                ns, result = fn(n)
                if expected != result or not ns:
                    raise ValueError(f"{result[:100]!r} differs from {expected[:100]!r} or zero timer")
                return ns/n

            # Calibrate each side separately. Native process launch is outside the timer.
            rounds = [max(5, min(200000, int(4_000_000/measure(f, 16)))) for f in (compiled, python)]
            samples = [[], []]
            for i in range(7):
                for j in (i % 2, 1-i % 2):
                    samples[j].append(measure((compiled, python)[j], rounds[j]))
            print(f"{key:02}", title, alt, *(",".join(f"{n:.3f}" for n in group) for group in samples),
                  sep="\t", flush=True)
        except Exception as exc:
            print(key, str(exc), file=sys.stderr)
            failures.append(key)
    if failures:
        sys.exit(f"Unmatched outputs: {failures}")


if __name__ == "__main__":
    lang, program, *selected = sys.argv[1:]
    workloads = cases()
    if lang == "blood":
        from blood_ref import blood_cases
        workloads = blood_cases(workloads)
    run(program, workloads, selected)
