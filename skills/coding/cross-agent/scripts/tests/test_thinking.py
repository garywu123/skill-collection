"""Thinking runs: the Reviewer's independent draft before the Producer writes."""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from test_cli import Harness, decision, finding, produce, review

DRAFT_APPROACH = "Split the Map by delivery stage; keep storage behind one adapter."


def draft(approach=DRAFT_APPROACH, **extra):
    return {"output": {"approach": approach, "key_decisions": ["One adapter owns storage."],
                       "risks": ["Stage split may hide a shared contract."], "open_questions": []}, **extra}


class DraftTests(unittest.TestCase):
    def test_draft_runs_first_stays_hidden_from_the_producer_and_feeds_review_one(self):
        h = Harness(self, {"producer": [produce()], "reviewer": [draft(), review()]}, thinking=True)
        started = h.start("produce")
        self.assertEqual(started["phase"], "draft")
        run_id = started["run_id"]
        drafted = h.next(run_id)
        self.assertEqual((drafted["phase"], drafted["reviews_done"]), ("produce", 0), "the draft costs no review")
        self.assertEqual(drafted["draft"], {"status": "done"})
        self.assertIn("form your own approach", h.calls("reviewer")[0]["prompt"])
        self.assertIn("only the draft JSON object", h.calls("reviewer")[0]["prompt"])
        h.next(run_id)
        self.assertNotIn(DRAFT_APPROACH, h.calls("producer")[0]["prompt"])
        finished = h.next(run_id)
        self.assertEqual(finished["final_status"], "independently-passed")
        first_review = h.calls("reviewer")[1]
        self.assertIn("Your independent draft", first_review["prompt"])
        self.assertIn(DRAFT_APPROACH, first_review["prompt"])
        state = h.state(run_id)
        self.assertEqual(first_review["session_id"], state["workers"]["reviewer"]["sessions"][0],
                         "review one resumes the drafting session")
        self.assertEqual(state["reviews_done"], 1)
        self.assertEqual([call["round"] for call in state["worker_calls"] if call["role"] == "reviewer"], ["D0", "R1"])

    def test_draft_is_skipped_when_it_cannot_be_blind_and_absent_outside_thinking(self):
        h = Harness(self, {"reviewer": [review()]}, thinking=True)
        started = h.start("review")
        self.assertEqual((started["phase"], started["draft"]), ("review", {"status": "skipped",
                                                                         "reason": "the artifact already exists"}))
        h.next(started["run_id"])
        self.assertNotIn("Your independent draft", h.calls("reviewer")[0]["prompt"])
        h.run("close", "--run", started["run_id"])
        skipped = h.start("produce", "--skip-review", "--reason", "User opted out.")
        self.assertEqual(skipped["draft"]["reason"], "review is skipped")
        h.run("close", "--run", skipped["run_id"], "--abandon")
        plain = Harness(self, {"producer": [produce()], "reviewer": [review()]})
        event = plain.start("produce")
        self.assertEqual(event["phase"], "produce")
        self.assertNotIn("draft", event)

    def test_failed_draft_retries_into_the_draft_phase(self):
        h = Harness(self, {"producer": [produce()], "reviewer": [draft(fail="model unavailable"), draft(), review()]},
                    thinking=True)
        run_id = h.start("produce")["run_id"]
        failed = h.next(run_id)
        self.assertEqual(failed["phase"], "failed")
        self.assertEqual(h.run("retry-review", "--run", run_id)["phase"], "draft")
        self.assertEqual(h.next(run_id)["phase"], "produce")
        h.next(run_id)
        self.assertEqual(h.next(run_id)["final_status"], "independently-passed")

    def test_draft_open_questions_reach_orch_but_not_the_producer(self):
        question = "May the Map drop the legacy profile?"
        step = draft()
        step["output"]["open_questions"] = [question]
        h = Harness(self, {"producer": [produce()], "reviewer": [step, review()]}, thinking=True)
        run_id = h.start("produce")["run_id"]
        self.assertEqual(h.next(run_id)["draft"]["open_questions"], [question])
        h.next(run_id)
        self.assertNotIn(question, h.calls("producer")[0]["prompt"])

    def test_draft_write_guard_fails_closed_or_needs_an_external_change_decision(self):
        h = Harness(self, {"reviewer": [draft(write={"docs/plan.md": "Reviewer wrote this."})]}, thinking=True)
        run_id = h.start("produce")["run_id"]
        failed = h.next(run_id)
        self.assertIn("The Reviewer changed files", failed["error"]["message"])
        self.assertIn("Only a failed Reviewer execution", h.run("retry-review", "--run", run_id, expect=2)["error"])
        external = Harness(self, {"reviewer": [draft(write={"docs/plan.md": "Someone else."}), draft(), review()],
                                  "producer": [produce()], "reviewer_cannot_write": True}, thinking=True)
        external_id = external.start("produce")["run_id"]
        self.assertEqual(external.next(external_id)["error"]["kind"], "work-tree-changed")
        self.assertIn("still differs", external.run("retry-review", "--run", external_id, expect=2)["error"])
        (external.repo / "docs" / "plan.md").write_text("# Plan\n", encoding="utf-8")
        self.assertEqual(external.run("retry-review", "--run", external_id)["phase"], "draft")

    def test_dry_run_previews_the_draft_call_with_the_stage_skill_as_method(self):
        h = Harness(self, {}, thinking=True)
        preview = h.run("start", "--stage", "feature-plan", "--artifact", "docs/plan.md", "--first", "produce",
                        "--request", "Plan the feature.", "--producer", "fake:test-model:high",
                        "--reviewer", "fake:test-model:high", "--dry-run")
        self.assertEqual(preview["first_worker"], "reviewer")
        self.assertIn("form your own approach", preview["prompt"])
        self.assertIn("Method for your independent draft only", preview["prompt"])
        self.assertIn("return only the draft JSON", preview["prompt"])
        self.assertNotIn("Review criteria only", preview["prompt"])


def gap(claim="Draft keeps storage behind one adapter; the artifact splits it per stage.", severity="minor"):
    return finding(claim, severity=severity, category="approach-gap")


class RespondTests(unittest.TestCase):
    def test_producer_rebuts_reviewer_contests_and_its_reason_reaches_the_producer(self):
        contest = "Two adapters double the migration work the Plan already schedules."
        h = Harness(self, {"producer": [produce(), produce(outcomes=[("R1-001", "rebutted")]),
                                        produce(outcomes=[("R1-001", "adopted")])],
                           "reviewer": [draft(), review(findings=[gap()]),
                                        review(earlier=[("R1-001", "open", contest)]),
                                        review(earlier=[("R1-001", "resolved", "Adopted.")])]},
                    thinking=True, max_reviews=3)
        run_id = h.start("produce")["run_id"]
        h.next(run_id)
        h.next(run_id)
        first = h.next(run_id)
        self.assertEqual(first["pending_findings"][0]["category"], "approach-gap")
        self.assertIn("approach-gap:", h.calls("reviewer")[1]["prompt"])
        self.assertEqual(h.decide(run_id, decision("R1-001", "respond"))["phase"], "produce",
                         "respond needs no rationale and is allowed for a minor approach gap")
        h.next(run_id)
        self.assertIn('"disposition": "respond"', h.calls("producer")[1]["prompt"])
        self.assertIn("adopted", h.calls("producer")[1]["prompt"])
        contested = h.next(run_id)
        self.assertEqual(h.state(run_id)["findings"][0]["outcome"], "rebutted")
        self.assertIn("rebutted", h.calls("reviewer")[2]["prompt"])
        self.assertEqual(contested["phase"], "awaiting-decision")
        self.assertEqual(contested["pending_findings"][0]["reviewer_rationale"], contest)
        h.decide(run_id, decision("R1-001", "respond"))
        h.next(run_id)
        self.assertIn(contest, h.calls("producer")[2]["prompt"])
        self.assertEqual(h.next(run_id)["final_status"], "independently-passed")

    def test_an_answered_gap_on_the_last_revision_never_forces_finalization(self):
        for result, write, expected in (("rebutted", None, ("done", "independently-passed")),
                                        ("adopted", {"docs/plan.md": "# Plan\nOne adapter.\n"}, ("finalizing", None))):
            with self.subTest(result=result):
                h = Harness(self, {"producer": [produce(), produce(outcomes=[("R1-001", result)], write=write)],
                                   "reviewer": [draft(), review(findings=[gap()])]}, thinking=True, max_reviews=1)
                run_id = h.start("produce")["run_id"]
                for _ in range(3):
                    h.next(run_id)
                h.decide(run_id, decision("R1-001", "respond"))
                event = h.next(run_id)
                self.assertEqual((event["phase"], event.get("final_status")), expected)
                self.assertEqual(h.state(run_id)["findings"][0]["resolution"], "answered")
                if event["phase"] == "finalizing":
                    self.assertEqual(event["remaining_accepted_findings"], [],
                                     "only the unreviewed edit is left to Orch, not the answered gap")

    def test_respond_is_only_for_approach_gaps_and_gaps_only_for_thinking_runs(self):
        h = Harness(self, {"producer": [produce()], "reviewer": [draft(), review(findings=[finding()])]},
                    thinking=True)
        run_id = h.start("produce")["run_id"]
        for _ in range(3):
            h.next(run_id)
        refused = h.decide(run_id, decision("R1-001", "respond"), expect=2)
        self.assertIn("respond applies only to approach-gap findings", refused["error"])
        plain = Harness(self, {"producer": [produce()], "reviewer": [review(findings=[gap(severity="major")])]})
        plain_id = plain.start("produce")["run_id"]
        plain.next(plain_id)
        self.assertEqual(plain.next(plain_id)["final_status"], "independently-passed")
        self.assertIn("Demoted, approach-gap applies only to thinking runs",
                      plain.state(plain_id)["notes"][0]["text"])

    def test_auto_mode_leaves_approach_gaps_to_orch_and_unanswered_counts_as_not_fixed(self):
        h = Harness(self, {"producer": [produce(), produce()],
                           "reviewer": [draft(), review(findings=[gap(severity="major")]),
                                        review(earlier=[("R1-001", "open", "No answer given.")])]},
                    thinking=True, max_reviews=3, adjudication="auto")
        run_id = h.start("produce")["run_id"]
        h.next(run_id)
        h.next(run_id)
        first = h.next(run_id)
        self.assertEqual((first["phase"], first["pending_findings"][0]["escalation"]),
                         ("awaiting-decision", "approach-gap"), "a major approach gap is not auto-accepted")
        h.decide(run_id, decision("R1-001", "respond"))
        h.next(run_id)
        self.assertEqual(h.state(run_id)["findings"][0]["outcome"], "not-fixed")
        kept = h.next(run_id)
        self.assertEqual(kept["pending_findings"][0]["escalation"], "approach-gap-still-open")


if __name__ == "__main__":
    unittest.main()
