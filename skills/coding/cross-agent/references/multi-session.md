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
  directly at each gate. Workers rotate inside each run by `rotate_at_tokens`
  per role; the item session itself does not, but a review batch's Find stage
  alone can use about 200K of its context, so expect a [context
  handoff](reporting-and-history.md#orchestrator-context-handoff) at a stage
  boundary or a Delivery checkpoint while no worker runs; the open run,
  baseline, and spent budgets continue.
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

- **Gate 1.** Confirm what the owners already answer as scenarios and ask only
  the gaps. Pass the answers and their sources in the Find `--request`; the
  Find Producer records them in the findings document and sets the tracker row
  `in-review`.
- **Promotion.** The promote request lists every selected item that changes
  an owner's rule or text, not only the items the user decided at Gate 2;
  check it against the findings' selected list before starting.
- **Known decisions.** Cite in each request the earlier decisions and known
  failures owned elsewhere (another item, an open gate), so the Reviewer does
  not raise them again. A `needs_user_decision` finding that does not block the
  run waits for the next gate instead of stopping the run.
- **After each run closes.** Run the document checks the Producer's sandbox
  could not run, such as link and budget checks, apply small `note-only` fixes
  to the reviewed document yourself, then commit the gate with the backlog
  lines `close` appended (in the run's project root), as their own path.
- **Project root.** Start each run from the project root whose checks it
  needs. A Change Plan under the repository root that changes one code root
  delivers from that root with `CROSS_AGENT_CONFIG` naming the shared
  configuration; run `status` from that root, since another root does not list
  the run.
- **Adjudication.** The CLI refuses `accepted` for a `minor` finding; carry a
  minor defect inside the Plan's own acceptance, such as a failing format
  check, in an accepted finding's guidance. Every decision carries a
  `priority` key.

## Delivery Evidence

Checks the Producer's sandbox cannot run (full regression, UI flows, capacity,
and often frontend unit tests) reach the Reviewer only through the request, the
artifact, and configured checks; `note` reaches only the next Producer call and
is refused once the Producer returns `done` and while a review runs.

1. The `start --request` names each Orch-run check (command, directory,
   filter) and its output locator: an ignored path inside the repository,
   never a session scratchpad.
2. At each checkpoint, run the Step's focused checks the sandbox could not run
   before committing it; a failure goes back by `note` with the next call, and
   the commit waits. A failure the Step did not cause (it also fails at the
   base revision, or is a known load-dependent test) does not block: commit
   with the failure stated in the message and hand it to its owning item.
   Whole-suite runs still catch what focused lists miss, so the final
   validation runs complete suites.
3. The Producer's sandbox cannot delete files. At a checkpoint, delete the
   files its handoff lists under "Files to delete" and commit the deletion with that segment; this is
   the only file change you make while the run is open, besides finalization.
4. The Plan makes final validation its last checkpoint. With that step pending,
   run the checks and send the short result and tested revision by `note`; the
   Producer records the one-line result in the Plan, with no log path, then
   finishes.
5. A review repair reports finding outcomes only with `done`; a checkpoint
   during a repair carries none, so do not use one to hand over evidence. Name
   the checks the repair affects in the accepted finding's guidance. After the
   run passes, rerun the affected
   Orch-run checks on the final tree and record them in the finalization edit;
   a failure there stops the item.

## Checkpoint Budget

One run allows at most eight Producer checkpoints, shared by Steps and evidence
handoffs; a context handoff does not refill them. Each Delivery Producer prompt
states how many remain. Before Delivery check that
the Plan fits, regroup checkpoints within its verification constraints if not,
and otherwise ask the user. Do not split one Plan's Delivery into several runs
by choice: a new run resets the baseline and review budgets.
`checkpoint_session = "resume"` keeps the Producer's context across
checkpoints and repairs.

## Recovery

- Settings are fixed when a run starts; a configuration change applies to new
  runs only.
- An invalid checkpoint (a ninth one, outcomes in it, an empty handoff) fails
  the run with `automatic_recovery_available`: call `next` once and the same
  Producer session corrects it, keeping its edits and the run.
- Any other invalid Producer result fails the run, and `retry-producer`
  refuses it. With the user's go-ahead, commit the work so far, close the run with
  `--abandon`, and start a replacement `feature-delivery` run with
  `--first review --base <commit before the first Step>`, so its review diff
  covers every delivered Step; `start` refuses a base that is not an ancestor
  of HEAD.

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
