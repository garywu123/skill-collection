---
name: stage-team
description: "Act as the Lead of formal development: run each item (a Feature, a design) through plan and delivery stages in stage sessions or role subagents, with independent reviews by other models and status kept in STATUS.md and report files. Invoke explicitly, by name, to set up, run, resume or hand off this workflow. Do not use for a one-off consult or review by another model (start that CLI worker directly), notebooks or prototypes, or a small edit the session can do directly."
---

# Stage Team

Use this Skill only when the user names it or continues a sequence the user
authorized. A `.stage-team/config.yaml` in the repository, or a request that
only mentions a review, Codex or another model, is not that authorization.

You are the **Lead**. You talk with the user, decide, and keep the context small.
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
| Lead | this session | brief, decisions, adjudication, STATUS.md |
| Role delegate | Claude subagent (Agent tool), or a stage session when config says `delegation: session`; model from config | owns the thinking for one stage: design, hypotheses, acceptance; may do the work itself (`executor: self`) |
| Executor | the role delegate, a nested Claude subagent it starts, or a CLI worker (`codex exec`) | writes and runs the artifact |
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
   doc-polish subagent; the report names both the reviewed and the closeout
   SHA.
2. **Authorization does not grow through delegation.** A delegate never widens
   scope, adds requirements, or changes an authoritative input to pass a check.
3. **Bounded retries.** At most `limits.max_reviews` reviews per lens and stage
   (default 3: the first review and up to 2 re-reviews) and
   `limits.worker_timeout_minutes` per worker (default 30). Before any retry,
   inspect the partial work. Stop orphaned workers before ending the stage.
4. **Persona output is questions, not requirements.** The business lens returns
   candidate questions and risks; material ones go to the user. Ordinary
   implementation judgment is not escalated. The persona file follows the
   `product-brief` Skill's `references/persona.md`: roles may be inferred from
   located product evidence, statements about a role need a source, and the
   Lead never writes it from knowledge the user has not given.
5. **Start through the scripts, close what you open.** Every CLI worker is
   started with `scripts/Start-Worker.ps1`, never by a direct or background
   `codex exec` (an open stdin makes Codex wait silently). The start check and
   every later state are handled as the state table in
   [references/cli.md](references/cli.md) says, including the one retry.
   `scripts/Get-WorkerStatus.ps1` is the only progress source, and
   `scripts/Wait-Worker.ps1` (run in the background) the way to wait. Close
   workers with `scripts/Stop-Worker.ps1` (whole process tree, PID checked
   against its start time) when the stage ends, fails, or is cancelled, and
   confirm no process of the run is left (cli.md, Known Limits). The report
   lists what was closed.
6. **Results have a state:** `done-reviewed`, `done-unreviewed` (with who waived
   review and their words, or `waiver: pending` until the user answers),
   `incomplete`, or `failed`. Analysis conclusions are
   `supported`, `refuted`, or `inconclusive`, each with its evidence location.

## Procedure

1. **Read config and status.** Read `.stage-team/config.yaml` (example:
   [assets/config.example.yaml](assets/config.example.yaml)) and the status file (`status_path`, default `STATUS.md`) if
   present. Missing config: use the example defaults and say so.
2. **Write the brief** from [assets/brief.template.md](assets/brief.template.md):
   goal, sources, outputs and writable paths, writer, acceptance, stopping
   point, lenses, limits. The brief is the delegate's only context; point to
   files instead of pasting them.
3. **Update STATUS.md** (stage started, owner) before launch.
4. **Launch the role delegate** with the brief and the lifecycle Skill it must
   load. Its first step is the brief's environment check (required tools and
   packages); a missing one is reported, not installed. If it uses a CLI
   worker, it follows [references/cli.md](references/cli.md) and records the
   worker's session id and PID.
5. **Reviews.** For each lens in `review_lenses`, the role delegate starts a
   fresh read-only session with the artifact path, the brief, and (business)
   the persona file. It answers each finding with fix or a reasoned rebuttal
   citing the plan or brief. Skip reviews only if config says `[]` or the user
   waived them for this stage.
6. **Delegate report** (≤ 300 words, returned as text): result state, artifact
   paths, per-finding disposition (dispositions live only here), open questions
   for the user, worker session ids, closed worker PIDs.
7. **Adjudicate.** Read the report. Open the artifact only where a finding or a
   user question needs it, and only that part.
8. **Save and close.** Save the report if the brief asks for a file, check that
   no worker the stage started is still running, update STATUS.md, then tell the user the outcome and any questions in
   their language.

## Stage Sessions

With `delegation: session`, each stage of a long delivery (for example a
Feature's plan, then its delivery) runs in its own session instead of a role
subagent, so the Lead's context stays small and the user can open and steer
the stage directly.

- **Identity.** Every session takes its own id from the host's self lookup
  (Claude Desktop: `get_session` with `self`), never from a parent, a brief
  path or a transcript file name. The Lead records its id in STATUS.md
  (`lead:`) and in each brief.
- **Start.** Before starting a stage session the Lead writes `pending launch:
  <item> <stage>` in STATUS.md; it starts nothing else while a launch is
  pending or a claim is live. It starts the stage session with the host's
  session tool (or asks the user to open one when the host has none): fresh
  context, the shared checkout (no worktree), the stage role's `model` **and
  `effort`** from config, passed explicitly (an omitted effort is inherited
  from the starting session), and a brief from
  [assets/stage-session.template.md](assets/stage-session.template.md) that
  carries the role's `brief` from config. A host may refuse a child a model or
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
  asks the user when neither shows the child. One
  stage session runs at a time; while it runs the Lead touches nothing in
  the checkout except STATUS.md, which only the Lead writes. The handoff is
  files and git only, so any host that can start a session or a CLI can be
  the Lead.
- **Stages and context budget.** Plan and delivery are separate sessions.
  A plan session ignores the soft limit. A delivery session works through
  plan steps; at a step boundary past `limits.context_budget_k` (default
  350K) it continues only when at most one step plus the review phases
  remain, otherwise it commits, writes the next step as the plan's current
  position and returns `incomplete`; the Lead starts the next delivery
  session from the plan. Past `limits.context_hard_k` (default 450K) any
  stage session starts no new work: it writes the unfinished unit and any
  partial edits in the plan, and the next session reconciles them before it
  resumes. A session that reaches the budget during the review phases ends
  after the current review round or phase, and the next delivery session
  continues from the plan.
- **Delivery review phases.** After the last step and the item's checks, the
  same delivery session runs, in this order: (1) the `complexity` lens, when
  the stage lists it, with
  [assets/review-complexity.template.md](assets/review-complexity.template.md);
  each `simplify` finding is applied or rebutted in the plan, and the checks
  the edits affect run again; `simplify` is advice, only `blocking` gates;
  (2) the correctness lens loop with
  [assets/review-delivery.template.md](assets/review-delivery.template.md) on
  the whole diff, so every code change is reviewed for correctness last;
  (3) with `doc_polish` in the stage, one nested subagent with a brief from
  [assets/doc-polish.template.md](assets/doc-polish.template.md) edits
  wording only in the documents the item changed, and the session reads its
  diff and commits it; (4) closeout. A stage session does only its
  named item and stage, closeout included, then returns. At the hard limit it
  waits only for a reviewer already running, within its timeout; a worker
  whose cleanup it cannot confirm keeps the claim in place for recovery.
- **Continuation.** On `incomplete`, once the matching report exists and the
  claim is released, the Lead starts the next session of the same item and
  stage from the plan without asking; that is not a next stage. It asks the
  user only for `blocked`, `failed` after the allowed retry, a question the
  stage session routed to it (Questions), or a review limit reached with open
  fixes.
- **Context guard.** On a Claude Code host the project installs
  [scripts/context_guard.py](scripts/context_guard.py) as a `PostToolUse`
  hook; it reads both limits from the project config, reads the context size
  from the transcript and injects the stop instruction, so the session does
  not have to judge its own size. Change the limits only in the config. Hosts
  without hooks fall back to `limits.max_steps_per_session`.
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
- **Waiting.** After starting a worker, run `scripts/Wait-Worker.ps1 -Name
  <run>` as a background command before ending the turn; the host wakes the
  session when it returns. A quiet log alone is not a stall; act on each
  state as the state table in [references/cli.md](references/cli.md) says.
- **Review count.** `limits.max_reviews` counts completed reviews. A retry
  after an execution failure (crash, hang, timeout) does not count. After
  each completed round the plan gets one line per lens: run name, reviewed
  SHA, completed count, retries used (a retry is written there before it
  starts), open findings, next action. A new
  session continues from that line and keeps the counts. A fix made after the
  last allowed review is committed and reported `done-unreviewed` with the
  open fix named and `waiver: pending`; the Lead asks the user to waive it or
  allow one more review. Non-blocking findings left at the limit are listed
  in the plan.
- **Claim.** The stage session first takes its own id (Identity), then writes
  the claim file (`claim_path`) before any edit or worker: item, stage,
  branch, the item's base SHA (kept across sessions of the item), its own
  session id, start time, the brief's and plan's repo-relative paths, last
  checkpoint, worker run names. It waits for the Lead's go-ahead (its message,
  or `active: <own id>` in STATUS.md) before
  editing project files or starting workers. It adds a worker's run name
  before starting it; a checkpoint commit carries the plan's current
  position, then `last_checkpoint` names that SHA. A stage session that ends
  a turn while the claim still names it is still running (it may wait on a
  reviewer or on the user's answer): the Lead waits for its report and
  starts nothing else. On a `cleanup pending` message (Report) the Lead
  writes it in STATUS.md, checks for the run's processes and stops any it
  finds, writes the cleanup receipt and clears that run record (cli.md,
  Known Limits), then tells the stage session to finish its closeout or its
  retry, handling any result the receipt shows first; a replacement Lead
  continues from the receipt. A claim whose session has ended but whose
  report file (same session id) exists belongs to a finished run: the Lead
  deletes the claim and uses the report. Any other claim whose session has
  ended belongs to an interrupted run (a pending cleanup or an open Question
  included): stop its live workers with `Stop-Worker.ps1` (a run already
  `done` needs no stop), reconcile commits after `last_checkpoint` and the
  named run records with the plan's position and review lines, then recover
  from the claim, the plan, git history and the dirty diff.
- **Questions.** A rule or value the sources do not give is a Question in
  the plan, citing the sources checked and with a concrete example, never a
  Decision. The stage session first finishes every step that does not depend
  on it, then asks the user directly in its own session and waits for the
  answer, claim in place. It writes the user's answer into the document that
  owns it, commits it, closes the plan's Question with that commit, and sends
  the Lead one line through the host's session messaging (for example `F33 Q1
  decided by the user, see <sha>`); the Lead records it in STATUS.md. Two
  kinds go to the Lead instead, who asks the user and answers the stage
  session: a question that crosses items or changes the delivery map (scope,
  order, impact on delivered work), and one that changes authorization (an
  extra review round, waiving review for `done-unreviewed`, a push); the
  Lead records each such question and its answer in STATUS.md by item and
  question id (`F33 Q2`). The plan's Question says whom the session asked
  (the user or the Lead). Past the context budget it does not wait: it
  returns `incomplete` with the Question open, and the next session of the
  item asks the user again or, for a Lead question, takes the answer from
  STATUS.md or waits for it there.
- **Report.** A small structured report; details stay in the plan and git,
  which survive the session and travel to other machines (`.stage-team/` may
  be excluded from git). To end, the stage session confirms each worker it
  started is final and no process of it is left (cli.md, Known Limits). If
  it cannot confirm that, it keeps the claim, writes no report file, sends
  the Lead a `cleanup pending` message naming the run and what is left, and
  waits for the Lead (Claim), so a report file always means confirmed
  cleanup. Otherwise it writes the report
  to `.stage-team/reports/<item>-<stage>-<session
  id>.yaml` (UTF-8, written to a temporary name and renamed), deletes the
  claim, then returns the same text. The Lead reads the report that matches
  the item, stage and child id it started, never just the newest file, and
  writes STATUS.md from it.

  ```yaml
  item: F30
  stage: delivery
  session: <stage session id>
  result: done-reviewed   # done-unreviewed | incomplete | blocked | failed
  reviewed_sha: <sha>
  closeout_sha: <sha>     # or checkpoint_sha for incomplete
  reviews: {plan: 1, delivery: 3}
  next: none              # or the next step, decision or gate that waits
  evidence: <plan path or commit>
  ```

  The project's own status (for example a Feature Map row `verified`) stays
  separate from this result. Briefs, handoff notes and reports live in
  `.stage-team/`; status, claim, brief and report files are written as UTF-8
  (the host's file tools, or an explicit encoding in a shell).

## STATUS.md

A navigation and recovery index, subordinate to plans and decision documents.
Template: [assets/STATUS.template.md](assets/STATUS.template.md). Target ≤ 1000
words; compress finished items to one line with a link, but never drop unique
evidence or unresolved items to meet the target. Only the Lead writes it:
its own id (`lead:`), before a launch (`pending launch`), after the start
check (`active`), on each report (from the matching report file), after an
interruption or decision, and at a handoff. A saved session id does not mean
a live process. A new session reads STATUS.md first.

## Visibility

Config `visibility: window|log`. `window` (default): each CLI worker runs in
its own console window titled `stage-team: <stage>-<role>` and prints
`STEP n/N: ...`; the window closes when the worker exits, and its final answer
is in the `-o` file. `log`: run hidden. Both write
`.stage-team/logs/<stage>-<role>.log` and a run record under
`%LOCALAPPDATA%\stage-team\runs\`, which `Get-WorkerStatus.ps1` reads; the
user can run it too to see every worker on the machine. Commands are in
[references/cli.md](references/cli.md). Nested Claude subagents have no window;
their progress shows in the host app.

## Stop

Stop after step 8 (with stage sessions: after checking the stage session's
report). Do not start the next stage without the user's go-ahead, unless the
user authorized a sequence: config `sequence` lists the stages the Lead runs
for each item in order without asking (for example plan, then delivery); it
still stops for `blocked`, `failed`, a Lead question or a review limit
reached with open fixes. Continuing the same item and stage after
`incomplete` needs none (Stage Sessions, Continuation).
