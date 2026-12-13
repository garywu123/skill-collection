# Session Mode

With `delegation: session`, each stage of an item (plan, delivery, general
review) runs in its own session, so each Lead's context stays small and the
user can open and steer any session directly. Only hosts whose `host.md`
supports this mode use it.

## Leads

- **Top Lead and Feature Lead.** The top Lead (one per delivery map) runs the
  map's rows in order, one at a time, when the user authorized that, and holds
  one line per item in STATUS.md. For the first row not done it starts a
  Feature Lead session (config role `feature-lead`) under Start below, with a
  brief from [feature-lead.template.md](../assets/feature-lead.template.md),
  and starts nothing else until that Feature Lead's report. Without a
  `feature-lead` role one Lead does both levels.
- **Feature Lead.** It takes no claim and writes only STATUS.md and its briefs
  and report under `.stage-team/`. It aligns scope first (SKILL.md, Gates 1),
  then runs its item's sequence (SKILL.md, Stop) as the Lead of those stage
  sessions, copying each stage report's `handoff` into the next brief. While
  it is active only it writes STATUS.md. To end, it finishes its STATUS.md
  lines, then writes `.stage-team/reports/<item>-feature-<own id>.yaml` last;
  that file hands STATUS.md back to the top Lead.
- **Replacing a Lead.** A child finds its current Lead in STATUS.md (`lead:`
  or `feature lead:`), not only in its brief. When a Feature Lead ended
  without its report, the top Lead writes `pending launch: <item> lead` and
  starts a replacement even while a stage claim is live. A replacement Lead
  writes its own id, messages each live child (`active:` lines, the claim),
  and recovers from STATUS.md, the claim and the report files before any
  launch.

## Identity and Start

- **Identity.** Every session takes its own id as `host.md` says, never from
  a parent, a brief path or a transcript file name, and records it in
  STATUS.md and each brief.
- **Start.** Before starting a stage session the Lead writes `pending launch:
  <item> <stage>` in STATUS.md; it starts nothing else while a launch is
  pending or a claim is live. It starts the session the host's way (or asks
  the user to open one): fresh context, the shared checkout, the stage role's
  model from config passed explicitly, and a brief from
  [stage-session.template.md](../assets/stage-session.template.md) with the
  role's `brief` and the previous report's `handoff`. It reads the child's
  actual model back: a match replaces the pending line with `active: <child
  id>` and the Lead tells the child to proceed; a mismatch stops the child
  and goes to the user. A host that refuses the start is not a failure: keep
  the pending line, offer the start the host's way, and tell the user what
  waits on them. One stage session runs at a time; while it runs the Leads
  touch nothing in the checkout except STATUS.md.

## Stages and Context Budget

A stage session does only its named item and stage, then returns. Before it
starts a slice it checks that the slice's estimate (Steps, slice review and
fixes) fits between an upper bound of its current size and
`limits.context_hard_k` (default 450K), keeping about 30K for closeout. The
bound comes from the host's context notes (`host.md`); without them, about
100K of startup plus the cost of each Step done, and at most
`limits.max_steps_per_session` Steps. If it does not fit, it shortens or
splits the slice, or returns at the current slice boundary. Past
`limits.context_budget_k` (default 350K) it starts a slice only while its
target is unfinished or at most one slice plus the integration review
remain. Past the hard limit it starts nothing new. A session that ends
mid-Step records it in the plan (`ended_at: interrupted`), and the next one
reconciles it first.

## Delivery Schedule

The Feature Lead fills as few delivery sessions as fit. It proposes the
slices in each delivery brief from the plan report's `step_sizes` and
revises them after each report without asking the user, and keeps the
schedule on its item's STATUS.md line (`slices: 10 | 20 | 30 >70 | 70`, `>70`
= review deferred to slice 70). Before the first delivery session it settles
the commit policy (stage-work.md, Slice commits), asking only when the
project's instructions do not settle it.

## Continuation

On `incomplete`, once the matching report exists and the claim is released,
the Lead starts the next session of the same item and stage without asking
(for `next: feature-delivery` from the general review, a delivery session). It asks
the user only for `blocked` or `failed` after the allowed retry. A stage
session asks the user its own questions (SKILL.md, Questions), finishing
every independent Step first and waiting with the claim in place; it sends
the Lead nothing per question.

## Claim

The stage session first takes its id, then writes the claim file
(`claim_path`) before any edit or worker: item, stage, branch, the item's
base SHA, its session id, start time, the brief's and plan's paths, last
checkpoint, worker run names. It waits for the Lead's go-ahead (its message,
or `active: <own id>` in STATUS.md) before editing or starting workers. A
session whose turn ended while the claim names it is still running. On a
`cleanup pending` message or entry, the Lead writes it in STATUS.md, does the
cleanup check (workers.md), writes the receipt and tells the session to
continue. A claim whose session ended with its report file belongs to a
finished run: delete it and use the report. Any other ended claim is an
interrupted run: stop its live workers, reconcile commits after
`last_checkpoint` with the plan, then recover.

## Report

Messages to the Lead are only the final report, `cleanup pending` and an
adjudication request (one bounded request: the finding, both positions, the
requirement, checks, the open point). To end, the session confirms every
worker it started is final and cleaned up; otherwise it keeps the claim,
adds `cleanup_pending`, sends `cleanup pending` and waits. Then it writes
`.stage-team/reports/<item>-<stage>-<session id>.yaml` (UTF-8, temporary name
then rename), deletes the claim and returns the same text:

```yaml
item: F30
stage: feature-delivery
session: <stage session id>
result: done-reviewed   # done-unreviewed | incomplete | blocked | failed
reviewed_sha: <sha>
closeout_sha: <sha>     # or checkpoint_sha for incomplete
reviews: {integration: 1, slice: 4}   # rounds per review kind; the plan has models, exchanges and usage
steps_done: {40: ~100, 50: null}   # delivery: rough context growth per Step, or null
ended_at: done          # delivery: done | target | soft | hard | interrupted
next: none
evidence: <plan path or commit>
decisions: [Q1 <sha>]
metrics: {active_min: 42, wait_min: 9, lead_usage: unknown, reviewer_usage: unknown, user_interventions: 1}
handoff: |
  Step 30 touches PlanBuilder: run Osdc.Core.Tests in full.
```

The Lead reads the report matching the item, stage and child id it started,
never just the newest file, and copies `handoff` verbatim into the next
brief. The project's own status (a Feature Map row) stays separate.
