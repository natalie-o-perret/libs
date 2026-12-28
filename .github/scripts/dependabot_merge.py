"""Reconcile trusted Dependabot heads with the repository's path-filtered CI."""

import fnmatch
import json
import os
from pathlib import Path
import subprocess
import time

import yaml


REPO = "natalie-o-perret/libs"
BOT = 49699333
WORKFLOWS = Path(__file__).resolve().parents[1] / "workflows"


def api(path, *, pages=False, method="GET", data=None):
    cmd = ["gh", "api", "--method", method, f"repos/{REPO}/{path}"]
    if pages:
        cmd.extend(["--paginate", "--slurp"])
    if data is not None:
        cmd.extend(["--input", "-"])
    out = subprocess.check_output(cmd, text=True, timeout=90,
                                  input=json.dumps(data) if data is not None else None)
    return json.loads(out) if out.strip() else None


def records(path, key=None):
    for page in api(path, pages=True):
        yield from page[key] if key else page


def workflow_files(event, paths):
    """Match the positive branch and path globs used by libs on trusted main."""
    for file in sorted([*WORKFLOWS.glob("*.yml"), *WORKFLOWS.glob("*.yaml")]):
        triggers = yaml.load(file.read_text(), Loader=yaml.BaseLoader)["on"]
        if event not in triggers:
            continue
        filters = triggers[event] or {}
        if set(filters) - {"branches", "paths"}:
            raise ValueError(f"Unsupported filters in {file.name}")
        if "main" not in filters.get("branches", ["main"]):
            continue
        patterns = filters.get("paths", ["**"])
        if any(p.startswith("!") for p in patterns):
            raise ValueError(f"Unsupported negative glob in {file.name}")
        if any(fnmatch.fnmatchcase(path, p) for path in paths for p in patterns):
            yield file


def eligible(pr, sha):
    return (
        pr["state"] == "open" and not pr["draft"]
        and pr["user"]["id"] == BOT and pr["user"]["login"] == "dependabot[bot]"
        and pr["base"]["ref"] == "main" and pr["base"]["repo"]["full_name"] == REPO
        and (pr["head"]["repo"] or {}).get("full_name") == REPO
        and pr["head"]["ref"].startswith("dependabot/")
        and pr["head"]["sha"] == sha
    )


def signed_updates(pr):
    commits = list(records(f"pulls/{pr['number']}/commits?per_page=100"))
    return (
        bool(commits) and len(commits) == pr["commits"]
        and commits[-1]["sha"] == pr["head"]["sha"]
        and all((c["author"] or {}).get("id") == BOT
                and c["commit"]["verification"]["verified"] for c in commits)
    )


def green(pr, paths):
    sha = pr["head"]["sha"]
    expected = {f".github/workflows/{f.name}" for f in workflow_files("pull_request", paths)}
    # A green push, another branch, or only a subset of the expected jobs
    # cannot stand in for all PR workflows on this revision.
    latest = {}
    for run in records(f"actions/runs?event=pull_request&head_sha={sha}&per_page=100",
                       "workflow_runs"):
        if (run["event"] != "pull_request" or run["head_sha"] != sha
                or run["head_branch"] != pr["head"]["ref"]):
            continue
        if run.get("pull_requests") and not any(p["number"] == pr["number"] for p in run["pull_requests"]):
            continue
        path = run["path"]
        if path not in latest or run["id"] > latest[path]["id"]:
            latest[path] = run
    if not expected or not expected.issubset(latest):
        return False
    if any(r["status"] != "completed" or r["conclusion"] != "success" for r in latest.values()):
        return False

    checks = list(records(f"commits/{sha}/check-runs?filter=latest&per_page=100", "check_runs"))
    if not checks or any(c["status"] != "completed" or c["conclusion"] != "success"
                         for c in checks):
        return False
    # GitHub reports a pending combined status when there are no legacy statuses.
    statuses = records(f"commits/{sha}/status?per_page=100", "statuses")
    return all(s["state"] == "success" for s in statuses)


def changes_requested(number):
    decisions = {}
    for review in records(f"pulls/{number}/reviews?per_page=100"):
        if review["state"] in {"APPROVED", "CHANGES_REQUESTED", "DISMISSED"}:
            decisions[review["user"]["id"]] = review["state"]
    return "CHANGES_REQUESTED" in decisions.values()


def process(number, expected_sha=None):
    resource = f"pulls/{number}"
    pr = api(resource)
    sha = expected_sha or pr["head"]["sha"]
    if not eligible(pr, sha) or not signed_updates(pr):
        return False
    files = list(records(f"{resource}/files?per_page=100"))
    if not files or len(files) != pr["changed_files"]:
        return False
    paths = {f["filename"] for f in files} | {f["previous_filename"] for f in files if "previous_filename" in f}
    if not green(pr, paths) or changes_requested(number):
        return False

    # Resolve applicable post-merge workflows before doing any writes.
    dispatch = list(workflow_files("push", paths))
    current = api(resource)
    if (not eligible(current, sha) or current["base"]["sha"] != pr["base"]["sha"]
            or current["mergeable"] is not True or current["mergeable_state"] != "clean"):
        return False
    result = api(f"{resource}/merge", method="PUT", data={"sha": sha, "merge_method": "merge"})
    if not result["merged"]:
        raise RuntimeError(f"GitHub did not merge PR #{number}")
    print(f"Merged #{number} at {result['sha']}")

    # GITHUB_TOKEN pushes do not start a push workflow. Send one explicit
    # event per matching workflow, including the Go release job when applicable.
    for file in dispatch:
        api("dispatches", method="POST", data={
            "event_type": f"dependabot-{file.stem}",
            "client_payload": {"before": current["base"]["sha"], "after": result["sha"]},
        })
    return True


def main():
    sha = os.environ.get("EXPECTED_SHA")
    if sha:
        time.sleep(8)  # Allow GitHub's check rollup to settle after workflow_run.
    candidates = list(records("pulls?state=open&base=main&per_page=100"))
    failures = []
    for pr in candidates:
        if not eligible(pr, sha or pr["head"]["sha"]):
            continue
        try:
            if not process(pr["number"], sha):
                print(f"Waiting for eligible green checks on #{pr['number']}")
        except (subprocess.SubprocessError, RuntimeError) as error:
            print(f"Failed processing #{pr['number']}: {error}")
            failures.append(pr["number"])
    if failures:
        raise RuntimeError(f"Failed to reconcile PRs {failures}")


if __name__ == "__main__":
    main()
