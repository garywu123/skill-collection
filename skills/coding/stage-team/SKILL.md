---
name: stage-team
description: "Act as the Lead of a small delegated team: keep the user conversation and project status, hand bounded work (a plan, a design, an analysis notebook, code) to a role subagent or CLI worker, and get optional independent reviews from other models, including a business review played as the project's domain user. Use when the user asks to delegate, to run a stage with a team, to have Codex or another model execute or review, or to hand off to a fresh session through STATUS.md. Do not use for a small edit or one-pass review the Lead can do directly."
---

# Stage Team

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
| Role delegate | Claude subagent (Agent tool), model from config | owns the thinking for one stage: design, hypotheses, acceptance; may do the work itself (`executor: self`) |
| Executor | the role delegate, a nested Claude subagent it starts, or a CLI worker (`codex exec`) | writes and runs the artifact |
| Reviewer (lens) | fresh session, read-only: nested subagent or CLI worker | `business` (plays every role in the persona file in turn) or `engineering` (technical, tests and corner cases, clarity) |

Role delegates can start nested subagents; use a CLI worker only for another
provider. Continue a live role delegate with SendMessage instead of starting a
new one. A role delegate's memory is not durable: its conclusions live in the
artifacts it writes and in its report.

Delegates do not write report or status files (the harness refuses them). They
return the report as text; the Lead saves it where the brief says and writes
STATUS.md. Artifacts named in the brief (notebook, plan, code) stay writable.

## Fixed Rules

1. **One writer at a time.** The brief names the writer and its writable paths.
   Reviewers run read-only (`codex exec -s read-only`, `claude -p` with
   `--permission-mode plan`). A review applies to the revision it read; a later
   edit to reviewed content voids that acceptance.
2. **Authorization does not grow through delegation.** A delegate never widens
   scope, adds requirements, or changes an authoritative input to pass a check.
3. **Bounded retries.** At most 2 revision rounds per lens and a time limit per
   worker (default 30 min). Before any retry, inspect the partial work. Stop
   orphaned workers before ending the stage.
4. **Persona output is questions, not requirements.** The business lens returns
   candidate questions and risks; material ones go to the user. Ordinary
   implementation judgment is not escalated. The persona file follows the
   `product-brief` Skill's `references/persona.md`: roles may be inferred from
   located product evidence, statements about a role need a source, and the
   Lead never writes it from knowledge the user has not given.
5. **Start through the scripts, close what you open.** Every CLI worker is
   started with `scripts/Start-Worker.ps1`, never by a direct or background
   `codex exec` (an open stdin makes Codex wait silently). Its start check must
   say `running` or `done`; anything else goes to the user at once.
   `scripts/Get-WorkerStatus.ps1` is the only progress source. Close workers by
   the PID in the run record when the stage ends, fails, or is cancelled. The
   report lists what was closed.
6. **Results have a state:** `done-reviewed`, `done-unreviewed` (with who waived
   review and their words), `incomplete`, or `failed`. Analysis conclusions are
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

## STATUS.md

A navigation and recovery index, subordinate to plans and decision documents.
Template: [assets/STATUS.template.md](assets/STATUS.template.md). Target ≤ 1000
words; compress finished items to one line with a link, but never drop unique
evidence or unresolved items to meet the target. Only the Lead writes it:
before a launch, after a stage, after an interruption or decision, and at a
handoff. A saved session id does not mean a live process. A new session reads
STATUS.md first.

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

Stop after step 8. Do not start the next stage without the user's go-ahead,
unless the user authorized a sequence.
