# Cross-Agent Thinking Review and Lean Delivery Review

Current position: Steps 10–60 done (uncommitted). Final diff reviewed once by `codex:gpt-6.1-sol:high`: five findings (answered gap forcing finalization, thinking with segment review, draft write guard, draft open questions, a freeze test that passed after a failed step), all fixed with tests. Design aligned by Claude Opus 5.5 and `codex:gpt-6.1-sol:xhigh` in three exchanges (2026-11-05); this Plan is not separately reviewed. Next: the user's commit and deployment decisions, then Close.

Targets: `skills/coding/cross-agent` (`SKILL.md`, `references/`, `assets/config.example.toml`, `scripts/crossagent/*.py`, `scripts/tests`), and the checkpoint wording in `skills/coding/40.feature-delivery/SKILL.md`.

## Outcome

1. **Thinking stages** (Feature Map, Feature Plan, a simplification-review batch): the Reviewer forms its own solution before it sees the Producer's, then both sides may challenge each other through findings, for up to 5 reviews.
2. **Delivery**: one Producer completes every Plan segment without delegating implementation, then one full code-and-business review and at most one confirmation review of the fixes.

User proposal: 5 exchanges for thinking stages; one review for delivery. Decided: 5 is a ceiling, not a target (a recorded Feature Plan converged after 2 reviews); delivery allows 2, because a single review leaves the fixed code unconfirmed.

## Current behavior

- The Reviewer audits the Producer's artifact and diff; alternative designs go to notes, not findings (`prompts.py` reviewer rules), so no Reviewer forms its own solution.
- Producer and Reviewer never talk directly. Orch adjudicates; only `accepted` (blocker or major) findings reach the Producer, which answers `fixed` or `not-fixed` with a rationale. The next Reviewer sees that rationale (`engine._reviewer_prompt`) but can only answer `resolved` or `open`.
- `max_reviews` is global (project value 3); `[stages.*]` and `[experts.*]` accept only `skill`, `producer` and `reviewer` (`config.STAGE_KEYS`).
- **Defect:** after review 1 the prompt still invites excess caused by the latest change, but `engine._ingest_review` demotes every finding that is neither a blocker nor a regression, so that excess never reaches Orch.
- Delivery Producers may delegate (`40.feature-delivery` Delegation), and its checkpoint text says a checkpoint "hands off to a new Producer session", although `checkpoint_session = "resume"` keeps the session.

## Decisions

- **D1 Per-stage settings.** `[stages.<stage>]` and `[experts.<skill>]` may also set `max_reviews` (integer) and `thinking` (boolean); a global `thinking` defaults to `false`. Precedence is expert > stage > global (there is no start flag for these); settings are frozen at `start` and shown per stage in `status`. `feature-delivery` is never a thinking run: a delivery table rejects `thinking = true` and a global `true` does not apply to it. With `segment_review`, a `feature-delivery` override must still cover `max_segment_reviews + final_review_reserve`. Missing keys keep current behavior. Template: `feature-map`, `feature-plan` and `experts.simplification-review` set `thinking = true, max_reviews = 5`; `feature-delivery` sets `max_reviews = 2`.
- **D2 Independent draft.** With `thinking` and `--first produce`, a `draft` phase runs the Reviewer first and serially (it shares the work tree with the Producer, so a parallel run would trip the write guard). The draft prompt gives the request and upstream sources, no diff, and asks for a short outline: approach, key decisions, open questions. The draft is stored in run state, never sent to the Producer, and does not count toward `max_reviews`. Review 1 resumes the same Reviewer session and compares the artifact with its draft. `--first review` has no blind draft; the CLI reports it skipped. The draft uses the review write guard, and Orch sees its `open_questions`, never its approach, so a user question is relayed and answered through `note` before the Producer runs.
- **D3 Approach gaps.** New category `approach-gap`, valid only in thinking runs, for a material difference between two workable approaches. New disposition `respond`, valid only for `approach-gap`: it reaches the Producer like `accepted`, but the Producer may `adopt` or `rebut` with a rationale instead of `fixed`/`not-fixed`. A responded item never blocks `independently-passed`, including on the last revision; an unanswered one counts as `not-fixed`. `accepted` keeps its meaning and blocker/major rule.
- **D4 Two-way challenge.** `earlier_results` items gain a required `rationale` string (may be empty for `resolved`). It is stored on the finding, shown to Orch, and given to the Producer with the next accepted or responded item. An item the Reviewer keeps open after a rebuttal goes to Orch, which decides; there is no free agent chat and no mechanical stalemate rule.
- **D5 Delivery review.** Review 1 is the full code and business review. Review 2 confirms the fixes and may raise a missed blocker, a regression, or excess introduced by the fixes. The delivery Reviewer prompt adds a complexity lens: report code more complex than the Plan requires as `excess` only when it names a smaller design that meets the same constraints. The delivery Producer prompt forbids delegating implementation. When the budget ends with accepted findings open, the existing Orch finalization stays; the run ends `completed-by-orchestrator`, not `independently-passed`.
- **D6 Simplification review.** No new native stage. Interviews stay in the interactive session; Orch starts `general --skill simplification-review` only for a batch whose questions are answered, and stops the run if a new user question appears.

## Steps

| Step | Change | Focused tests |
|---|---|---|
| 10 | Fix the demotion: after review 1 keep blockers, regressions and `excess`; demote the rest. | excess, regression and minor after review 1, for final and segment scopes |
| 20 | D1: config validation and freezing of `max_reviews` and `thinking` per stage and expert; template values; saved-state normalization. | precedence run > expert > stage > global; invalid types rejected; legacy config and legacy saved state unchanged |
| 30 | D2: `draft` phase, draft schema and prompt, storage, session resume into review 1, skip for `--first review`, recovery restores `draft`. | Producer prompt never contains the draft; draft excluded from budget; failure in `draft` recovers to `draft` |
| 40 | D3 and D4: `approach-gap`, `respond`, `adopt`/`rebut`, `rationale` in `earlier_results`; adjudication checks; auto mode escalates `approach-gap` to Orch. | `respond` rejected outside thinking and for other categories; rebutted item kept open goes to Orch; responded item allows `independently-passed`; rationale reaches Producer |
| 50 | D5: delivery prompts (complexity lens, no delegation, confirmation scope). | prompt text per mode; non-thinking runs keep current prompts |
| 60 | Documents: `SKILL.md` (thinking runs, `respond`, delivery budget), `references/expert-exploration.md` or `SKILL.md` for D6, `config.example.toml`, `40.feature-delivery` checkpoint wording ("the same or a new Producer session, as the run configures") and "no implementation delegation within cross-agent", `skills/coding/README.md` if public capability changes. | `SKILL.md` stays within its 2,500-word core |

Each Step runs only its focused tests. After Step 60, run the full suite once:

```powershell
python -m unittest discover -s skills/coding/cross-agent/scripts/tests
```

There is no local cross-agent regression eval; report that. Then one read-only review of the final diff by `codex:gpt-6.1-sol:high`, at most one round; fixes follow in this session.

## Must stay the same

Existing configs and saved runs behave as before; finding IDs `R<n>-<nnn>`; Orch is the only adjudicator outside `auto`; Reviewers stay read-only and never delegate; segment review, reserve and budget-change rules; trust-boundary protections are never `excess`.

## Not in scope

Deployment to `~/.claude/skills` and `~/.agents/skills` (after acceptance, through `skill-deployment`), commits, model defaults, a native `simplification-review` stage, parallel draft execution.

## Close

When every Step passes, promote D1–D6 into `SKILL.md`, its references and `config.example.toml` as current rules, then delete this Plan and name the verifying revision in the commit.
