---
name: stage-team
description: "Act as the Lead of formal development: run each item (a Feature, a design) through plan and delivery stages in stage sessions, workflow runs or role subagents, with independent reviews by other models and status kept in STATUS.md and report files. Invoke explicitly, by name, to set up (stage-team init), run, resume or hand off this workflow. Do not use for a one-off consult or review by another model (use the cli-worker Skill), notebooks, analyses or prototypes, or a small edit the session can do directly."
---

# Stage Team

Use this Skill only when the user names it or continues a sequence the user
authorized. A `.stage-team/config.yaml` in the repository, or a request that
only mentions a review, Codex or another model, is not that authorization.

You are the **Lead**. You talk with the user, decide, and keep the context small.
With stage sessions there are two Lead levels (Stage Sessions, Leads); "the
Lead" of a stage session is its Feature Lead. With workflow runs there is one
(Workflow Runs).
Hands-on work goes to delegates; reviews go to independent sessions. The
project's lifecycle Skills (product-brief, functional-spec, architecture-design,
feature-map, feature-plan, feature-delivery) still own what each artifact must
contain; this Skill owns only who does the work and how it is checked.

## When To Delegate

Stay in the Lead for discussion, decisions, and small edits. Delegate only when
the work needs heavy reading, writing or executing an artifact, or several
rounds of execution. Do not open a delegate for every user message.

## Roles

| Role | Who | Does |
|---|---|---|
| Lead | this session; with stage sessions a top Lead per delivery map and a Feature Lead session per item | brief, decisions, adjudication, STATUS.md |
| Role delegate | Claude subagent (Agent tool), a stage session (`delegation: session`) or the units of a workflow run (`delegation: workflow`); model from config | owns the thinking for one stage: design, acceptance; may do the work itself (`executor: self`) |
| Executor | the role delegate, a nested Claude subagent it starts, or a CLI worker (Workers) | writes and runs the artifact |
| Reviewer (lens) | fresh session, read-only: nested subagent or CLI worker | `business` (plays every role in the persona file in turn) `engineering` (technical, tests and corner cases, clarity) or `complexity` (business and code complexity, unneeded code, over-engineering) |

Role delegates can start nested subagents; use a CLI worker only for another
provider. Continue a live role delegate with SendMessage instead of starting a
new one. A role delegate's memory is not durable: its conclusions live in the
artifacts it writes and in its report.

Subagent delegates do not write report or status files (the harness refuses
them). They return the report as text; the Lead saves it where the brief says
and writes STATUS.md. Stage sessions write their own report file (Stage
Sessions, Report). Artifacts named in the brief (notebook, plan, code) stay
writable.

## Fixed Rules

1. **One writer at a time.** The brief names the writer and its writable paths.
   Reviewers run read-only (`codex exec -s read-only`, `claude -p` with
   `--permission-mode plan`). A review applies to the revision it read; a later
   edit to reviewed content voids that acceptance. Closeout bookkeeping after
   the reviewed revision (the status row, recorded results, retiring the plan,
   the report) does not, nor does a meaning-preserving prose edit by the
   doc-polish subagent, nor an accepted `simplify` edit of the general review
   or a behavior-preserving fix its correctness round asks for (the affected
   checks and that round cover them; Stage Sessions, General review); the
   report names both the reviewed and the closeout SHA. Splitting a plan Step
   without changing its outcomes, dependencies or acceptance keeps the plan
   review; a change to the plan's design does not, and a correctness round
   covers it before the Steps that depend on it (Slice review).
2. **Authorization does not grow through delegation.** A delegate never widens
   scope, adds requirements, or changes an authoritative input to pass a check.
3. **Bounded retries.** Reviews are capped per lens and stage (Stage
   Sessions, Review count; default 3) and workers by
   `limits.worker_timeout_minutes` (default 30). Before any retry,
   inspect the partial work. Stop orphaned workers before ending the stage.
4. **Persona output is questions, not requirements.** The business lens returns
   candidate questions and risks; material ones go to the user. Ordinary
   implementation judgment is not escalated. The persona file follows the
   `product-brief` Skill's `references/persona.md`: roles may be inferred from
   located product evidence, statements about a role need a source, and the
   Lead never writes it from knowledge the user has not given.
5. **Workers go through cli-worker; close what you open.** Every CLI worker
   is started, watched and stopped with the `cli-worker` Skill's scripts and
   its state table, never by a direct or background `codex exec`, with the
   additions in Workers. Close workers with `Stop-Worker.ps1` when the stage
   ends, fails, or is cancelled, and confirm no process of the run is left
   (cli-worker, Known Limits). The report lists what was closed.
6. **Results have a state:** `done-reviewed`, `done-unreviewed` (with who waived
   review and their words), `incomplete`, `blocked`, or `failed`.
7. **Reviewers are peers.** Writer and reviewer each judge the evidence; a
   finding is a proposal, not an instruction, and neither side defers to the
   other's authority or manufactures disagreement. The writer's side owns the
   technical decision (Review Discussion); findings never widen scope or
   authorization.

## Procedure

1. **Read config and status.** Read `.stage-team/config.yaml` (example:
   [assets/config.example.yaml](assets/config.example.yaml)) and the status file (`status_path`, default `STATUS.md`) if
   present. Missing config: use the example defaults for this run, say so,
   and mention `stage-team init` (Init).
2. **Write the brief** from [assets/brief.template.md](assets/brief.template.md):
   goal, sources, outputs and writable paths, writer, acceptance, stopping
   point, lenses, limits. The brief is the delegate's only context; point to
   files instead of pasting them.
3. **Update STATUS.md** (stage started, owner) before launch.
4. **Launch the role delegate** with the brief and the lifecycle Skill it must
   load. Its first step is the brief's environment check (required tools and
   packages); a missing one is reported, not installed. If it uses a CLI
   worker, it follows Workers and records the worker's run name and session
   id.
5. **Reviews.** For each lens in `review_lenses`, the role delegate starts a
   fresh read-only session with the artifact path, the brief, and (business)
   the persona file. It settles the findings as Review Discussion says. Skip
   reviews only if config says `[]` or the user waived them for this stage.
Steps 6 to 8 are the subagent path; stage sessions and workflow runs report
and ask as their sections say.

6. **Delegate report** (≤ 300 words, returned as text): result state, artifact
   paths, per-finding disposition (dispositions live only here), open questions
   for the user, worker run names and session ids, workers stopped.
7. **Adjudicate.** Read the report. Open the artifact only where a finding or a
   user question needs it, and only that part.
8. **Save and close.** Save the report if the brief asks for a file, check that
   no worker the stage started is still running, update STATUS.md, then tell the user the outcome and any questions in
   their language.

## Review Discussion

Every review, in every lens and delegation mode, is a discussion between
peers (Fixed Rules 7).

1. **Answer.** The writer assesses each finding on its own: accept (a short
   reason and the action), counter-propose (the alternative and its
   tradeoff) or disagree (evidence: `path:line`, a test, a counterexample
   run). Disputed fixes wait until the discussion settles.
2. **Check first.** When a fact is disputed, the writer first runs a cheap
   check that tells the positions apart (the reviewer stays read-only); a
   check settles only what it distinguishes.
3. **Exchange.** When every finding is plainly accepted, no reply is sent.
   Findings not plainly accepted go back in one reply to the
   same reviewer conversation (a CLI worker: `Start-Worker.ps1 -ResumeFrom`;
   a subagent: its continuation), which answers each: accept, counter or
   hold. At most two exchanges per round; stop earlier when settled or when
   neither side adds evidence, a materially different proposal or a
   distinguishing check. Exchanges belong to their round: they are not
   reviews and get no new retry; inspecting an implemented fix is a new
   counted review.
4. **Adjudicate.** A dispute still open goes to the owning Lead, which
   decides from the governing contract, both positions and the evidence,
   never a finding's label or either side's confidence. A stage session
   sends one bounded request (the finding, both positions, the requirement,
   checks and results, the open point) and keeps the claim. An established
   violation is fixed; a contradicted, unsupported or out-of-scope finding is
   closed with its reason; acceptance that stays unproven stays open and
   stops dependent work. Only a business or authorization decision goes to
   the user (Questions).
5. **Record.** Each finding's disposition with its reason, and the exchange
   runs, go in the plan's review line (stage sessions) or the delegate's
   report (subagent path).

## Stage Sessions

With `delegation: session`, each stage of an item (a Feature's plan, its
delivery, its general review) runs in its own session instead of a role
subagent, so each Lead's context stays small and the user can open and steer
any session directly.

- **Leads.** The **top Lead** (one per delivery map, for example an MVP)
  runs the map's rows in order, one at a time, when the user authorized
  that, and holds one line per item in STATUS.md. For the first row that is
  not done it starts a **Feature Lead** session (config role `feature-lead`)
  under the Start rule below, with a brief from
  [assets/feature-lead.template.md](assets/feature-lead.template.md) instead
  of the stage-session template and with `pending launch: <item> lead`, then
  `active: <feature lead id>`, and starts nothing else until that Feature
  Lead's report. A Feature Lead takes no claim and writes only STATUS.md and
  its briefs and report under `.stage-team/`. It first aligns the item's
  scope with the user (what is in and out, with one concrete example) and
  puts the agreed scope in the plan session's brief, which records it in the
  documents that own it. It then runs config `sequence` for its item (plan,
  one or more delivery sessions, general review) as the Lead of those stage
  sessions and copies each stage report's `handoff` into the next brief.
  While a Feature Lead is active only it writes STATUS.md: its item's lines
  and its own `pending launch`/`active` lines for stage sessions. To end, it
  finishes its STATUS.md lines, then writes its report file
  `.stage-team/reports/<item>-feature-<own id>.yaml` (Report) last and
  writes nothing after it; that file hands STATUS.md back to the top Lead.
  Only stage sessions own the checkout claim. Without a `feature-lead` role
  in config one Lead does both levels.
- **Replacing a Lead.** A child finds its current Lead in STATUS.md
  (`lead:` for a Feature Lead, `feature lead:` for a stage session), not
  only in its brief, and sends its report notice and any `cleanup pending`
  there. When a Feature Lead's session has ended without its report,
  STATUS.md returns to the top Lead: it writes `pending launch: <item> lead`
  and starts a replacement even while a stage claim is live (the claim
  belongs to the stage session, which keeps running). A replacement top Lead
  first messages an active Feature Lead, which writes the new `lead:` in
  STATUS.md; otherwise a replacement Lead writes its own id there. It then
  messages each live child
  it finds (`active:` lines, the claim) with that id, and recovers from
  STATUS.md, the claim (a `cleanup_pending` entry included) and the report
  files before any launch (Start: a new Lead resolves a pending line).

- **Identity.** Every session takes its own id from the host's self lookup
  (Claude Desktop: `get_session` with `self`), never from a parent, a brief
  path or a transcript file name. The Lead records its id in STATUS.md
  (`lead:`) and in each brief.
- **Start.** Before starting a stage session the Lead writes `pending launch:
  <item> <stage>` in STATUS.md; it starts nothing else while a launch is
  pending or a claim is live, except a replacement Feature Lead (Replacing a
  Lead). It starts the stage session with the host's
  session tool (or asks the user to open one when the host has none): fresh
  context, the shared checkout (no worktree), the stage role's `model` **and
  `effort`** from config, passed explicitly (an omitted effort is inherited
  from the starting session), and a brief from
  [assets/stage-session.template.md](assets/stage-session.template.md) that
  carries the role's `brief` from config and the previous stage report's
  `handoff` (Report). A host may refuse a child a model or
  effort above the Lead's own (Claude Desktop's `start_session` does): the
  Lead then starts the child at its own and raises it (`set_session_model`,
  `set_session_effort`) before the go-ahead; the child's first turn
  (identity, sources, claim) runs before that. A host that cannot raise or
  confirm it is a mismatch. Then
  it reads the child's actual model and effort back: a match replaces the
  pending line with `active: <child id>` and the Lead tells the child to
  proceed; a mismatch stops the child and goes to the user. The verified
  `active:` line is the durable go-ahead: a waiting child proceeds on the
  Lead's message or on finding that line. The pending line stays until the
  host confirms a failure or STATUS.md records the child; a new Lead resolves
  it from the claim (the child's id) or the host's session list, does the
  model and effort check itself, writes `active:` and messages the child, and
  asks the user when neither shows the child. A host may refuse the start
  itself (Claude Desktop refuses `start_session` in a turn that a child's
  message or report began): this is not a failure. The Lead keeps the pending
  line, offers the same launch the host's way (Claude Desktop: a proposal
  card), and tells the user in one line to start it or reply `continue`. On
  `continue` it starts the session as above; a session the user started from
  the card it resolves like a new Lead (session list, model and effort check,
  `active:`). It never ends that turn without saying what waits on the user.
  One
  stage session runs at a time; while it runs the Leads touch nothing in
  the checkout except STATUS.md (STATUS.md). The handoff is
  files and git only, so any host that can start a session or a CLI can be
  the Lead.
- **Stages and context budget.** Plan, delivery and general review are
  separate sessions; a stage session does only its named item and stage,
  then returns. A delivery session never plans to hand over half a slice
  (Delivery schedule): before it starts a slice it checks that the slice's
  estimate (each Step's edits and checks, the slice review and its fixes)
  fits between an upper bound of its current size and
  `limits.context_hard_k` (default 450K), keeping about 30K for closeout.
  The bound is the last Context guard note plus 50K (notes come at every
  50K); without the hook, about 100K of startup plus the measured or
  estimated cost of each Step done. If it does not fit, the session first
  shortens the slice to the Steps that fit, or splits the unstarted Step in
  the plan and makes its first part the slice; when not even that fits, it
  returns at the current slice boundary. It rechecks before each further
  Step of the slice; when a Step cost more than estimated, it ends the slice
  after the Step in progress (shortened slice: commit and slice review),
  and when the slice review no longer fits either, it hands over with the
  slice committed and `next: slice review`, which the next session runs
  before any new Step. Past `limits.context_budget_k` (default 350K) it
  starts a slice only while its target is unfinished or at most one slice
  plus the integration review remain, and only when the check passes. Past
  the hard limit it starts nothing new and finishes the Step in progress,
  which the check sized to fit. Plan and review sessions ignore the soft limit;
  past the hard limit they end after the current unit or review round. Every
  session waits only for a reviewer already running, within its timeout; a
  worker whose cleanup it cannot confirm keeps the claim in place. No rule
  prevents a crash, the host's own context limit or a failure inside a
  Step: the session, or after a crash the next one from the claim and the
  dirty diff, records the unfinished Step or slice in the plan and the next session
  reconciles it first (`ended_at: interrupted`).
- **Delivery schedule.** Each new session rereads the same sources (often
  100K or more), so the Feature Lead fills as few delivery sessions as fit.
  It proposes the slices in each delivery brief and revises them after each
  report without asking the user (it asks only for scope, limits or
  authorization); the delivery session owns the runtime boundaries within
  that scope and its capacity: it may shorten, split or regroup slices and
  says so in its report. The Lead reads the plan report's `step_sizes`
  (rough `S`/`M`/`L` from the changed areas, the tests moved and the new
  mechanisms; they guide scheduling, not slice boundaries), the plan's Step
  table (another plan section only when a scheduling or recovery decision
  needs it) and each delivery report.
  - **Slices.** A slice is normally one or two coherent Steps that end green
    together, more when they repeat a pattern already reviewed; it closes
    under Slice commits and Slice review. A slice of small Steps that later
    Steps do not build on may defer its review to a named later review (the
    next slice's, or the integration review); a deferral moves with its
    destination when slices change.
  - **New patterns first.** A Step that introduces a new or risky mechanism
    or pattern gets its first instance as a slice of its own, reviewed
    before the pattern is repeated; repetitions of a reviewed pattern stay
    grouped; the brief
    names the split and the delivery session writes it in the plan first.
  - **Tests moved.** For a Step that moves or retires tests, the plan records
    the old cases and assertions with their destinations or the reason for
    retirement; the delivery session updates the destinations as built.
  - **Documents.** Each Step makes the document edits its change owns, so
    its slice review reads them; the last Step keeps only whole-item checks
    and cross-document consistency. The plan session lays Steps out that
    way.
  - **Re-slicing.** From each report's `steps_done`, its slice review
    results and its `handoff` notes on Steps that cost more than estimated:
    revised estimates and slices, design changes, and after blocking
    findings a change that fits their cause.

  The Feature Lead keeps the current schedule on its item's STATUS.md line
  (`slices: 10 | 20 | 30 | 40a | 40b-50 | 60 >70 | 70`, `>70` = review
  deferred to slice 70).
- **Slice commits.** Before the first delivery session the Feature Lead
  settles the commit policy, asking the user only when the project's
  instructions do not settle it. Preferred: each green slice is committed
  locally (never pushed), so reviews, the next session and recovery read
  commit ranges. With commits deferred, each slice review reads every
  item change since the base (tracked and untracked, a snapshot hash in the
  review line) with later Steps pending, and the finished implementation is
  committed before the integration review, so the integration and general
  reviews read commits. A policy that forbids every commit cannot complete
  the item; the Lead says so before delivery.
- **Slice review.** One correctness round with the delivery template in
  its slice form on the slice's diff: from the last slice review's reviewed
  SHA (the item's base for the first) to the slice commit, so fixes awaiting
  verification are read too; later Steps are pending; the writer pauses
  while it runs. Its findings are settled (Review Discussion), then the
  accepted fixes are applied, checked and committed before the next slice.
  A fix that replaces a mechanism, changes the implementation of a rule that
  other code or later Steps rely on (comparison, ordering, key identity,
  units, time boundaries) or changes the design or a contract gets a
  re-review round in the slice before dependent Steps (Fixed Rules 1); other
  fixes are recorded as awaiting verification for the next review. Rounds
  count per slice against `limits.max_slice_reviews` (default 2), apart from
  `max_reviews`; limits are ceilings, and a follow-up round verifies fixes
  and the behavior they affect. A required re-review with no round left is
  a Question (one more round, or a waiver) before dependent Steps. The
  plan's review line names the slice's Steps, the round, the reviewed SHA or
  snapshot and the fixes awaiting verification. A finding that shows the
  plan's design wrong for later Steps is fixed in the plan when it stays in
  scope (Fixed Rules 1), otherwise it is a Question. A slice review that
  does not fit the session runs first in the next one, before any new Step.
- **Delivery.** The integration review closes delivery: the correctness lens
  with [assets/review-delivery.template.md](assets/review-delivery.template.md)
  in its integration form, against `max_reviews`, once every Step and the
  item's checks are done. The last slice review carries it when it runs
  after that point (one invocation, counted once, against `max_reviews`);
  otherwise it runs on its own. It reads slice-reviewed code for how the
  Steps fit together (contracts across Steps, end-to-end gates, document
  consistency, open slice findings) and, in full, the commits no slice
  review read and the fixes awaiting verification. Without a slice review
  that read a commit, it is a full correctness review of the whole diff.
  Follow-up rounds verify its fixes under the same count; closeout
  bookkeeping and the final polish need none (Fixed Rules 1). Then it
  returns `done-reviewed` without closing the item: the status row and the
  plan stay open for the general review.
- **General review.** A fresh session (stage `feature-review`) checks code,
  design, complexity and over-engineering, and document readability, in this
  order: (1) the `complexity` lens with
  [assets/review-complexity.template.md](assets/review-complexity.template.md)
  on the whole item diff; `simplify` is advice, only `blocking` gates: the
  lens accepts the item once no `blocking` finding is open, and a fix for a
  `blocking` finding gets a re-review by that lens; (2) it applies the
  `simplify` findings it accepts, rebuts the rest in the plan, and reruns the checks the edits affect; (3) when its edits touched
  code, tests or config, a correctness round with the stage's
  `correctness_lens` and the delivery template on the diff since the
  delivery's reviewed SHA (further rounds only to verify its own fixes); a
  finding that needs a behavior change returns `incomplete` with
  `next: delivery`, and the Lead starts a delivery session, then the review
  again, keeping each stage's review counts; (4) last, once no review is
  left, with `doc_polish` in the stage: one nested Claude subagent (the
  `doc_polish` executor's model, Sonnet by default; never a CLI worker)
  with a brief from [assets/doc-polish.template.md](assets/doc-polish.template.md)
  edits wording only in the documents the item changed, at their final
  text; the session reads its diff, runs the document checks and commits
  it; (5) closeout: the status row (`verified`), the plan's retirement, the
  report.
- **Continuation.** On `incomplete`, once the matching report exists and the
  claim is released, the Lead starts the next session of the same item and
  stage from the plan without asking (or, for `next: delivery` from the
  general review, a delivery session); that is not a next stage. It asks the
  user only for `blocked` or `failed` after the allowed retry; a stage
  session asks the user its own questions (Questions).
- **Context guard.** On a Claude Code host the project installs
  [scripts/context_guard.py](scripts/context_guard.py) as a `PostToolUse`
  hook; it reads both limits from the project config and the context size
  from the transcript, and tells the session its size at every multiple of
  50K up to the hard limit (the one past the soft limit says so), and after
  every tool call past the hard limit; after a compaction it counts again.
  Its notes cite this section instead of restating it. Change the limits only in the
  config. Hosts without hooks fall back to `limits.max_steps_per_session`
  Steps per session, also under the capacity check.
- **Output hygiene.** Read files by range or search, not whole; run builds
  and tests with minimal verbosity and read only failures and the summary;
  read a reviewer's `-o` file, never its log; never paste a large output twice.
  Never overlap a build and a test run in the shared checkout (they lock each
  other's outputs).
- **Work.** The stage session does the work itself (no role subagent; the
  doc-polish subagent is the one exception), starts the stage's reviewers
  through the scripts with a prompt from the review template of its lens
  ([plan](assets/review-plan.template.md),
  [complexity](assets/review-complexity.template.md),
  [delivery](assets/review-delivery.template.md)), never written from memory,
  answers each finding, commits when the project authorizes it, and updates
  the delivery status the project keeps (for example its Feature Map row).
- **Waiting.** After starting a worker, run `Wait-Worker.ps1 -Name <run>` as
  a background command before ending the turn; the host wakes the session
  when it returns. Act on each state as Workers says.
- **Review count.** `limits.max_reviews` counts completed reviews (slice
  rounds follow Slice review). A retry
  after an execution failure (crash, hang, timeout) does not count. After
  each completed round the plan gets one line per lens: run name, reviewed
  SHA, completed count, retries used (a retry is written there before it
  starts), open findings, next action. A new
  session continues from that line and keeps the counts. A fix made after the
  last allowed review is committed; the stage session asks the user to waive
  its review or allow one more review (Questions). A waiver ends
  `done-unreviewed` with the open fix named and the user's words.
  Non-blocking findings left at the limit are listed in the plan.
- **Claim.** The stage session first takes its own id (Identity), then writes
  the claim file (`claim_path`) before any edit or worker: item, stage,
  branch, the item's base SHA (kept across sessions of the item), its own
  session id, start time, the brief's and plan's repo-relative paths, last
  checkpoint, worker run names. It waits for the Lead's go-ahead (its message,
  or `active: <own id>` in STATUS.md) before
  editing project files or starting workers. It adds a worker's run name
  before starting it; a slice or checkpoint commit carries the plan's current
  position, then `last_checkpoint` names that SHA. A stage session that ends
  a turn while the claim still names it is still running (it may wait on a
  reviewer or on the user's answer): the Lead waits for its report and
  starts nothing else. On a `cleanup pending` message, or a
  `cleanup_pending` entry in a live claim that it has not answered (Report),
  the Lead
  writes it in STATUS.md, does the cleanup check (cli-worker, Known Limits),
  writes the cleanup receipt in STATUS.md and clears that run record with
  `Stop-Worker.ps1 -ClearHash`, then tells the stage session to finish its
  closeout or its retry, handling any result the receipt shows first; a replacement Lead
  continues from the receipt. A claim whose session has ended but whose
  report file (same session id) exists belongs to a finished run: the Lead
  deletes the claim and uses the report. Any other claim whose session has
  ended belongs to an interrupted run (a pending cleanup or an open Question
  included): stop its live workers with `Stop-Worker.ps1` (a run already
  `done` needs no stop), reconcile commits after `last_checkpoint` and the
  named run records with the plan's position and review lines, then recover
  from the claim, the plan, git history and the dirty diff.
- **Questions.** The user opens a stage session to talk to it directly, so
  the stage session asks the user its questions itself, and only those
  whose answer changes scope, an authoritative contract, limits or
  authorization: one that crosses items or changes the delivery map (scope,
  order, impact on delivered work), an extra review round, waiving review
  for `done-unreviewed`, a push. It decides ordinary implementation details
  within those bounds and records the material ones in the plan. A
  question is a Question in the plan, citing the sources checked and with a
  concrete example, never a Decision. A known question is asked before the
  Step it blocks starts. The session first finishes every Step that does
  not depend on it, then asks and waits for the answer, claim in place,
  whatever its context size (waiting adds no context). It writes the
  question and the answer in the plan (the user's words for an
  authorization answer), records the decision in the document that owns
  it, commits, and closes the Question with that commit; it sends the Lead
  nothing per question (the report lists the decisions).
- **Messages to the Lead.** Only the final report, the `cleanup pending`
  message (Report) and an adjudication request (Review Discussion).
- **Report.** A small structured report; details stay in the plan and git,
  which survive the session and travel to other machines (`.stage-team/` may
  be excluded from git). To end, the stage session confirms each worker it
  started is final and no process of it is left (cli-worker, Known Limits). If
  it cannot confirm that, it keeps the claim, adds `cleanup_pending: <run,
  what is left>` to it, writes no report file, sends the Lead a `cleanup
  pending` message with the same text, and waits for the Lead (Claim), so a
  report file always means confirmed cleanup. Otherwise it writes the report
  to `.stage-team/reports/<item>-<stage>-<session id>.yaml`, `<stage>` being
  the config stage key as everywhere in claims, STATUS.md and reports (UTF-8,
  written to a temporary name and renamed), deletes the claim, then returns
  the same text. The Lead reads the report that matches
  the item, stage and child id it started, never just the newest file, and
  writes STATUS.md from it.

  ```yaml
  item: F30
  stage: feature-delivery
  session: <stage session id>
  result: done-reviewed   # done-unreviewed | incomplete | blocked | failed
  reviewed_sha: <sha>
  closeout_sha: <sha>     # or checkpoint_sha for incomplete
  reviews: {engineering: 1, slice: 4}   # completed reviews per lens in this stage; slice rounds apart
  steps_done: {40: ~100, 50: null}   # delivery: rough context growth per Step from the guard's notes; null when not attributable
  ended_at: done          # delivery: done | target | soft | hard | interrupted
  # plan: step_sizes: {10: S, 20: L, 30: M}; suggested slices and splits go in handoff
  next: none              # or the next step, decision or gate that waits
  evidence: <plan path or commit>
  decisions: [Q1 <sha>, Q2 <sha>]   # questions the user decided, with their commits
  handoff: |              # a few lines for the next stage's brief, or none
    Step 30 touches PlanBuilder: run Osdc.Core.Tests in full.
    Reviewer: check the NULL rule of watermark_utc.
  ```

  The Lead copies `handoff` verbatim into the next stage's brief (for
  example plan to delivery: risks, notes on step order, test classes to run
  in full, what the reviewer should look at); its plan reading follows
  Delivery schedule. A Feature Lead ends the same way with
  `.stage-team/reports/<item>-feature-<own id>.yaml`: `stage: feature`, the
  result of the item, `closeout_sha`, the stage report files it used, `next`,
  `evidence`, the `decisions` that change the map or another item, and a
  `handoff` for later items; the top Lead reads only that file.

  The project's own status (for example a Feature Map row `verified`) stays
  separate from this result. Briefs, handoff notes and reports live in
  `.stage-team/`; status, claim, brief and report files are written as UTF-8
  (the host's file tools, or an explicit encoding in a shell).

## Workflow Runs

With `delegation: workflow`, each stage of an item runs as one Workflow tool
run of [assets/workflows/stage-run.js](assets/workflows/stage-run.js): fresh
agents (units) each do one bounded part of the stage (a plan, a slice, the
integration review, the general review, its closeout), the script starts an
adjudicator for disputes and the doc-polish agent, and stops at a Question,
`blocked`, `failed` or the unit cap. The Lead is woken by the run's completion
notice, writes the report and STATUS.md from the returned JSON, asks the user
the questions, and starts the next run under config `sequence` without
asking. Read [references/workflow-mode.md](references/workflow-mode.md)
before the first run: it holds the Lead's steps, the run arguments, the unit
rules (which Stage Sessions rules apply) and the preflight.

## STATUS.md

A navigation and recovery index, subordinate to plans and decision documents.
Template: [assets/STATUS.template.md](assets/STATUS.template.md). Target ≤ 1000
words; compress finished items to one line with a link, but never drop unique
evidence or unresolved items to meet the target. One Lead writes it at a
time (Stage Sessions, Leads and Replacing a Lead). The writer records its own id (`lead:` or `feature lead:`), before a launch
(`pending launch`), after the start check (`active`), on each report (from
the matching report file), after an
interruption or decision, and at a handoff. A saved session id does not mean
a live process. A new session reads STATUS.md first.

## Workers

CLI workers use the `cli-worker` Skill, installed beside this one: its
[scripts](../cli-worker/scripts/), its
[states, flags and Known Limits](../cli-worker/references/cli.md). That Skill
knows nothing of stages; this Skill adds:

- **Start.** Pass `-LogDir <config log_dir>` (default `.stage-team/logs`) and
  `-Visibility <config visibility>`, and the executor's model and effort from
  config. Name runs `<item>-<stage>-review-<n>`, a slice round
  `<item>-<stage>-slice-<first Step>-<round>`, a discussion reply
  `<review run>-reply-<n>` (names are unique on the machine). The prompt comes from the lens's review template, whose ending
  line the default `-RequirePattern` accepts.
- **`done`** of an initial review or of an implemented-fix verification
  counts as a review (Stage Sessions, Review count); a discussion reply
  counts only toward its round's exchanges (Review Discussion). **`invalid`**
  is a malformed result: no silent retry; report it (a stage session ends
  `failed` with the log path in its report).
- **Execution failures** (`failed`, `stalled`, `overdue`): each review round
  has at most one retry, whatever failed; a failed launch and the stall of
  its retry together use it. Write the retry in the plan's review line
  before starting it. With the retry used, report it the same way.
- **Unconfirmed cleanup** (`cleanup: unconfirmed`, `stop overdue`,
  `unreadable`, `runner gone`, or `busy` that does not clear), and a
  `stopped` run the stage session did not stop to retry: no retry; follow
  Stage Sessions, Report (`cleanup pending`) and Claim.
- **Logs.** A worker log is the CLI's full output, read only by status
  checks and failure diagnosis, never for the answer. When the item ends
  `verified`, the Feature Lead runs `Clear-WorkerLogs.ps1 -Name '<item>-*' -LogDir
  <log_dir>` before its report (no item id is another's followed by `-`): it deletes the logs of the item's `done` runs and keeps
  answers and records; logs of other runs stay, and the report's `evidence`
  names them for the user.
- **Visibility.** Config `visibility: window|log`: `window` (default) shows
  each worker in a console window titled `cli-worker: <run>`; `log` runs it
  hidden. Answers are `<log_dir>/<run>.out.md`; the user can run
  `Get-WorkerStatus.ps1` to see every worker on the machine. Nested Claude
  subagents have no window; their progress shows in the host app.

## Init

Only when the user asks for `stage-team init` (setting this workflow up for a
project). It writes setup files only and starts no item.

1. Read `AGENTS.md`, the delivery map, the Testing Strategy if present, an
   existing `.stage-team/config.yaml`, and the runbook `AGENTS.md` routes (by
   default `docs/delivery-runbook.md`).
2. Ask, in one message and each with a concrete example, only what those
   files do not answer: `delegation` (`session` when one item's delivery will
   not fit one session's context, `workflow` on a Claude Code host with the
   Workflow tool when stages should chain without a session per stage, else
   `subagent`), the roles' and
   executors' models and efforts, the lenses per stage, the branch and
   commit-subject prefix, and whether config `sequence` may run stages
   without asking.
3. For each missing file, fill its template with the answers
   ([config](assets/config.example.yaml),
   [runbook](assets/runbook.template.md)), keeping the two consistent (the
   same delegation, stages, lenses and prefix; checks taken from the
   commands `AGENTS.md` lists as verified), show it, and write it on the
   user's OK.
4. Never edit an existing config or runbook: report how it differs from the
   template and the answers (a missing key, a runbook step the delegation
   mode contradicts).
5. Report, without doing them: whether `AGENTS.md` needs a route to the
   runbook or the Feature workflow profile (the `coding-agent-instructions`
   Skill owns that edit), whether `.stage-team/` should be kept out of git,
   and, on Claude Code with `delegation: session`, the `PostToolUse` hook
   for [scripts/context_guard.py](scripts/context_guard.py) in the user's
   local settings.

Init stops after that report.

## Stop

Stop after step 8 (with stage sessions: after checking the stage session's
report; with workflow runs: after reading the run's result). Do not start
the next stage without the user's go-ahead, unless the
user authorized a sequence: config `sequence` lists the stages the Lead (with
two levels, the Feature Lead) runs for each item in order without asking (for
example plan, delivery, general review); Stage Sessions, Continuation covers
`incomplete`, `blocked` and `failed`. The top Lead starts the next item's Feature Lead
only when the user authorized running the map's rows in order.
