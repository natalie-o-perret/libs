"""Rebuild and check the follow-up from the checked timings, without network access."""
import argparse
from collections import Counter
import math
from pathlib import Path
from statistics import median
import sys

HERE = Path(__file__).resolve().parent
BENCH = HERE.parents[1] / "benchmarks"
sys.path.insert(0, str(BENCH))
import report  # noqa: E402

LANGS = report.LANGUAGES
LISTENERS = {("blood", "47"), ("roc", "48")}


def outcome(ratios):
    if max(ratios) < 1:
        return "Lower"
    if min(ratios) > 1:
        return "Higher"
    return "Mixed"


def ratio(row):
    return row.local / row.other


def series(rows):
    return [ratio(row) for row in rows]


def render(numbers):
    return " / ".join(f"{n:.3f}" for n in numbers)


def row(*values):
    return "| " + " | ".join(str(v).replace("|", r"\|") for v in values) + " |"


def table(*cols):
    return [row(*cols), row(*(["---"] * len(cols)))]


def read_passes(folder, lang, reference, n):
    return [report.matched(folder / f"{lang}-{i}.tsv", reference) for i in range(1, n + 1)]


def parse_pairs(path):
    # report.matched has already checked the complete data and labels.
    for line in path.read_text().splitlines():
        key, _, _, left, right = line.split("\t")
        a, b = ([float(v) for v in col.split(",")] for col in (left, right))
        yield key, list(zip(a, b, strict=True))


def final_paths():
    return [(HERE / name, i) for name in ("final", "rerun") for i in (1, 2, 3)]


def usage(lang):
    values = {lang: []}
    if lang == "go":
        values["goapi-gen"] = []
    for folder, i in final_paths():
        path = folder / f"{lang}-{i}-usage.tsv"
        seen = set()
        for line in path.read_text().splitlines():
            label, csv = line.split("\t")
            numbers = [float(t) for t in csv.split(",")]
            if label in seen or len(numbers) != 7 or not all(0 < n and math.isfinite(n) for n in numbers):
                raise ValueError(f"{path} invalid startup samples")
            seen.add(label)
            values[label].append(median(numbers))
        if seen != values.keys():
            raise ValueError(f"{path} incomplete usage probes")
    return values


def load():
    data, samples, affinity, probes = {}, {}, {}, {}
    for lang in LANGS:
        baseline = report.read(report.RESULTS / f"{lang}.tsv", report.inventory(lang))
        repeat = report.matched(BENCH / "repeat" / f"{lang}.tsv", baseline)
        # Both live runs cover the entire inventory. The 291-case study
        # only includes workloads measured in its first archived pass.
        archived = report.read(HERE / "first" / f"{lang}-1.tsv")
        baseline = {key: baseline[key] for key in archived}
        previous = read_passes(HERE / "first", lang, baseline, 3)
        latest = [report.matched(folder / f"{lang}-{i}.tsv", baseline) for folder, i in final_paths()]
        for key in baseline:
            index = lang, key
            data[index] = ([baseline[key], repeat[key]], [r[key] for r in previous], [r[key] for r in latest])
            samples[index] = []
        for folder, i in final_paths():
            for key, pairs in parse_pairs(folder / f"{lang}-{i}.tsv"):
                samples[lang, key].append(pairs)
        subset = {k: v for k, v in baseline.items() if outcome([ratio(v), ratio(repeat[k])]) == "Mixed"
                  and (lang, k) not in LISTENERS}
        if subset:
            runs = read_passes(HERE / "affinity", lang, subset, 4)
            for k in subset:
                affinity[lang, k] = [ratio(r[k]) for r in runs]
        probes.update(usage(lang))
    original = Counter(outcome(series(obs[0])) for obs in data.values())
    if len(affinity) != 27 or original != {"Lower": 128, "Higher": 134, "Mixed": 29}:
        raise ValueError("unexpected comparison coverage")
    for folder in ("first", "final", "rerun"):
        hosts = [(HERE / folder / f"{lang}-host.txt").read_text().splitlines() for lang in LANGS]
        if len({h[0] for h in hosts}) != 1 or any(not h[0].startswith("Revision ") or
                not any(line.startswith("Model name:") for line in h) for h in hosts):
            raise ValueError(f"{folder} has incomplete or inconsistent host records")
    return data, samples, affinity, probes


def name(index):
    lang, key = index
    return f"{lang.capitalize()} {key}"


def changes(data):
    lines = ["# All comparisons by original outcome", "",
             "Times are in ns per operation. The two time columns are the medians of the six latest "
             "run medians. Each ratio is computed within its own run and rounded for display. "
             "Lower is faster for libs. Mixed includes ties.", ""]
    for group in ("Higher", "Mixed", "Lower"):
        lines += [f"## {group} in the original comparison", ""]
        lines += table("ID", "Workload", "Reference", "Original ratios", "PR 16 ratios", "Latest ratios",
                       "libs ns", "Reference ns", "Latest")
        for idx, (old, first, final) in sorted(data.items()):
            if outcome(series(old)) != group:
                continue
            lines.append(row(name(idx), old[0].task, old[0].alternative, render(series(old)), render(series(first)),
                             render(series(final)), f"{median(o.local for o in final):,.2f}",
                             f"{median(o.other for o in final):,.2f}", outcome(series(final))))
        lines.append("")
    return lines


def variation(data, samples, affinity):
    lines = ["# The 29 comparisons that changed direction", "",
             "These are exactly the rows whose first two medians fell on opposite sides of the reference. "
             "A ratio above 1 means libs took longer. The six latest observations come from fresh suite "
             "processes on two runners per language. The two original runs are in [all comparisons](cases.md).", "",
             "## Within-run checks", "",
             "Count individual pairs with lower libs time. For each run, split pairs by which implementation "
             "went first and take the median paired ratio in each half. The two order columns below are "
             "medians across those runs. A reversal can arise by chance with three or four pairs per half. "
             "The spread is the median absolute deviation of all paired ratios divided by their median. "
             "The overlap count uses the untrimmed time ranges in each of the six runs.", ""]
    lines += table("ID", "Task", "Latest ratios", "Outcome", "Lower pairs", "libs first", "Reference first",
                   "Spread", "Overlap")
    cross = close = 0
    for idx, (old, _, final) in sorted(data.items()):
        if outcome(series(old)) != "Mixed":
            continue
        runs = samples[idx]
        paired = [a / b for pairs in runs for a, b in pairs]
        # Native harness starts with libs. Gleam and paired.py start with the reference.
        local_first = idx[0] in ("go", "clojure", "roc") and idx not in LISTENERS
        halves = [median(median(a / b for a, b in pairs[j::2]) for pairs in runs)
                  for j in (0, 1)]
        if not local_first:
            halves.reverse()
        centre = median(paired)
        spread = median(abs(x - centre) for x in paired) / centre
        cross += min(halves) < 1 < max(halves)
        close += abs(median(series(final)) - 1) <= 0.05
        lines.append(row(name(idx), old[0].task, render(series(final)), outcome(series(final)),
                         f"{sum(x < 1 for x in paired)}/{len(paired)}", *(f"{v:.3f}" for v in halves),
                         f"{100 * spread:.1f}%", f"{sum(r.overlap for r in final)}/6"))
    lines += ["", f"Order groups fall on opposite sides of 1 in {cross} cases. The median of the six "
              f"latest ratios is within 5% of 1 in {close} cases. The 5% band describes effect size only. "
              "Neither count establishes a cause or statistical significance.", "",
              "## CPU affinity experiment", "",
              "During PR 16, four local runs used the normal CPU mask (A), two logical CPUs (B), "
              "the same two CPUs again (B) and the original mask (A). The mask applied to both sides. "
              "The table gives all four ratios. The final column compares the two medians to check "
              "sensitivity to scheduling. Concurrent work, JIT compilation and CPU frequency were "
              "uncontrolled. These diagnostics are separate from the CI score.", ""]
    lines += table("ID", "A1", "B1", "B2", "A2", "Median B vs A")
    for idx, ratios in sorted(affinity.items()):
        a, b, c, d = ratios
        delta = median([b, c]) / median([a, d]) - 1
        lines.append(row(name(idx), *(f"{v:.3f}" for v in ratios), f"{delta:+.1%}"))
    lines += ["", "The experiment used a shared Linux x86-64 AMD EPYC 9V74 host, CPU masks 0-8 and 2,3. "
              "Reproduce on the PR 16 tree with the [suite dependencies](../../benchmarks/README.md), "
              "GOMAXPROCS=4, two BEAM schedulers and the same pinned Roc platform. Run "
              "`bash docs/performance/affinity.sh /tmp/affinity 2,3` using this revision of the script. "
              "Choose two CPUs from the allowed mask. The separate Blood FTP and Roc TLS listeners "
              "were measured in the full CI runs only.", "",
              "The Go YAML, TOML and XML paths share parsers with their references. Near-ties can "
              "expose small differences in dispatch and allocation. The FTP, SSH and HTTP tests "
              "also include socket scheduling. Clojure H2 and the file publishing cases add database "
              "or filesystem work. Separating these groups avoids treating a listener fluctuation "
              "as a parser change. No measurements were discarded based on direction.", ""]
    return lines


def matched_launches(data):
    lines = ["## Same-host launch comparison", "",
             "These are extra measurements against the previous configuration on one Linux x86-64 "
             "AMD EPYC 9V74 host. They do not enter the alternative comparison. Each row has seven "
             "alternating pairs after a warm-up in each of three runs. Both sides start fresh processes and validate the "
             "output. Lower pairs count how often the new configuration was quicker.", ""]
    lines += table("ID", "Task", "Previous ms", "Current ms", "Ratios", "Lower pairs", "Outcome")
    seen = set()
    outcomes = Counter()
    for label in ("goapi-gen", *LANGS):
        paths = [HERE / "pairs" / f"{label}-{k}.tsv" for k in (1, 2, 3)]
        first = report.read(paths[0])
        runs = [first, *(report.matched(path, first) for path in paths[1:])]
        pairs = [dict(parse_pairs(path)) for path in paths]
        lang = "go" if label == "goapi-gen" else label
        for key in first:
            idx = lang, key
            if idx in seen or any(len(p[key]) != 7 for p in pairs):
                raise ValueError(f"{label} duplicate or wrong sample count")
            seen.add(idx)
            observations = [r[key] for r in runs]
            ratios = series(observations)
            outcomes[outcome(ratios)] += 1
            wins = sum(x < y for p in pairs for x, y in p[key])
            lines.append(row(name(idx), first[key].task, f"{median(o.other for o in observations)/1e6:.3f}",
                             f"{median(o.local for o in observations)/1e6:.3f}", render(ratios),
                             f"{wins}/21", outcome(ratios)))
    lines += ["", f"Across the 29 CLI workloads, {outcomes['Lower']} had a lower median on all three "
              f"runs, {outcomes['Higher']} had a higher one on all three and {outcomes['Mixed']} were mixed. "
              "Both time columns show the median of the three run medians."]
    if seen != {idx for idx, (old, _, _) in data.items() if old[0].task.startswith("CLI ")}:
        raise ValueError("unmatched CLI workloads")
    lines += ["", "### Repeat the paired experiment", "",
              "Use [cli_pairs.py](cli_pairs.py) with two absolute directories on the same host. "
              "Both must contain `goapi-gen`, `libs-archive` and the five executable commands "
              "`blood-media`, `clojure-media`, `gleam-media`, `go-media` and `roc-media`. "
              "Build the previous Go generator and C archive reader from revision `c3462b4`, "
              "and the current pair from PR 17. Use `go build -buildvcs=false` and `cc -std=c11 -O2` "
              "for both variants. Put `libs-preview` from PR 17 in the current directory.", "",
              "The same media executables run with LIBS_PREVIEW=0 and 1. For Clojure use the "
              "two [launcher](../../benchmarks/clojure/build-media.sh) revisions on the same source, "
              "with the original compiler directory and clojure.main on the previous side, "
              "and the packaged class with CDS on the current side. Use the same JDK and cache. "
              "Use `+S 2:2 +A 1` for both Gleam launches. This compares configurations together, "
              "including the effect of the JVM launcher on archive reads. The preview helper is bypassed for "
              "archive reads. The local machine used FFmpeg 7, while the CI jobs used FFmpeg 6. "
              "Host activity was uncontrolled. Small differences need more runs.", "",
              "```sh", "for pass in 1 2 3; do",
              "  for tool in goapi-gen blood clojure gleam go roc; do",
              '    python3 -B docs/performance/cli_pairs.py "$tool" /tmp/previous /tmp/current > "$tool-$pass.tsv"',
              "  done", "done", "```", ""]
    return lines


def startup(data, probes):
    lines = ["# Command startup and complete operations", "",
             "All durations below are milliseconds. The [usage probe](../../benchmarks/startup.py) "
             "starts the same binary without media arguments or requests the Go generator's help. "
             "It includes argument parsing, printing the diagnostic and exiting. It cannot isolate "
             "lazy initialisation on a successful call. The actual comparator includes the entire "
             "original command, including process creation, output collection and any helper processes.", ""]
    lines += table("Executable", "Usage medians by pass", "Median")
    for tool, times in sorted(probes.items()):
        lines.append(row(tool if tool == "goapi-gen" else tool.capitalize() + " media",
                         render(t / 1e6 for t in times), f"{median(times)/1e6:.2f}"))
    lines += ["", "## All 29 CLI comparisons", "",
              "Each time column is the median across run medians. Original and latest timings use "
              "different hosts. For the ratio and outcome use the six within-run comparisons. "
              "No launch cost is subtracted.", ""]
    lines += table("ID", "Task", "Original libs", "Latest libs", "Reference", "Latest reference", "Ratios", "Outcome")
    for idx, (old, _, final) in sorted(data.items()):
        if not old[0].task.startswith("CLI "):
            continue
        lines.append(row(name(idx), old[0].task, f"{median(o.local for o in old)/1e6:.3f}",
                         f"{median(o.local for o in final)/1e6:.3f}", old[0].alternative,
                         f"{median(o.other for o in final)/1e6:.3f}", render(series(final)), outcome(series(final))))
    lines += ["", "The [optional libav reader](../media.md#optional-low-latency-cli) is enabled for both "
              "follow-up series. The five media programs still start their own runtime. Image and video "
              "commands can avoid an additional probe process. Archive commands still scan the entire "
              "archive before releasing an entry. Single-member gzip has very little work to amortise "
              "that cost. The Clojure runs use a packaged main class with JVM class sharing where available. "
              "The Go generator checks types and dependency exports even on the single-query path.", ""]
    return lines + matched_launches(data)


def summary(data):
    groups = ("Lower", "Higher", "Mixed")
    lines = ["# Repeated performance comparisons", "",
             "Read the [291 comparisons](cases.md), [29 changes of direction](variation.md) "
             "and [29 CLI workloads](startup.md). The last two lists cover different operations.", "",
             "See the implementation notes for [Blood](blood.md), [Clojure](clojure.md), "
             "[Gleam](gleam.md), [Go](go.md) and [Roc](roc.md). "
             "The [same-host CLI experiment](startup.md#same-host-launch-comparison) "
             "compares the two launch configurations directly.", "",
             "## Results by original outcome", "",
             "For each run, divide the libs median by the alternative's median. Lower means every "
             "ratio is below 1. Higher means every ratio is above 1. Mixed includes changes of "
             "direction and ties. There are two [original runs](../../benchmarks/README.md) and "
             "three runs on PR 16. Two CI runs on PR 17 yielded six passes of the same "
             "library and benchmark code. Only Ubuntu dependency installation changed between "
             "the two runs. All six count, in chronological order. Every classification uses unrounded ratios.", ""]
    lines += table("Original group", "Cases", "Lower in all 6", "Higher in all 6", "Mixed", "Ratio fell")
    for group in ("Higher", "Mixed", "Lower", "All"):
        subset = [v for v in data.values() if group == "All" or outcome(series(v[0])) == group]
        counts = Counter(outcome(series(v[-1])) for v in subset)
        lines.append(row(group, len(subset), *(counts[g] for g in groups),
                         sum(median(series(v[-1])) < median(series(v[0])) for v in subset)))
    slower = [(a, b) for a, _, b in data.values() if outcome(series(a)) == "Higher" and outcome(series(b)) == "Higher"]
    improved = sum(median(series(b)) < median(series(a)) for a, b in slower)
    lines += ["", f"Of the {len(slower)} workloads with higher medians in every original and latest run, "
              f"{improved} show a smaller median ratio to the reference. "
              "A falling ratio means the median of the run ratios moved in libs' favour. "
              "It can still exceed 1. Each CI job has its own CPU, load and system software. "
              "Changes across jobs cannot be attributed entirely to the patch.", "",
              "## Latest results by language", ""]
    lines += table("Language", "Cases", "Lower", "Higher", "Mixed")
    for lang in (*LANGS, "CLI"):
        subset = [v for idx, v in data.items() if idx[0] == lang or
                  (lang == "CLI" and v[0][0].task.startswith("CLI "))]
        counts = Counter(outcome(series(v[-1])) for v in subset)
        lines.append(row(lang.capitalize() if lang != "CLI" else "CLI subset", len(subset),
                         *(counts[g] for g in groups)))
    lines += ["", "## Repeatability across CI jobs", "",
              "Each row groups all 291 workloads. The first two rows use three passes apiece. "
              "A result counts as lower or higher across jobs only if both groups agree on every pass.", ""]
    lines += table("PR 17 passes", "Lower", "Higher", "Mixed")
    for title, subset in [("First job per language", slice(3)), ("Second job per language", slice(3, None)),
                          ("All six", slice(None))]:
        counts = Counter(outcome(series(obs[2][subset])) for obs in data.values())
        lines.append(row(title, *(counts[group] for group in groups)))
    regressions = [name(idx) for idx, (old, _, final) in sorted(data.items())
                   if outcome(series(old)) == "Lower" and outcome(series(final)) == "Higher"]
    lines += ["", "The cases with two lower medians followed by six higher ones are " + (", ".join(regressions) or "none") + ".",
              "", "See the [same-host Roc check](roc.md#same-host-check) and "
              "[unchanged Go paths](go.md#changes-of-direction-against-the-original-results) "
              "before attributing these changes to the implementation.",
              "", "## Reproduce", "",
              "Use the [benchmark setup](../../benchmarks/README.md#reproduce-a-run) on Linux. "
              "The [first series](first/) ([workflow](https://github.com/natalie-o-perret/libs/actions/runs/52434943055)) was recorded in [PR 16](https://github.com/natalie-o-perret/libs/pull/16) "
              "and the two latest series in [PR 17](https://github.com/natalie-o-perret/libs/pull/17). "
              "See the [first job samples](final/) and [workflow](https://github.com/natalie-o-perret/libs/actions/runs/52437452786), "
              "then the [second job samples](rerun/) and [workflow](https://github.com/natalie-o-perret/libs/actions/runs/52442012823). "
              "The host files record the tested GitHub merge commits. The [affinity runs](affinity/) "
              "are an additional diagnostic on the first revision. Their results never affect the counts.", "",
              "```sh", "mkdir -p /tmp/measurements",
              "for lang in blood clojure gleam go roc; do",
              '  BENCH_RESULTS=/tmp/measurements bash benchmarks/run.sh "$lang"', "done",
              "python3 -B docs/performance/build.py --check", "```", "",
              "The last command checks the committed evidence offline. To analyse new local results, "
              "run the loop twice with different output directories. In a separate checkout replace "
              "the TSVs in `docs/performance/final/` and `docs/performance/rerun/` with the respective "
              "samples. Update the host records and run the same Python command without `--check`. "
              "No elapsed-time threshold is enforced on shared runners.", ""]
    return lines


def roc_checks(data):
    path = HERE / "roc-pairs.tsv"
    obs = report.read(path)
    if set(obs) != {"12", "19", "39", "57", "60", "61"}:
        raise ValueError("unexpected Roc diagnostic coverage")
    lines = ["# Paired Roc measurements", "",
             "Times are median nanoseconds per operation on a single logical CPU. "
             "See [method](roc.md#same-host-check) and [raw observations](roc-pairs.tsv).", ""]
    lines += table("ID", "Task", "Original", "Current", "Ratio", "Lower pairs", "Overlap")
    for k, pairs in parse_pairs(path):
        r = obs[k]
        if len(pairs) != 20 or r.task != data["roc", k][0][0].task or r.alternative != "Original Roc":
            raise ValueError(f"unmatched Roc diagnostic {k}")
        lines.append(row(k, r.task, f"{r.other:.1f}", f"{r.local:.1f}", f"{ratio(r):.3f}",
                         f"{sum(x < y for x, y in pairs)}/20", "yes" if r.overlap else "no"))
    return lines + [""]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    data, samples, affinity, probes = load()
    for page, lines in [("README.md", summary(data)), ("cases.md", changes(data)),
                        ("roc-pairs.md", roc_checks(data)),
                        ("variation.md", variation(data, samples, affinity)), ("startup.md", startup(data, probes))]:
        path = HERE / page
        result = "\n".join(lines)
        if args.check:
            if path.read_text() != result:
                raise SystemExit(f"stale table: {path}")
        else:
            path.write_text(result)


if __name__ == "__main__":
    main()
