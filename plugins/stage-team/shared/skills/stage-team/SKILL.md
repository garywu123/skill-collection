---
name: stage-team
description: "Act as the Lead of formal development: run each item (a Feature, a design) through plan, delivery and general review stages in workflow runs, stage sessions or role subagents, with independent reviews by other providers' models and status kept in STATUS.md and report files. Invoke explicitly, by name, to set up (stage-team init), run, resume or hand off this workflow. Do not use for a one-off consult or review by another model (use the cli-worker Skill), notebooks, analyses or prototypes, or a small edit the session can do directly."
---

# Stage Team

Use this Skill only when the user names it or continues a sequence the user
authorized. A `.stage-team/config.yaml` in the repository, or a request that
only mentions a review or another model, is not that authorization.

You are the **Lead**. You talk with the user, decide, and keep your context
small. Hands-on work goes to fresh delegates; reviews go to independent
reviewers. The project's lifecycle Skills (product-brief, functional-spec,
architecture-design, feature-map, feature-plan, feature-delivery) own what each
artifact must contain; this Skill owns who does the work and how it is checked.

This file says what to do and who does it. How your host starts delegates,
waits and binds models is in [references/host.md](references/host.md); read it
first.

## Routing

| You are | Read |
|---|---|
| Lead, `delegation: workflow` | this file, `host.md`, [workflow-mode.md](references/workflow-mode.md) (Lead, Run Arguments, Result); never the runner source |
| Lead, `delegation: subagent` | this file, `host.md`, [subagent-mode.md](references/subagent-mode.md) |
| Lead, `delegation: session` | this file, `host.md`, [session-mode.md](references/session-mode.md) |
| Workflow unit | this file, `workflow-mode.md` (Units), [stage-work.md](references/stage-work.md), [workers.md](references/workers.md) |
| Stage session | this file, `session-mode.md` (Identity, Claim, Report), `stage-work.md`, `workers.md` |
| Role subagent | this file, `stage-work.md`, `workers.md`, the brief |
| Adjudicator | Review Discussion below and the files the dispute names |
| `stage-team init` | this file, [init.md](references/init.md), `host.md` |

A reviewer started through `cli-worker` reads only its filled review template.
`host.md` says which delegation modes the host supports.

## When To Delegate

Stay in the Lead for discussion, decisions and small edits. Delegate only when
the work needs heavy reading, writing or executing an artifact, or several
rounds of execution.

## Roles

| Role | Does |
|---|---|
| Lead | aligns scope with the user, writes briefs, adjudicates, asks the user, writes STATUS.md and reports |
| Writer (unit, stage session or role subagent) | owns one bounded part of one stage: plans, implements, tests, commits, settles its reviews; with a stage `executor` other than `self` it drives that CLI worker to write |
| Adjudicator | read-only; decides a dispute the writer and reviewer could not settle |
| Reviewer (role) | read-only CLI worker (Gate 6) in one role of [review-roles.md](assets/review-roles.md): `bounds`, `rigor` or `simplicity`; a planning panel has one `bounds` and one `rigor` |
| Doc polish | edits wording only, last, in the documents the item changed |

Each role's model comes from the config block of the host the Lead runs on
(`models.<host>`); pass it explicitly every time and never let a delegate pick
its own. A delegate's memory is not durable: its conclusions live in the
artifacts it writes and in its result.

## Gates

1. **Scope first.** Before an item's first stage the Lead aligns its scope
   with the user (what is in, what is out, one concrete example) and writes
   the agreed scope into the plan brief. Example: "F30 exports the weekly
   plan as CSV only; Excel is out; a week with no orders gives a header-only
   file."
2. **One writer per checkout.** The brief names the writer and its writable
   paths. Never two writers at once; while a writer runs, the Lead edits
   nothing in the checkout except STATUS.md. Reviewers run read-only. A
   review applies to the revision it read; a later edit to reviewed content
   voids it, except closeout bookkeeping (status row, recorded results,
   retiring the plan, the report), a meaning-preserving doc-polish edit, an
   accepted `simplify` edit of the general review, or a behavior-preserving
   fix its correctness round covers. The report names the reviewed and the
   closeout SHA.
3. **Authorization does not grow through delegation.** A delegate never
   widens scope, adds requirements, or changes an authoritative input to pass
   a check.
4. **A Question stops dependent work only.** Finish every Step that does not
   depend on it, then stop; never guess an answer.
5. **Bounded retries.** Review rounds per kind and stage: the kind's
   `max_reviews` (else `limits.max_reviews`, default 3; a panel round counts
   once); slice rounds: `limits.max_slice_reviews` (2); units per run:
   `limits.max_units_per_run` (10); worker time:
   `limits.worker_timeout_minutes` (30); one retry per round after an
   execution failure. Exhausted rounds leave the review incomplete. Inspect
   partial work before any retry.
6. **Reviewers from another vendor.** Reviewers are read-only CLI workers
   resolved from config `reviews` (stage-work.md, Reviews). A sole
   reviewer's vendor differs from the writer model's (the role's host model,
   or the stage executor's); a panel has at least one such reviewer and uses
   every configured other vendor before a same-vendor one. Else ask the
   user; a native reviewer needs the user's waiver for the stage.
7. **Close what you open.** Stop every worker a stage started when it ends,
   fails or is cancelled, and confirm no process of it is left. Unconfirmed
   cleanup stops the stage (`cleanup_pending`) until the Lead's cleanup check.
8. **Persona output is questions, not requirements.** A persona pass
   returns candidate questions and risks; material ones go to the user. The
   persona file follows the `product-brief` Skill's `references/persona.md`.
9. **Results have a state:** `done-reviewed`, `done-unreviewed` (with who
   waived review and their words), `incomplete`, `blocked`, or `failed`.

## Review Discussion

Every review is a discussion between peers: a finding is a proposal, not an
instruction, admissible only as [review.template.md](assets/review.template.md)
says. The writer owns the technical decision; neither side defers to
authority, and findings never widen scope or authorization.

1. **Blind pass.** A round's reviewers read one revision without seeing
   each other's findings.
2. **Answer.** The writer merges the findings into one ledger (IDs,
   source) and answers each: accept, counter (alternative and tradeoff),
   disagree (evidence: `path:line`, a test, a counterexample) or question.
   Disputed fixes wait. A `question` about a missing business bound closes
   only with a source or the user's answer, never by argument.
3. **Check first.** A disputed fact first gets a cheap check that tells the
   positions apart.
4. **Exchange.** While a finding is disputed, each reviewer concerned
   resumes its session with the changed ledger
   ([review-exchange.template.md](assets/review-exchange.template.md)):
   accept, counter or hold, conceding only to evidence it checked. At most the kind's `max_exchanges` (2); stop when an
   exchange moves no position and adds no evidence.
5. **Verify.** An accepted finding closes when its raiser, or the next
   round, verifies the fix: `fixed-and-verified`,
   `closed-with-reason` or `open`.
6. **Adjudicate.** An open dispute goes to the Lead (or its adjudicator),
   decided from the governing contract and evidence, never a head count
   or confidence; overruling a `hold` answers its argument with a
   source, evidence or the admissibility rule. Decisions: `fix`, `close`
   (with the reason), `open` (acceptance unproven: it stops dependent work)
   or `user` (a business or authorization decision).
7. **Record.** Dispositions with reasons, reviewers' actual models and
   exchange runs go in the plan's review line and the result.

## Questions

Ask the user only what changes scope, an authoritative contract, limits or
authorization: work that crosses items or changes the delivery map, an extra
review round, a waiver for `done-unreviewed`, a push, a business rule no
source settles. Decide ordinary implementation details within those bounds
and record the material ones in the plan. A question is written in the plan
with the sources checked and a concrete example, never as a Decision; known
questions are asked before the Step they block.

A recorded authorization answer opens the whole class of edits it allows,
not only the lines the question named; the plan records that class in the
user's words. Each answer goes into the plan and the document that owns it,
committed, before other work.

## STATUS.md

A navigation and recovery index, subordinate to plans and decision
documents. Template: [assets/STATUS.template.md](assets/STATUS.template.md).
Target ≤ 1000 words; compress finished items to one line with a link, but
never drop unique evidence or unresolved items. One Lead writes it at a time
and records its own id (`lead:`), taken the way `host.md` says, never from a
brief, a file name or a parent. It is updated before a launch, after each
result, after an interruption or decision, and at a handoff. A saved id does
not mean a live process. A new Lead reads STATUS.md first.

Delegates never write STATUS.md, report or claim files unless their mode's
reference says so; they return their result as text or JSON and the Lead
saves it.

## Reports

Each stage ends with a small report in `.stage-team/reports/` (the fields in
[session-mode.md](references/session-mode.md), Report, or built from a run
result), written as UTF-8. It adds
`metrics: {active_min, wait_min, lead_usage, reviewer_usage,
user_interventions}`; each value comes from the host, a run record or
timestamps, or is `unknown`. Details stay in the plan and git.

## Stop

Stop after reading a stage's result. Do not start the next stage without the
user's go-ahead unless the user authorized a sequence: config `sequence`
lists the stages the Lead runs for each item in order without asking. On
`incomplete` the Lead starts the same stage again without asking; it never
reruns `blocked` without the user's answers, and stops on `failed`. Move to
the next item only when the user authorized running the map's rows in order.
Never end a turn silently: say what waits on the user.
