"""Check inventory coverage and evidence links offline from any working directory."""
import csv
import os
from pathlib import Path
import re
from statistics import median
import subprocess
import sys
from urllib.parse import unquote, urlsplit


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
MANIFESTS = {
    "blood": "package.blood",
    "clojure": "deps.edn",
    "gleam": "gleam.toml",
    "go": "go.mod",
    "roc": "main.roc",
}
# These executables are compared in their parent library's table.
BLOOD_TOOLS = {"bench", "protocols/ftp/ftpd", "protocols/irc/apps",
               "protocols/sftp/stdio", "protocols/torrent/app", "tui/app"}
COLUMNS = ["Component", "Ecosystem reference", "Where libs helps",
           "Where the alternative fits", "Evidence"]
LINK = re.compile(r"\[[^\]]+\]\(([^\s()]+(?:\([^()]*\)[^\s()]*)*)\)")


def packages(language):
    # Require a directory below the language root to skip workspace manifests.
    paths = subprocess.check_output(
        ["git", "ls-files", "-co", "--exclude-standard", "-z", "--",
         f"{language}/*/{MANIFESTS[language]}"], cwd=ROOT, text=True)
    for path in filter(None, paths.split("\0")):
        folder = Path(path).parent.relative_to(language)
        if "examples" in folder.parts:
            continue
        if language == "blood" and folder.as_posix() in BLOOD_TOOLS:
            continue
        if language == "roc":
            source = (ROOT / path).read_text(encoding="utf-8")
            if not re.match(r"(?:\s|#[^\n]*\n)*package\b", source):
                continue
        yield folder.as_posix()


def check_navigation(language, page, packages):
    index = HERE / "README.md"
    links = set(LINK.findall(index.read_text(encoding="utf-8")))
    expected = set()
    for package in packages:
        # GitHub strips slashes in these lower-case directory headings.
        anchor = "#" + package.replace("/", "")
        url = page.name + anchor
        if url in expected:
            raise ValueError(f"{page.name}: ambiguous anchor {anchor}")
        expected.add(url)
        folder = ROOT / language / package
        readme = folder / "README.md"
        backlink = Path(os.path.relpath(page, folder)).as_posix() + anchor
        if backlink not in LINK.findall(readme.read_text(encoding="utf-8")):
            raise ValueError(f"{readme.relative_to(ROOT)}: missing link to {backlink}")
    actual = {link for link in links if link.startswith(page.name + "#")}
    if expected != actual:
        raise ValueError(f"README.md: check links for {sorted(expected ^ actual)}")


def check(language):
    page = HERE / f"{language}.md"
    headings = {f"## [{p}](../../{language}/{p}/)": p for p in packages(language)}
    seen, covered, components, references = set(), set(), set(), set()
    package = table = None
    lines = page.read_text(encoding="utf-8").splitlines()
    for number, raw in enumerate([*lines, ""], 1):
        line = raw.strip()
        where = f"{page.name}:{number}"
        if not line.startswith("|"):
            if table and number - table < 3:
                raise ValueError(f"{page.name}:{table}: empty or incomplete table")
            if table and "|" in line:
                raise ValueError(f"{where}: missing opening pipe")
            table = None
            if line.startswith("## "):
                if line not in headings:
                    raise ValueError(f"{where}: unexpected package heading {line}")
                package = headings[line]
                if package in seen:
                    raise ValueError(f"{where}: duplicate package {package}")
                seen.add(package)
            continue

        cells = [c.strip() for c in re.split(r"(?<!\\)\|", line[1:-1])]
        if not package or not line.endswith("|") or len(cells) != 5 or not all(cells):
            raise ValueError(f"{where}: expected five non-empty cells under a package")
        if table is None:
            if cells != COLUMNS:
                raise ValueError(f"{where}: incorrect table heading")
            table = number
            continue
        if number == table + 1:
            if not all(re.fullmatch(r":?-{3,}:?", c) for c in cells):
                raise ValueError(f"{where}: malformed table separator")
            continue

        component = (package, cells[0])
        if component in components:
            raise ValueError(f"{where}: duplicate component {cells[0]} in {package}")
        urls = {u for u in LINK.findall(cells[1]) if u.startswith("https://") and urlsplit(u).hostname}
        if not urls:
            raise ValueError(f"{where}: missing HTTPS reference")
        evidence = [urlsplit(u) for u in LINK.findall(cells[4])]
        local = [Path(unquote(u.path)) for u in evidence if not u.scheme and not u.netloc]
        package_root = ROOT / language / package
        if not any((HERE / path).resolve().is_relative_to(package_root) for path in local):
            raise ValueError(f"{where}: missing local evidence from {language}/{package}")
        for path in local:
            target = (HERE / path).resolve()
            if path.is_absolute() or not target.is_relative_to(ROOT) or not target.is_file():
                raise ValueError(f"{where}: missing or invalid evidence {path}")
        references.update(urls)
        components.add(component)
        covered.add(package)

    missing = set(headings.values()) - covered
    if missing:
        raise ValueError(f"{page.name}: missing coverage for {', '.join(sorted(missing))}")
    check_navigation(language, page, covered)
    print(f"{language}: {len(covered)} packages, {len(components)} rows, {len(references)} distinct URLs")


def check_measurements():
    """Recompute the published summary without benchmarking a shared CI runner."""
    samples = {(work, name): {} for work in ("Light", "Heavy")
               for name in ("seq", "pseq", "lo/parallel")}
    with (HERE / "go-map.csv").open(newline="", encoding="utf-8") as file:
        for row in csv.DictReader(file):
            case = row["workload"], row["implementation"]
            run = int(row["run"])
            if case not in samples or run in samples[case] or int(row["iterations"]) < 1:
                raise ValueError(f"go-map.csv: invalid or repeated sample {case} {run}")
            samples[case][run] = tuple(int(row[field]) for field in
                                       ("ns_per_op", "bytes_per_op", "allocs_per_op"))

    text = (HERE / "measurements.md").read_text(encoding="utf-8")
    for (work, name), runs in samples.items():
        if set(runs) != set(range(1, 8)):
            raise ValueError(f"go-map.csv: expected runs 1 to 7 for {work} {name}")
        ns, sizes, allocs = zip(*runs.values())
        prefix = f"| {work} | {name} |"
        expected = (f"{prefix} {median(ns):,} | {min(ns):,} to {max(ns):,} | "
                    f"{median(sizes):,} | {median(allocs):,} |")
        if [line for line in text.splitlines() if line.startswith(prefix)] != [expected]:
            raise ValueError(f"measurements.md: expected {expected}")
    print("Go Map: verified six summary rows from 42 observations")


if __name__ == "__main__":
    failed = False
    for language in MANIFESTS:
        try:
            check(language)
        except (OSError, ValueError) as error:
            print(error, file=sys.stderr)
            failed = True
    try:
        check_measurements()
    except (OSError, KeyError, ValueError, csv.Error) as error:
        print(error, file=sys.stderr)
        failed = True
    sys.exit(failed)
