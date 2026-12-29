"""Keep the trusted matcher and completion events aligned with real workflows."""

import unittest
import yaml

import dependabot_merge as m


class WorkflowTests(unittest.TestCase):
    def test_completion_and_replay_coverage(self):
        names = []
        files = list(m.WORKFLOWS.glob("*.yml")) + list(m.WORKFLOWS.glob("*.yaml"))
        for file in files:
            workflow = yaml.load(file.read_text(), Loader=yaml.BaseLoader)
            triggers = workflow["on"]
            if file.name == "dependabot-merge.yml":
                watched = triggers["workflow_run"]["workflows"]
            if "pull_request" in triggers:
                names.append(workflow["name"])
            if "push" in triggers:
                self.assertIn("dependabot-" + file.stem, triggers["repository_dispatch"]["types"])
        self.assertCountEqual(names, watched)
        self.assertEqual(len(names), len(set(names)))

    def test_pr_paths(self):
        for path, workflows in {
            "go/data/go.mod": ["go-ci", "go-api-docs", "media"],
            "go/protocols/irc/go.sum": ["go-ci", "go-api-docs", "conformance"],
            "clojure/protocols/irc/deps.edn": ["clojure", "clojure-benchmarks", "conformance"],
            "clojure/data/deps.edn": ["clojure", "clojure-benchmarks", "media"],
            "benchmarks/go/go.mod": ["benchmarks"],
            ".github/workflows/benchmarks.yml": ["benchmarks"],
            ".github/workflows/clojure-benchmarks.yml": ["clojure-benchmarks"],
            "blood/package.lock": ["blood", "conformance", "media"],
            "tools/archive/main.c": ["media"],
            "roc/media/main.roc": ["roc", "media"],
            "gleam/gleam-media/manifest.toml": ["gleam", "media"],
            "gleam/gleam-protocols/irc/manifest.toml": ["gleam", "conformance"],
            ".github/workflows/go-release.yml": ["go-ci"],
            ".github/workflows/roc.yml": ["roc"],
            ".github/workflows/dependabot-merge.yml": [],
        }.items():
            with self.subTest(path=path):
                matched = m.workflow_files("pull_request", {path})
                self.assertCountEqual([w.stem for w in matched], ["automation", *workflows])
