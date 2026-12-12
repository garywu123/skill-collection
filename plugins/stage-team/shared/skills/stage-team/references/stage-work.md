# Stage Work

Rules for whoever does a stage's work: a workflow unit, a stage session or a
role subagent. "The writer" is that delegate; "the Lead" is whoever started
it. The stage's brief names the item, the stage, the writable paths and the
reviewers.

## Plan

- **Contract first.** Scope as the Lead agreed it, acceptance, the undecided
  business rules (`semantics`: rule, sources, alternatives, example,
  proposal) and the Step outline, before the Steps are detailed.
- **Steps.** Lay Steps out so that:
  - **New patterns first.** A Step that introduces a new or risky mechanism
    gets its first instance as a slice of its own, reviewed before the
    pattern is repeated; repetitions of a reviewed pattern stay grouped.
  - **Tests moved.** For a Step that moves or retires tests, the plan records
    the old cases and assertions with their destinations or the reason for
    retirement; delivery updates the destinations as built.
  - **Documents.** Each Step makes the document edits its change owns, so its
    slice review reads them; the last Step keeps only whole-item checks and
    cross-document consistency.
- **Sizes.** Return rough `step_sizes` (`S`/`M`/`L` from the changed areas,
  the tests moved and the new mechanisms) and suggested slices in `handoff`.
  They guide scheduling, not slice boundaries.

## Delivery

- **Slices.** A slice is normally one or two coherent Steps that end green
  together, more when they repeat a reviewed pattern. The writer may
  shorten, split or regroup the brief's slices and says so. A slice of small
  Steps that later Steps do not build on may defer its review to a named
  later review (the next slice's, or the integration review); a deferral
  moves with its destination.
- **Slice commits.** Preferred: each green slice is committed locally (never
  pushed), so reviews and recovery read commit ranges. With commits
  deferred, each slice review reads every item change since the base
  (tracked and untracked, a snapshot hash in the review line), and the
  finished implementation is committed before the integration review. A
  policy that forbids every commit cannot complete the item; say so before
  delivery.
- **Slice review.** One correctness round with
  [review-delivery.template.md](../assets/review-delivery.template.md) in its
  slice form, on the diff from the last slice review's reviewed SHA (the
  item's base for the first) to the slice commit, so fixes awaiting
  verification are read too; later Steps are pending; the writer pauses
  while it runs. Findings are settled (SKILL.md, Review Discussion), then
  accepted fixes are applied, checked and committed before the next slice. A
  fix that replaces a mechanism, changes a rule other code or later Steps
  rely on (comparison, ordering, key identity, units, time boundaries), or
  changes the design or a contract gets a re-review round before dependent
  Steps; other fixes are recorded as awaiting verification. Rounds count per
  slice against `limits.max_slice_reviews`. A required re-review with no
  round left is a Question. A finding that shows the plan's design wrong for
  later Steps is fixed in the plan when it stays in scope, otherwise it is a
  Question. The plan's review line names the slice's Steps, the round, the
  reviewed SHA or snapshot and the fixes awaiting verification.
- **Integration review.** It closes delivery: the correctness lens with the
  delivery template in its integration form, against `max_reviews`, once
  every Step and the item's checks are done. It reads slice-reviewed code for
  how the Steps fit together (contracts across Steps, end-to-end gates,
  document consistency, open slice findings) and, in full, the commits no
  slice review read and the fixes awaiting verification; without slice
  reviews it is a full review of the whole diff. Then return
  `done-reviewed` without closing the item: the status row and the plan stay
  open for the general review.

## General Review

A fresh writer (stage `feature-review`), in this order:

1. The `complexity` lens with
   [review-complexity.template.md](../assets/review-complexity.template.md) on
   the whole item diff. `simplify` is advice; only `blocking` gates, and a fix
   for a `blocking` finding gets a re-review by that lens.
2. Apply the `simplify` findings you accept, rebut the rest in the plan, and
   rerun the checks the edits affect.
3. When those edits touched code, tests or config, one correctness round
   with the stage's `correctness_lens` on the diff since the delivery's
   reviewed SHA. A finding that needs a behavior change returns `incomplete`
   with `next: delivery`.
4. Last, with `doc_polish` in the stage: a fresh delegate with the polish
   model (never a CLI worker), briefed from
   [doc-polish.template.md](../assets/doc-polish.template.md), edits wording
   only in the documents the item changed; read its diff, run the document
   checks and commit it.
5. Closeout: the status row (`verified`), the plan's retirement, the result.

## Review Count

`limits.max_reviews` counts completed reviews per lens and stage; a retry
after an execution failure does not count. After each round the plan gets
one line per lens: run name, reviewed SHA, completed count, retries used (a
retry is written there before it starts), open findings, next action. A new
writer continues from that line. A fix made after the last allowed review is
committed, and the writer asks for a waiver or one more review (a Question).
A waiver ends `done-unreviewed` with the open fix and the user's words.

## Work

- Do the work yourself; start reviewers through `cli-worker` with a prompt
  from the lens's template ([plan](../assets/review-plan.template.md),
  [complexity](../assets/review-complexity.template.md),
  [delivery](../assets/review-delivery.template.md)), filled in, never
  written from memory.
- Commit when the brief authorizes it and update the delivery status the
  project keeps (for example its Feature Map row).
- **Output hygiene.** Read files by range or search, not whole; run builds
  and tests with minimal verbosity and read only failures and the summary;
  read a reviewer's answer file, never its log. Never overlap a build and a
  test run in the shared checkout.
- **Recovery.** A writer that finds unfinished work (a dirty diff, a commit
  after the plan's position) reconciles it with the plan first.
