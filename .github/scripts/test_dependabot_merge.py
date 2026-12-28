"""Exercise the merge decision and its writes against an in-memory GitHub API."""

import unittest
from unittest.mock import patch

import dependabot_merge as m


REPO = "natalie-o-perret/libs"
BOT = {"id": 49699333, "login": "dependabot[bot]", "type": "Bot"}
HEAD, BASE, MERGED = "a" * 40, "b" * 40, "c" * 40
BRANCH = "dependabot/go_modules/go/data/go-pretty-6.10.0"


def ref(branch, sha):
    return {"ref": branch, "sha": sha, "repo": {"full_name": REPO}}


def workflow(name, run_id):
    return {
        "id": run_id, "path": f".github/workflows/{name}.yml",
        "event": "pull_request", "status": "completed", "conclusion": "success",
        "head_sha": HEAD, "head_branch": BRANCH, "head_repository": {"full_name": REPO},
        "pull_requests": [{"number": 7}], "run_attempt": 1,
    }


class MergeTests(unittest.TestCase):
    def setUp(self):
        self.pr = {
            "number": 7, "user": BOT.copy(), "head": ref(BRANCH, HEAD),
            "base": ref("main", BASE), "draft": False, "state": "open",
            "mergeable": True, "mergeable_state": "clean", "commits": 1,
            "changed_files": 2, "title": "chore(deps): bump go-pretty",
        }
        self.files = [{"filename": f"go/data/go.{ext}", "status": "modified"}
                      for ext in ("mod", "sum")]
        self.runs = [workflow(name, i) for i, name in enumerate(
            ("automation", "go-api-docs", "go-ci", "media"), 1)]
        self.checks = [{"name": "tests", "status": "completed", "conclusion": "success"}]
        self.statuses = []
        self.reviews = []
        self.writes = []
        self.commits = [{"sha": HEAD, "author": BOT.copy(),
                         "commit": {"verification": {"verified": True}}}]
        self.next_head, self.next_base = HEAD, BASE
        self.merge_ok = True

    def api(self, path, *, pages=False, method="GET", data=None):
        if method != "GET":
            self.writes.append((method, path, data))
            if (method, path) == ("PUT", "pulls/7/merge"):
                return {"merged": self.merge_ok, "sha": MERGED}
            self.assertEqual((method, path), ("POST", "dispatches"))
            return None

        if path == "pulls/7":
            self.reads += 1
            if self.reads == 1:
                return self.pr
            return dict(self.pr, head=dict(self.pr["head"], sha=self.next_head),
                        base=dict(self.pr["base"], sha=self.next_base))

        # Single-record pages force every collection through the pagination path.
        self.assertTrue(pages)
        key, rows = {
            "pulls/7/files": (None, self.files),
            "pulls/7/commits": (None, self.commits),
            "pulls/7/reviews": (None, self.reviews),
            "actions/runs": ("workflow_runs", self.runs),
            f"commits/{HEAD}/check-runs": ("check_runs", self.checks),
            f"commits/{HEAD}/status": ("statuses", self.statuses),
        }[path.partition("?")[0]]
        chunks = [[row] for row in rows] or [[]]
        return [{key: chunk} for chunk in chunks] if key else chunks

    def process(self, expected_sha=None):
        self.writes.clear()
        self.reads = 0
        with patch.object(m, "api", side_effect=self.api), patch("builtins.print"):
            return m.process(7, expected_sha=expected_sha)

    def blocked(self, expected_sha=None):
        self.assertIs(self.process(expected_sha), False)
        self.assertEqual(self.writes, [])

    def merged(self, *workflows, expected_sha=None):
        self.assertIs(self.process(expected_sha), True)
        self.assertEqual(self.writes[0], (
            "PUT", "pulls/7/merge", {"sha": HEAD, "merge_method": "merge"},
        ))
        self.assertCountEqual(self.writes[1:], [
            ("POST", "dispatches", {
                "event_type": f"dependabot-{name}",
                "client_payload": {"before": BASE, "after": MERGED},
            })
            for name in workflows
        ])

    def test_green_go_update(self):
        # The newest run wins even when an old failure appears on a later page.
        self.runs.append(dict(self.runs[-1], id=0, conclusion="failure"))
        self.merged("go-ci", "go-api-docs", "go-release", "media", expected_sha=HEAD)

    def test_green_actions_update(self):
        branch = "dependabot/github_actions/actions/checkout-7"
        self.pr["head"]["ref"] = branch
        self.pr["changed_files"] = 1
        self.files = [{"filename": ".github/workflows/gleam.yml", "status": "modified"}]
        self.runs = [dict(workflow(name, i), head_branch=branch)
                     for i, name in enumerate(("automation", "gleam"), 1)]
        self.statuses = [{"context": "external", "state": "success"}]
        self.merged("automation", "gleam")

    def test_spoofed_author_and_untrusted_branches(self):
        for change in (
            {"user": dict(BOT, id=1)},
            {"user": dict(BOT, login="somebody")},
            {"head": ref("topic", HEAD)},
            {"head": dict(self.pr["head"], repo={"full_name": "fork/libs"})},
            {"base": ref("develop", BASE)},
            {"base": dict(self.pr["base"], repo={"full_name": "fork/libs"})},
            {"state": "closed"},
            {"changed_files": 3},
            {"commits": 2},
            {"draft": True},
            {"mergeable": None},
            {"mergeable_state": "blocked"},
        ):
            with self.subTest(change=change), patch.dict(self.pr, change):
                self.blocked()

    def test_unsigned_or_foreign_commit(self):
        for change in (
            {"author": None},
            {"author": dict(BOT, id=1)},
            {"sha": BASE},
            {"commit": {"verification": {"verified": False}}},
        ):
            with self.subTest(change=change), patch.dict(self.commits[0], change):
                self.blocked()

    def test_signed_head_does_not_authorise_other_commits(self):
        self.pr["commits"] = 2
        self.commits.insert(0, dict(self.commits[0], sha=BASE, author={"id": 42}))
        self.blocked()

    def test_stale_trigger_and_concurrent_push(self):
        self.blocked(expected_sha=BASE)
        self.next_head = "d" * 40
        self.blocked(expected_sha=HEAD)
        self.next_head, self.next_base = HEAD, "e" * 40
        self.blocked()

    def test_missing_or_unfinished_workflow(self):
        required = self.runs.pop()
        self.blocked()
        for change in (
            {"head_sha": BASE},
            {"event": "push"},
            {"head_branch": "dependabot/unrelated"},
            {"pull_requests": [{"number": 42}]},
            {"status": "in_progress", "conclusion": None},
            {"conclusion": "skipped"},
            {"conclusion": "failure"},
            {"conclusion": "cancelled"},
        ):
            with self.subTest(change=change):
                self.runs.append(dict(required, **change))
                self.blocked()
                self.runs.pop()

    def test_newer_failure_overrides_success(self):
        self.runs.insert(0, dict(self.runs[-1], id=100, conclusion="failure"))
        self.blocked()

    def test_failed_or_pending_extra_check(self):
        for status, conclusion in (("completed", "failure"), ("queued", None)):
            with self.subTest(status=status):
                self.checks.append({"name": "external", "status": status, "conclusion": conclusion})
                self.blocked()
                self.checks.pop()
        self.checks.clear()
        self.blocked()

    def test_commit_status_blocks_merge(self):
        for state in ("failure", "error", "pending"):
            with self.subTest(state=state):
                self.statuses = [{"context": "ci", "state": "success"},
                                 {"context": "external", "state": state}]
                self.blocked()

    def test_changes_requested(self):
        self.reviews = [
            {"id": 1, "state": "APPROVED", "user": {"id": 100}},
            {"id": 2, "state": "CHANGES_REQUESTED", "user": {"id": 200}},
            {"id": 3, "state": "COMMENTED", "user": {"id": 200}},
        ]
        self.blocked()
        self.reviews.append({"id": 4, "state": "APPROVED", "user": {"id": 200}})
        self.merged("go-ci", "go-api-docs", "go-release", "media")

    def test_rejected_merge_never_dispatches(self):
        self.merge_ok = False
        with self.assertRaises(RuntimeError):
            self.process()
        self.assertEqual([(method, path) for method, path, _ in self.writes],
                         [("PUT", "pulls/7/merge")])
