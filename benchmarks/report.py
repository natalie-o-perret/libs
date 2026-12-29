"""Generate checked comparison tables from the inventory and the raw observations."""
import argparse
import math
from pathlib import Path
import re
from statistics import median
from typing import NamedTuple

HERE = Path(__file__).resolve().parent
RESULTS = HERE / "results"
LANGUAGES = ("blood", "clojure", "gleam", "go", "roc")


class Observation(NamedTuple):
    task: str
    alternative: str
    local: float
    other: float
    overlap: bool


def inventory(language):
    rows = {}
    package = None
    page = HERE.parent / "docs" / "ecosystem" / (language + ".md")
    for line in page.read_text().splitlines():
        if line.startswith("## ["):
            package = line.split("[", 1)[1].split("]", 1)[0]
        if line.startswith("| ") and not line.startswith(("| Component |", "| ---")):
            component = re.split(r"(?<!\\)\|", line, 2)[1].strip()
            if not package or not component:
                raise ValueError(f"{page}: malformed row {line}")
            rows[f"{len(rows) + 1:02}"] = (package, component)
    if not rows:
        raise ValueError(f"{page}: no components")
    return rows


def read(path, expected=None):
    rows = {}
    for number, line in enumerate(path.read_text().splitlines(), 1):
        try:
            key, task, alternative, a, b = line.split("\t")
            left, right = ([float(value) for value in column.split(",")] for column in (a, b))
            if not key or key in rows or not task.strip() or not alternative.strip():
                raise ValueError("duplicate or empty field")
            if len(left) != len(right) or len(left) < 7:
                raise ValueError("expected at least seven paired samples")
            if not all(math.isfinite(x) and x > 0 for x in left + right):
                raise ValueError("expected positive, finite times")
            overlap = min(left) <= max(right) and min(right) <= max(left)
            rows[key] = Observation(task, alternative, median(left), median(right), overlap)
        except ValueError as exc:
            raise ValueError(f"{path}:{number}: {exc}") from exc
    if not rows:
        raise ValueError(f"{path}: empty")
    if expected is not None and rows.keys() != expected.keys():
        raise ValueError(f"{path}: missing or extra IDs {sorted(rows.keys() ^ expected.keys())}")
    return rows


def duration(ns):
    for scale, unit in [(1e9, "s"), (1e6, "ms"), (1e3, "µs")]:
        if ns >= scale:
            return f"{ns / scale:.3f} {unit}"
    return f"{ns:.1f} ns"


def matched(path, expected):
    fresh = read(path, expected)
    for key, sample in fresh.items():
        if sample[:2] != expected[key][:2]:
            raise ValueError(f"{path} {key}: workload or alternative changed")
    return fresh


def render(lang, fresh=None):
    components = inventory(lang)
    rows = read(RESULTS / f"{lang}.tsv", components) if fresh is None else fresh
    repeat = matched(HERE / "repeat" / f"{lang}.tsv", rows) if fresh is None else None
    title = lang.capitalize()
    groups = []
    package = None
    for key, (folder, component) in components.items():
        if package != folder:
            package = folder
            anchor = folder.replace("/", "")
            section = folder if fresh is not None else f"[{folder}](../../docs/ecosystem/{lang}.md#{anchor})"
            groups.extend(["", f"## {section}", "",
                           "| ID | Component | Measured operation | Alternative | libs | Alternative time | Ratio | Ranges overlap |" + (" Repeat ratio |" if repeat else ""),
                           "| --- | --- | --- | --- | ---: | ---: | ---: | --- |" + (" ---: |" if repeat else "")])
        task, alt, left, right, overlap = rows[key]
        task, alt = (x.replace("|", r"\|") for x in (task, alt))
        groups.append(f"| {key} | {component} | {task} | {alt} | {duration(left)} | {duration(right)} | {left/right:.3g}× | {'yes' if overlap else 'no'} |")
        if repeat:
            second = repeat[key]
            groups[-1] += f" {second.local/second.other:.3g}× |"
    lower = sum(r.local < r.other for r in rows.values())
    higher = sum(r.local > r.other for r in rows.values())
    same = len(rows) - lower - higher
    intro = [
        f"# {title} measurements", "",
        f"[Method and limits](../README.md) · [Raw samples]({lang}.tsv) · [Inventory](../../docs/ecosystem/{lang}.md)", "",
        "Each ratio divides the libs median by the alternative median for this operation. "
        "Above 1 means libs took longer. For operations labelled `CLI` both times include process launch. "
        "Overlap compares the minimum-to-maximum sample ranges. It is descriptive and carries no significance test.", "",
        f"Of {len(rows)} medians, {lower} were lower, {higher} higher and {same} equal. "
        "These counts give every fixture one vote irrespective of cost or frequency.",
    ]
    if fresh is not None:
        intro[2] = "Fresh measurement from the supplied TSV."
    counts = (len(rows), lower, higher, same, sum(r.overlap for r in rows.values()))
    if repeat:
        lower_twice = sum(r.local < r.other and repeat[k].local < repeat[k].other for k, r in rows.items())
        higher_twice = sum(r.local > r.other and repeat[k].local > repeat[k].other for k, r in rows.items())
        counts += (lower_twice, higher_twice)
        intro.extend(["", f"The [second run](../repeat/{lang}.tsv) rebuilt the suite and repeated all fixtures. "
                      f"On both runs, {lower_twice} medians were lower and {higher_twice} were higher. "
                      "Only the last column uses the second run."])
    return "\n".join(intro + groups) + "\n", counts


def changes():
    lines = ["# Effects of the code changes", "",
             "Times are libs medians per operation. The baseline runs the same operations on "
             "[the original sources](https://github.com/natalie-o-perret/libs/commit/6bed53d11aa6cb8d01f25a4e215797e8a65e3753). "
             "Below 1 means less time after the change. Go 25 and 28 use the original APIs for the baseline and opt into new APIs afterwards. These runs were collected separately on a shared host. "
             "Use the linked samples to check variation. Small shifts and network timings can change direction.", "",
             "See [reproduction instructions](README.md) and the language reports for comparisons against alternatives."]
    for lang in LANGUAGES:
        folder = lang + ("/samples" if lang == "clojure" else "")
        before_path = folder + "/before.tsv"
        after_path = folder + "/after.tsv" if lang == "clojure" else f"results/{lang}.tsv"
        before, after = read(HERE / before_path), read(HERE / after_path)
        lines.extend(["", f"## {lang.capitalize()}", "",
                      f"[Before]({before_path}) · [After]({after_path}) · [Alternatives](results/{lang}.md)", "",
                      "| ID | Measured operation | Before | After | After / before |",
                      "| --- | --- | ---: | ---: | ---: |"])
        for key, (task, alt, old, _, _) in sorted(before.items()):
            if key not in after or after[key][:2] != (task, alt):
                raise ValueError(f"{lang} {key}: unmatched baseline")
            new = after[key][2]
            lines.append(f"| {key} | {task} | {duration(old)} | {duration(new)} | {new/old:.3g}× |")
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="fail on drift without rewriting files")
    mode.add_argument("--validate", nargs=2, metavar=("LANGUAGE", "TSV"), help="validate a fresh run against the checked-in cases")
    parser.add_argument("--markdown", action="store_true", help="print the validated run as a Markdown report")
    args = parser.parse_args()
    if args.markdown and not args.validate:
        parser.error("--markdown requires --validate LANGUAGE TSV")
    if args.validate:
        lang, path = args.validate
        if lang not in LANGUAGES:
            parser.error(f"unexpected language {lang}")
        expected = read(RESULTS / f"{lang}.tsv", inventory(lang))
        fresh = matched(Path(path), expected)
        print(render(lang, fresh)[0] if args.markdown else f"{lang}: verified {len(expected)} cases")
        return
    pages = {}
    table = ["| Language | Cases | Lower libs median | Higher libs median | Equal | Overlapping ranges | Lower both times | Higher both times | Samples |",
             "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |"]
    for lang in LANGUAGES:
        pages[RESULTS / f"{lang}.md"], counts = render(lang)
        print(lang, "total, lower, higher, equal, overlapping, lower twice, higher twice", *counts)
        values = " | ".join(map(str, counts))
        table.append(f"| [{lang.capitalize()}](results/{lang}.md) | {values} | [First](results/{lang}.tsv) · [Repeat](repeat/{lang}.tsv) |")
    index = HERE / "README.md"
    start, end = "<!-- start counts -->", "<!-- end counts -->"
    before, remaining = index.read_text().split(start)
    _, after = remaining.split(end)
    pages[index] = before + "\n".join([start, *table, end]) + after
    pages[HERE / "changes.md"] = changes()
    for path, data in pages.items():
        if args.check:
            if path.read_text() != data:
                raise SystemExit(f"{path} differs. Check case IDs, then run python3 benchmarks/report.py")
        else:
            path.write_text(data)


if __name__ == "__main__":
    main()
