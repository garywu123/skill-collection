"""A replacement run started with --base diffs from a committed base, not the current tree."""

from __future__ import annotations

import subprocess
import unittest

from test_cli import Harness, review


def _commit(h: Harness, path: str, text: str, message: str) -> str:
    (h.repo / path).write_text(text, encoding="utf-8")
    subprocess.run(["git", "add", "-A"], cwd=h.repo, check=True, capture_output=True)
    subprocess.run(["git", "commit", "-q", "-m", message], cwd=h.repo, check=True, capture_output=True)
    return subprocess.run(["git", "rev-parse", "HEAD"], cwd=h.repo, check=True, capture_output=True,
                          text=True).stdout.strip()


class BaseTests(unittest.TestCase):
    def test_review_diff_includes_steps_committed_after_the_base(self):
        h = Harness(self, {"reviewer": [review()]})
        base = subprocess.run(["git", "rev-parse", "HEAD"], cwd=h.repo, check=True, capture_output=True,
                              text=True).stdout.strip()
        _commit(h, "step1.txt", "delivered step one\n", "step 1")
        run_id = h.start("review", "--base", base[:8])["run_id"]
        self.assertEqual(h.state(run_id)["base_commit"], base)
        h.next(run_id)
        prompt = h.calls("reviewer")[0]["prompt"]
        self.assertIn("delivered step one", prompt)
        self.assertIn(f"base commit {base[:12]}", prompt)

    def test_without_base_committed_steps_are_not_in_the_diff(self):
        h = Harness(self, {"reviewer": [review()]})
        _commit(h, "step1.txt", "delivered step one\n", "step 1")
        run_id = h.start("review")["run_id"]
        h.next(run_id)
        self.assertNotIn("delivered step one", h.calls("reviewer")[0]["prompt"])

    def test_base_must_be_a_known_ancestor_of_head(self):
        h = Harness(self, {"reviewer": [review()]})
        self.assertIn("not a commit", h.run("start", "--stage", "general", "--artifact", "docs/plan.md",
                                          "--first", "review", "--request", "R.", "--producer",
                                          "fake:test-model:high", "--reviewer", "fake:test-model:high",
                                          "--base", "no-such-rev", expect=2)["error"])
        main = subprocess.run(["git", "rev-parse", "HEAD"], cwd=h.repo, check=True, capture_output=True,
                              text=True).stdout.strip()
        subprocess.run(["git", "checkout", "-q", "-b", "side"], cwd=h.repo, check=True, capture_output=True)
        side = _commit(h, "side.txt", "side\n", "side")
        subprocess.run(["git", "checkout", "-q", main], cwd=h.repo, check=True, capture_output=True)
        error = h.run("start", "--stage", "general", "--artifact", "docs/plan.md", "--first", "review",
                      "--request", "R.", "--producer", "fake:test-model:high", "--reviewer",
                      "fake:test-model:high", "--base", side, expect=2)["error"]
        self.assertIn("not an ancestor of HEAD", error)
        self.assertFalse((h.repo / ".cross-agent" / "runs").exists() and any((h.repo / ".cross-agent" / "runs").iterdir()))


if __name__ == "__main__":
    unittest.main()
