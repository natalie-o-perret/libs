# Repeated performance comparisons

Read the [291 comparisons](cases.md), [29 changes of direction](variation.md) and [29 CLI workloads](startup.md). The last two lists cover different operations.

See the implementation notes for [Blood](blood.md), [Clojure](clojure.md), [Gleam](gleam.md), [Go](go.md) and [Roc](roc.md). The [same-host CLI experiment](startup.md#same-host-launch-comparison) compares the two launch configurations directly.

## Results by original outcome

For each run, divide the libs median by the alternative's median. Lower means every ratio is below 1. Higher means every ratio is above 1. Mixed includes changes of direction and ties. There are two [original runs](../../benchmarks/README.md) and three runs on PR 16. Two CI runs on PR 17 yielded six passes of the same library and benchmark code. Only Ubuntu dependency installation changed between the two runs. All six count, in chronological order. Every classification uses unrounded ratios.

| Original group | Cases | Lower in all 6 | Higher in all 6 | Mixed | Ratio fell |
| --- | --- | --- | --- | --- | --- |
| Higher | 134 | 40 | 84 | 10 | 117 |
| Mixed | 29 | 8 | 6 | 15 | 15 |
| Lower | 128 | 117 | 2 | 9 | 57 |
| All | 291 | 165 | 92 | 34 | 189 |

Of the 84 workloads with higher medians in every original and latest run, 68 show a smaller median ratio to the reference. A falling ratio means the median of the run ratios moved in libs' favour. It can still exceed 1. Each CI job has its own CPU, load and system software. Changes across jobs cannot be attributed entirely to the patch.

## Latest results by language

| Language | Cases | Lower | Higher | Mixed |
| --- | --- | --- | --- | --- |
| Blood | 65 | 59 | 6 | 0 |
| Clojure | 61 | 20 | 36 | 5 |
| Gleam | 44 | 16 | 23 | 5 |
| Go | 60 | 19 | 20 | 21 |
| Roc | 61 | 51 | 7 | 3 |
| CLI subset | 29 | 11 | 18 | 0 |

## Repeatability across CI jobs

Each row groups all 291 workloads. The first two rows use three passes apiece. A result counts as lower or higher across jobs only if both groups agree on every pass.

| PR 17 passes | Lower | Higher | Mixed |
| --- | --- | --- | --- |
| First job per language | 171 | 101 | 19 |
| Second job per language | 174 | 101 | 16 |
| All six | 165 | 92 | 34 |

The cases with two lower medians followed by six higher ones are Go 52, Roc 39.

See the [same-host Roc check](roc.md#same-host-check) and [unchanged Go paths](go.md#changes-of-direction-against-the-original-results) before attributing these changes to the implementation.

## Reproduce

Use the [benchmark setup](../../benchmarks/README.md#reproduce-a-run) on Linux. The [first series](first/) ([workflow](https://github.com/natalie-o-perret/libs/actions/runs/52434943055)) was recorded in [PR 16](https://github.com/natalie-o-perret/libs/pull/16) and the two latest series in [PR 17](https://github.com/natalie-o-perret/libs/pull/17). See the [first job samples](final/) and [workflow](https://github.com/natalie-o-perret/libs/actions/runs/52437452786), then the [second job samples](rerun/) and [workflow](https://github.com/natalie-o-perret/libs/actions/runs/52442012823). The host files record the tested GitHub merge commits. The [affinity runs](affinity/) are an additional diagnostic on the first revision. Their results never affect the counts.

```sh
mkdir -p /tmp/measurements
for lang in blood clojure gleam go roc; do
  BENCH_RESULTS=/tmp/measurements bash benchmarks/run.sh "$lang"
done
python3 -B docs/performance/build.py --check
```

The last command checks the committed evidence offline. To analyse new local results, run the loop twice with different output directories. In a separate checkout replace the TSVs in `docs/performance/final/` and `docs/performance/rerun/` with the respective samples. Update the host records and run the same Python command without `--check`. No elapsed-time threshold is enforced on shared runners.
