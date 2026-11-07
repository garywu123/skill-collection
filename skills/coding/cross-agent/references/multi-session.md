# Multi-Session Sequence

Use this when the user asks for several items to run one host session each,
sequenced by a main session: simplification-review batches, Features, or Change
Plans. It adds sequencing and item-level flow; every run inside an item still
follows the Skill body.

## Item

An item is one tracker row: one review batch, one Feature, or one Change Plan.
One item session carries it from its first question to its close, across all
its runs. A Step or checkpoint is never an item. The tracker (review plan,
Roadmap, or Feature Map) owns the item list, order, and status.

## Roles

- **Main session** keeps only item position: which item runs, which gate it
  waits on, which item is next. It starts one item session at a time with the
  host's session tool (where the host has none, the user starts it) and gives
  it a brief: item, tracker locator, this reference, configuration locator,
  branch, commit authority. It never adjudicates, reads run detail, or answers
  for the user. When the item reports, it checks in Git the item's commits, its
  tracker row, and the recorded checks before starting the next. An unresolved
  decision, failed check, or missing independent pass stops the sequence.
- **Item session** is the Orch for every run of the item and talks to the user
  directly at each gate. It does not rotate: workers rotate inside each run by
  `rotate_at_tokens` per role. A [context
  handoff](reporting-and-history.md#orchestrator-context-handoff) is a fallback,
  allowed at a stage boundary or a Delivery checkpoint while no worker runs; the
  open run, baseline, and spent budgets continue.
- **Workers** take their roles per stage from the configuration: design stages
  (findings, Map, Plan, promotion) use the configured high-end Producer;
  `feature-delivery` may set a lower-effort Producer while the Reviewer stays
  independent. Never invent a role the configuration does not state.

## Flow By Item Kind

Gates follow the project's rules, such as an execution brief before work; one
go-ahead covers only the stages it names.

| Item | Runs and gates |
|---|---|
| Review batch | Gate 1 questions and brief -> Find (`general --skill simplification-review`) -> Gate 2 decisions -> promote decisions to owners (`general`) -> Change Plan (`feature-plan`) -> Gate 3 delivery brief -> `feature-delivery` -> Gate 4 close and tracker row |
| Feature | `feature-plan` -> gate -> `feature-delivery` -> close and Map row |
| Change Plan | `feature-plan` -> gate -> `feature-delivery` -> close |

Skip a stage only when its owner says it does not apply, for example no
selected item at Gate 2.

## Delivery Evidence

Checks the Producer's sandbox cannot run (full regression, UI flows, capacity)
reach the Reviewer only through the request, the artifact, and configured
checks; `note` reaches only the next Producer call and is refused once the
Producer returns `done`.

1. The `start --request` names each Orch-run check (command, directory,
   filter) and its output locator: an ignored path inside the repository,
   never a session scratchpad.
2. The Plan makes final validation its last checkpoint. With that step pending,
   run the checks and send the short result and tested revision by `note`; the
   Producer records the one-line result in the Plan, with no log path, then
   finishes.
3. A repair that invalidates a result ends at a checkpoint and repeats step 2.

## Checkpoint Budget

One run allows at most eight Producer checkpoints, shared by Steps, evidence
handoffs, and repairs; a context handoff does not refill them. Before Delivery
check that the Plan fits, regroup checkpoints within its verification
constraints if not, and otherwise ask the user. Never split one Plan's Delivery
into several runs: a new run resets the baseline and review budgets.

## Operator Notes

- Item sessions share one work tree strictly one at a time; the main session
  edits nothing while an item runs.
- `.cross-agent/` is usually ignored, so a new worktree has no configuration;
  preflight reports it.
- Report stale open runs at preflight; closing or continuing them is the
  user's choice.
- The host may hold session notices until the user writes; the sequence then
  waits rather than skipping a check.
- A nested command the item session cannot approve is reported, then run by
  the session or the user, never bypassed.
