# Workflow Mode

With `delegation: workflow` the Lead runs each stage of an item as one call of
the host's stage runner (`host.md` names it and how to call it). The runner
starts fresh agents (units) one after another, holds no context, decides only
from their returned JSON, and returns one aggregated result. There is one Lead
level: no Feature Lead and no stage sessions.

## Lead

- **Authorization.** Invoking this Skill on a project whose config says
  `delegation: workflow` is the user's opt-in to runner calls for its stages
  only; discussion, status and small edits stay in the Lead.
- **Scope first** (SKILL.md, Gates 1), then the plan run.
- **Brief.** One file per item and stage,
  `.stage-team/briefs/<item>-<stage>.md`, from
  [workflow-unit.template.md](../assets/workflow-unit.template.md). It is every
  unit's only context besides files and git.
- **Start.** Write `running: <item> <stage>` in STATUS.md, then call the runner
  with the run arguments below. One run at a time per checkout; while it runs
  the Lead edits nothing in the checkout except STATUS.md, and never does a
  unit's work itself.
- **Result.** Read only the returned result. Write the report
  `.stage-team/reports/<item>-<stage>-<run id>.yaml` from it (result, SHAs,
  `next`, `handoff`, `decisions`, and the aggregated `checks`, `findings`,
  `workers`, `fixes_awaiting`, `commits`, `unit_count`, `metrics`), then update
  STATUS.md.
- **Next.**
  - `done-reviewed` or `done-unreviewed`: start the item's next stage
    (SKILL.md, Stop) at once, with `handoff` copied verbatim into its brief. A plan
    result with non-empty `semantics` first goes to the user once (each rule
    with its example and proposal); the answers go into the delivery run's
    `answers`. After the item's last stage, clear its worker logs
    (workers.md, Logs).
  - `incomplete`: start the stage `next` names, else the same stage again,
    without asking.
  - `blocked`: ask the user each question in their language, with its
    example; settle each open dispute yourself from the evidence or ask; then
    start the same stage again with the answers in `answers`. A
    `cleanup_pending` first gets the cleanup check (workers.md).
  - `failed`: stop and tell the user.
- **Interrupted run.** A run that stopped without a result is started again;
  it continues from the plan and git (`host.md` says whether the host can
  resume a run).
- **Lead context.** When the Lead's context nears the host's limit, it
  finishes the current item and hands over through STATUS.md and the reports.

## Run Arguments

The runner reads no file, so the Lead passes config values:

```json
{
  "skill": "stage-team",
  "skill_path": "<absolute folder of this Skill>",
  "item": "F61",
  "stage": "feature-delivery",
  "brief": ".stage-team/briefs/F61-feature-delivery.md",
  "writer": { "model": "<stage role's model on this host>" },
  "judge": { "model": "<models.<host>.judge, else the architect's>" },
  "polish": { "model": "<doc_polish model>", "skill": "humanizer" },
  "limits": { "max_units": 6 },
  "answers": [],
  "preflight": false
}
```

- `skill`, `skill_path`: the name and folder this Skill was loaded from;
  units load exactly that copy.
- `writer`, `judge`, `polish`: from `models.<host>` in the config; `host.md`
  says which extra keys the host accepts. `polish` comes from
  `stages.feature-review.doc_polish` for the stage that runs the general
  review steps (stage-work.md, General Review), else `null`.
- `limits.max_units`: min(the units this stage is expected to take + 1,
  config `limits.max_units_per_run`). For delivery the expected units are the
  remaining planned slices, integration unless `integration: none`, and
  `review` when the stage closes out, plus `closeout` when polish runs; for plan and review, the units
  that stage is expected to take.
- `preflight: true` on the first run in a project or after a host or config
  change; with no `stage` the run is the preflight alone. Show the user the
  resolved reviewers from its result once, and again whenever they change.

## Result

The runner normalizes the end state; the Lead acts only on it:

- A unit `failed`, or a unit that died: the run is `failed`.
- A unit `blocked`, or any `cleanup_pending`: the run stops `blocked`.
- Questions from a unit that returns `incomplete` (independent work left)
  are collected, and later units get them as blocks on dependent Steps.
- An adjudication `user` becomes a collected question; `open` is carried
  into every later unit as a block; `fix` and `close` go to the next unit.
- At the stop, any collected question or open dispute makes the run
  `blocked`; the unit cap without either returns `incomplete`.
- `checks`, `findings`, `workers`, `fixes_awaiting`, `commits`, `decisions`,
  `questions` and `semantics` are aggregated across all units.

## Units

A unit is a fresh agent that does one bounded part of a stage and returns the
runner's schema. It follows SKILL.md, [stage-work.md](stage-work.md) and
[workers.md](workers.md), except:

- **No claim, no identity, no go-ahead.** The run is the go-ahead.
- **One unit.** It returns its kind in `unit`:
  - `contract`: the plan stage's first unit writes only the contract
    (stage-work.md, Plan).
  - `plan`: later plan units write the Steps and run the plan reviews.
  - `slice`: one slice: its Steps, commit, slice review, settled fixes.
  - `integration`: the integration review, always in its own unit.
  - `review`: the general review steps up to doc polish, also in a delivery
    stage that closes out; `closeout` finishes it.

  When the stage is finished, return its final result; otherwise
  `incomplete` with `next`.
- **Size.** Read sources by range. Start no slice that plainly does not fit
  in about 250K together with what was already read.
- **Questions.** Never ask the user. Record each in the plan (SKILL.md,
  Questions), finish what does not depend on it and commit; return
  `incomplete` with the questions while independent work is left, `blocked`
  when only dependent work is left.
- **Disputes.** A dispute still open after Review Discussion goes in
  `disputes` and is not fixed; the decision comes back in the next prompt.
- **Doc polish.** A review unit with every review settled returns the
  documents the item changed in `ready_for_polish` when a review flagged
  readability, else closes out; the next unit reads the
  polish diff, checks, commits and closes out.
- **Files.** Write the plan, code, tests and documents the brief allows;
  never STATUS.md, report or claim files. Commit locally as the brief allows;
  never push.
- **End.** Stop every worker this unit started and list them in `workers`;
  when cleanup cannot be confirmed, set `cleanup_pending`. Report every
  check run in `checks` and every finding with its disposition in
  `findings`. Note host behavior seen (refused tools or paths, prompts) in
  `host_notes`.

## Preflight

Run each check, record what was observed, change no project file.

1. Report the model you run as.
2. Start one tiny consult per CLI provider the config's executors use (for
   example `1+1=?`) through `cli-worker`, wait for it as `host.md` says, and
   read its answer.
3. Write the file `.stage-team/work/preflight.txt` (scratch; leave it).
4. Run `git status --short` and one PowerShell script (for example
   `Get-WorkerStatus.ps1`); record any prompt or refusal.
5. Resolve the reviewers of every review kind the configured stages name,
   a `structural` kind included, for
   the writer models of this host (stage-work.md, Reviews), and record one
   observed line per kind and role: model, effort, vendor, and the kind's
   `max_exchanges`.

`ok` is false when check 2, 3, 4 or 5 fails (a kind with no reviewer that
Gate 6 allows).
