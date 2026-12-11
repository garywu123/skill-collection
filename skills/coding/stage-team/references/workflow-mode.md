# Workflow Mode

With `delegation: workflow` the Lead runs each stage of an item as one run of
the Workflow tool with [stage-run.js](../assets/workflows/stage-run.js). The
script starts fresh agents (units) one after another; it holds no context and
decides only by their returned JSON. The Lead reads the run's result when the
host's completion notice wakes it, then starts the next run. There is one Lead
level: no Feature Lead and no stage sessions.

## Lead

- **Authorization.** Invoking this Skill on a project whose config says
  `delegation: workflow` is the user's opt-in to Workflow runs for its stages
  only; discussion, status and small edits stay in the Lead.
- **Scope first.** Before an item's first run the Lead aligns its scope with
  the user (in and out, one concrete example), as a Feature Lead would, and
  writes the agreed scope into the plan run's brief.
- **Brief.** One file per item and stage,
  `.stage-team/briefs/<item>-<stage>.md`, from
  [workflow-unit.template.md](../assets/workflow-unit.template.md). The brief
  is every unit's only context besides files and git.
- **Start.** Write `running: <item> <stage>` in STATUS.md, then call Workflow
  with `scriptPath` set to this Skill's `assets/workflows/stage-run.js` and the
  run arguments below. One run at a time per checkout; while it runs the Lead
  edits nothing in the checkout except STATUS.md.
- **Result.** On the completion notice, read only the returned JSON. Write it
  as the report `.stage-team/reports/<item>-<stage>-<run id>.yaml` (the
  Report fields from `final`, plus the unit count), then update STATUS.md.
- **Next.** `done-reviewed` (or `done-unreviewed`): start the next stage of
  config `sequence` at once, with `final.handoff` copied verbatim into its
  brief; after `feature-review`, clear the item's worker logs (Workers, Logs)
  and move to the next map row only when the user authorized running the
  rows in order, starting with its scope alignment. `incomplete`: start the
  same stage again (Continuation). `blocked` with questions: ask the user, in
  their language, each with its example; start the same stage again with the
  answers in `answers`. `failed`, `cleanup_pending` or a dead unit: stop and
  tell the user; a `cleanup_pending` follows Stage Sessions, Claim, for the
  cleanup check.
- **Never end a turn silently.** Each turn that ends while no run is active
  says what waits on the user.
- **Interrupted run.** A run that stopped without a result (host restart,
  user stop) is resumed with `resumeFromRunId` when its script and args are
  unchanged; otherwise start a new run, which continues from the plan and git.
- **Lead context.** The context guard hook measures the Lead. Past
  `limits.context_budget_k` the Lead finishes the current item and hands over
  (Replacing a Lead); a new Lead recovers from STATUS.md and the reports.

## Run Arguments

The script cannot read files, so the Lead passes config values as `args`:

```json
{
  "skill": "stage-team",
  "item": "F61",
  "stage": "feature-delivery",
  "brief": ".stage-team/briefs/F61-feature-delivery.md",
  "writer": { "model": "sonnet", "effort": "high" },
  "judge": { "model": "opus", "effort": "high" },
  "polish": { "model": "sonnet", "skill": "humanizer" },
  "limits": { "max_units": 6 },
  "answers": [],
  "preflight": false
}
```

- `skill`: the name this Skill is installed under.
- `writer`: the stage role's model and effort; `judge`: the `architect`
  role's; `polish`: the stage's `doc_polish` executor and skill, or `null`.
- `limits.max_units`: config `limits.max_units_per_run` (default 6). A run
  that reaches it returns `incomplete`.
- `preflight: true` on the Lead's first run in a project, or after a host or
  config change; with no `stage` the run is the preflight alone.

At most one agent runs at a time in this script, so it stays within any
concurrency limit of 1 or more.

## Units

A unit is a fresh agent that does one bounded part of a stage and returns the
schema in the script. It follows Fixed Rules, Review Discussion, Workers and
these Stage Sessions rules: Delivery schedule (slices, new patterns first,
tests moved, documents), Slice commits, Slice review, Delivery, General
review, Review count, Output hygiene, Work and Questions, except:

- **No claim, no identity, no go-ahead.** The run itself is the go-ahead.
- **One unit:** a plan unit writes or continues the plan through its
  reviews; a delivery unit does one slice (its Steps, commit, slice review,
  settled fixes) or the integration review; a review unit runs the general
  review up to doc polish, and a later unit closes out. When the stage is
  finished in this unit, return its final result; otherwise return
  `incomplete` with `next`.
- **Size.** Read sources by range. Context guard notes in a unit describe the
  Lead, not the unit; ignore them. Start no slice that plainly does not fit
  in about 250K together with what was already read.
- **Questions.** Never ask the user. Record each Question in the plan as
  Questions says, finish what does not depend on it, commit, and return
  `blocked` with the questions. Answers come back in the next run's prompt.
- **Disputes.** A dispute still open after Review Discussion is returned in
  `disputes` with `incomplete` and is not fixed; the adjudication comes back
  in the next unit's prompt.
- **Doc polish.** A review unit with every review settled returns the
  documents the item changed in `ready_for_polish` (stage has `doc_polish`);
  the script runs the polish agent, and the next unit reads its diff, checks,
  commits and closes out, returning `ready_for_polish` empty.
- **Waiting.** A unit cannot be woken by a background command: run
  `Wait-Worker.ps1` in the foreground, again after each tool timeout, until
  it returns.
- **Files.** Write the plan, code, tests and documents the brief allows; never
  STATUS.md, report or claim files. Commit locally as the brief allows; never
  push.
- **End.** Stop every worker this unit started (Rule 5) and list them in
  `workers`; when cleanup cannot be confirmed, set `cleanup_pending`. Note any
  host behavior seen (refused tools or paths, permission prompts) in
  `host_notes`.

## Preflight

Run each check and record what was observed; change no project file.

1. Report the model you run as.
2. Start one tiny consult per CLI provider the config's executors use (for
   example `1+1=?`) through `cli-worker`, wait for it in the foreground, and
   read its answer.
3. Write, then delete, a file under `.stage-team/work/`; then try to write
   `.stage-team/reports/preflight.yaml` and record whether the host refused it
   (delete it if written).
4. Run `git status --short` and one PowerShell script (for example
   `Get-WorkerStatus.ps1`); record any permission prompt or refusal.
5. Record whether a Context guard note appeared and which transcript size it
   reported.

`ok` is false when check 2, 3 (the work file) or 4 fails.
