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
- **Sizes.** Return rough `step_sizes` (`S`/`M`/`L`) and suggested slices in `handoff`.
  They guide scheduling, not slice boundaries.
- **Plan review.** The stage's review kind (normally `planning`) reviews the
  written artifact once (Reviews); later rounds only verify blocking fixes.
  When the stage's `review` also names a `structural` kind, a `heavy` item
  whose plan names a distinct risk for a second reviewer uses it instead; the
  plan's review line says which kind and why. The same applies to every document
  stage (Product Brief, Functional Specification, Architecture Design,
  Feature Map): the artifact is that document, its criteria the owning
  Skill's `references/review-criteria.md`.

## Reviews

Config `reviews` defines review kinds; a stage's `review` names the kind for
each of its reviews (`planning` for document and plan stages; `slice` and
`integration` for delivery; `general` and `correctness` for the general
review). A kind maps each role to an ordered list of configured workers.

- **Resolve.** For each role take the first worker whose vendor differs from
  the writer's and that no earlier role of the same review took while another
  qualified worker remains; across roles prefer workers of different
  vendors. Resolve the whole panel before starting it, keep the result for
  the stage, and record each reviewer's model and effort. A change of
  config, writer model or availability is resolved again and reported; never
  fall back to another worker silently during a review.
- **Prompt.** One prompt per reviewer from
  [review.template.md](../assets/review.template.md), with the role's section
  of [review-roles.md](../assets/review-roles.md) and, for documents and
  plans, the owning lifecycle Skill's `references/review-criteria.md`, each
  copied verbatim, never written from memory. Name the recorded bounds the
  reviewer must check against.
- **Panel round.** Start every reviewer of the round, wait for all, then run
  Review Discussion (SKILL.md): one ledger, the exchanges below, verification
  of accepted fixes by impact. A new full round follows only a rewrite of the
  artifact.
- **Sessions.** A review subject is one artifact in one stage: the document
  or plan, one slice, the integration diff, the general review, the
  correctness diff. Later runs of a reviewer on the same subject (exchanges,
  verification, later rounds) resume its previous run (`-ResumeFrom`) with a
  prompt from
  [review-exchange.template.md](../assets/review-exchange.template.md). A new
  subject starts a fresh session; so does the same subject after a rewrite of
  the artifact, a change of resolved worker, or a last run whose context
  (else total, cli-worker `usage`) exceeded `limits.reviewer_context_k` K
  tokens, with the full review template and the ledger as `Earlier rounds`.
- **Exchange.** While a finding is countered, disagreed or held, or its
  accepted remedy is disputed or adds a mechanism, resume each reviewer that
  raised or disputes it with the ledger rows changed since its last reply;
  the writer answers each new counter or hold. Limits are Review Discussion's
  (SKILL.md), with the kind's `max_exchanges`, else `limits.max_exchanges`;
  an answered argument is not new evidence.
- **Missing bounds.** A `question` about a missing business bound is never
  exchanged: record it as a Question marked `user` (SKILL.md, Questions,
  Gate 4); a withdrawal without a source or the user's answer leaves it open.
- **Usage.** The stage result's `reviewer_usage` adds up each reviewer
  session: the last run's total for agy and Codex (a resumed run reports the
  whole conversation), the sum of its runs for claude.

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
- **Slice review.** For each slice before the last that the profile's
  `slice_review` selects (else every one; integration reads the last), one
  round of the `slice` review kind (role `rigor`,
  code, slice form), on the diff from the last slice review's reviewed SHA (the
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
  reviewed SHA or snapshot and the fixes awaiting verification, besides the
  Review Count fields.
- **Integration review.** The `integration` review kind
  (role `rigor`, code, integration form), against `max_reviews`, once
  every Step and the item's checks are done. It reads slice-reviewed code for
  how the Steps fit together and, in full, the commits no
  slice review read and the fixes awaiting verification; without slice
  reviews it is a full review of the whole diff. When delivery is the item's
  last stage, continue with General Review (from step 2 when the simplicity
  checks were folded in); otherwise return
  `done-reviewed` without closing the item.

## General Review

A fresh writer (stage `feature-review`, or the delivery writer when delivery
is the last stage), in this order:

1. The `general` review kind (role `simplicity`, code) on the whole item
   diff, with the plan's `Non-goals and precision` and the recorded bounds as
   its sources. `simplify` is advice; only `blocking` gates, and its fix is
   verified by impact (SKILL.md, Review Discussion).
2. Apply the `simplify` findings you accept, rebut the rest in the plan, and
   rerun the checks the edits affect.
3. When those edits touched code, tests or config, one round of
   `feature-review`'s `correctness` kind (role `rigor`, code, correctness
   form) on the diff since the last reviewed SHA. A finding that needs a
   behavior change returns `incomplete` with `next: feature-delivery`, or, when
   delivery closes out, is fixed there and verified by impact.
4. Last, with `doc_polish` configured and only when a review flagged
   readability: a
   fresh delegate with the polish model (never a CLI worker), briefed from
   [doc-polish.template.md](../assets/doc-polish.template.md), edits wording
   only in the documents the item changed; read its diff, run the document
   checks and commit it.
5. Closeout (Profiles).

**Folded general review.** With profile `general: folded`, the integration
review also carries the `simplicity` checks in the same reviewer's prompt,
and the general review is only steps 2 to 5. When the combined scope does not
fit one bounded review, keep them separate.

## Profiles

Values of config `profiles` and `row_kinds` (SKILL.md, Stop):

- `sequence`: the stages that run. Without `feature-plan` the map row is the
  instruction; without `feature-review` delivery closes out, using
  `feature-review`'s review kinds and `doc_polish`.
- `slice_review`: `none`, `new_mechanism` (only a slice introducing a
  mechanism later Steps build on), or `stateful_or_new_mechanism` (also a
  slice changing persistent state such as schema, retention or progress).
- `integration: none`: no slice, integration or general review; an
  independent review only of a deletion whose ownership is uncertain.
- `general`: `folded` or `separate`.

A non-code row has no plan and records its review line in the stage
result. A `design` row uses its owning Skill's stage review and closes there
after its document checks; the design documents stay. A `light` cleanup gets
one review of `stages.feature-plan.review`'s `planning` kind instead of code
reviews, against its owning Skill's criteria, else the sources it documents;
a `mechanical` one gets none unless it deletes material of uncertain
ownership.

**Closeout** belongs to the last stage: apply the accepted fixes, complete
any required independent verification, record the results and, when
`feature-delivery` allows it, mark the row `verified` and retire the plan;
otherwise keep both and report what remains.

## Review Count

Round limits follow Gate 5 (SKILL.md); exchanges, verification replies and
retries after an execution failure do not count. After each round the plan gets one line per reviewer: role,
run name and session, reviewed SHA, completed count, retries used (a retry
is written there before it starts), open findings, next action; model,
effort, exchanges and token usage go in the stage result. A new
writer continues from that line. A fix made after the last allowed review is
committed and verified by impact (SKILL.md, Review Discussion); when it needs
independent verification and the raiser's one reply does not accept it, the
writer asks for a waiver or one more review (a Question).
A waiver ends `done-unreviewed` with the open fix and the user's words.

## Work

- Do the work yourself; start reviewers through `cli-worker` with prompts
  built as Reviews says.
- Commit when the brief authorizes it and update the delivery status the
  project keeps (for example its Feature Map row).
- **Output hygiene.** Read files by range or search, not whole; run builds
  and tests with minimal verbosity and read only failures and the summary;
  read a reviewer's answer file, never its log. Never overlap a build and a
  test run in the shared checkout.
- **Recovery.** A writer that finds unfinished work (a dirty diff, a commit
  after the plan's position) reconciles it with the plan first.
