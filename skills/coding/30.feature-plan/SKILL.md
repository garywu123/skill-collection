---
name: feature-plan
description: Create, revise, or reopen one concise Feature Plan for new implementation or behavior-preserving simplification, including happy- and failure-path tests, one Change Plan for a decided rule or simplification that crosses several delivered Features, or one standalone validation Plan for a bounded technical question. Use when the user asks to plan, review, reopen, or simplify implementation or verification for one Feature Map item or one cross-Feature change, or to plan a bounded experiment, spike, or feasibility check without a Feature. Do not implement production code, run the experiment, or create separate checklists and task files.
disable-model-invocation: false
---

# Feature Plan

Prepare one Feature outcome, or one bounded validation question, for execution
in one document. The Plan holds the planned checks and, later, their actual
results. A Feature Plan may cover new implementation or a behavior-preserving
simplification.

## Mode

- `feature`, the default: one Feature Map row.
- `validation`: one bounded experiment, spike, feasibility or comparison
  question that a decision depends on, rather than a Feature (Standalone
  Validation).
- `change`: one Change Map code row above `mechanical`, or one decided rule
  or simplification crossing several delivered Map rows (Change Plans).

A request to review an existing Plan checks it against
[review criteria](references/review-criteria.md) and reports findings
without rewriting the Plan.

## Weight

Read the Map row's weight class and kind first. For a row without them,
choose them by the Testing Strategy's class table, else the `feature-map`
Skill's `references/weight-classes.md`; record them in the Map row only when
authorized to edit the map, otherwise report them. A `mechanical` or
`cleanup` row gets no Plan (its row instructs `feature-delivery`), and a
`design` row belongs to the Skill that owns its design document: report that
and stop. A `light` Plan aims at 500 words and never skips the impact
analysis or open questions: the change and exclusions; every affected
producer and consumer; open decisions, each with an example; the smallest
proof as cases and a focused filter; and one results line. Confirm the class
against the consumers and tests you find; on a stronger signal, such as an
undecided cross-row contract or a hidden consumer, escalate it the same way
with the reason; never downgrade it silently.

## Output

Create or update `docs/features/<feature-id>-<slug>.md` from
[the Feature template](assets/feature-plan.template.md), for `change`
`docs/plans/<topic>.md` from the same template, or for `validation`
`docs/plans/<topic>.md` from
[the validation template](assets/validation-plan.template.md), unless the
project already has a canonical location. Create no separate spec, tasks,
checklist, research, verification report, per-checkpoint file, or Delivery Plan.

Word budgets, counted over the Plan and any linked detail folder together:

| Document or part | Budget |
|---|---|
| Feature or Change Plan | 2,500 words |
| Light Plan | 1,000 words |
| Validation Plan | 2,000 words |
| Current position | 100 words |
| `## Implementation` / `## Validation` / `## Decisions` | 800 / 600 / 400 words |

Delete empty template sections, describe behavior rather than class or file inventories, and keep
each result to one short table cell. Over budget, first remove repetition,
speculation, history and logs; a Plan that still does not fit probably holds
several outcomes, so request a Map split as in Workflow step 2. Do not compress into shorthand: write full sentences, cite
requirement IDs in full, and keep slash lists to two items. When a Plan genuinely needs
more, state why in `<!-- budget: <words>; reason: <why> -->` at its top; the
reviewer judges the reason. Extract a substantial segment's detail into a
linked file under `docs/features/<feature-id>-<slug>/` only when that improves
navigation and ownership, not to make room; status, current position, and
acceptance results stay in the Plan.

A Plan is a working document, not a record. It exists while its work is
`planned`, `in_progress` or `blocked`. When the work is `verified`,
`feature-delivery` promotes its durable decisions into their owning documents
and deletes the Plan; git history keeps it. Write it for its executor and
reviewer, and keep segment results current by replacing the previous result in
the same row or line instead of adding one per run.

The Plan begins with a short current position: status, completed and next
segment, remaining checks, and material blockers. Keep it true whenever a
segment, check, blocker, or source changes. Record key decisions and changes
with one-line reasons in `## Decisions`; keep transcripts, prompts, and routine
activity logs out. Report the checks you ran on the document, tool or
permission limits, and your task's own constraints in your reply, not in the
Plan; its Validation table records only this Feature's checks and results. A fresh executor must be able to resume from the Plan and the
repository references it names, without the prior conversation. Replace
superseded instructions in the active view with a short decision and source
locator; preserve unique evidence in existing history or retained references,
including unresolved failures.

Link, where they exist, the Product Brief, the owning Feature Map at its actual path (a child
map is under `docs/feature-maps/`), and the applicable Architecture Design
(or a legacy General Design or unmigrated Map technical direction until
`architecture-design` migrates it) and Testing Strategy sections instead of
copying them. List the row's cited `FS-*` IDs on the Sources line and state
only this Feature's observable contribution in the Outcome; never copy or edit
the Functional Specification. Link a related Storyboard
(`docs/storyboards/<feature-id>-*.html` or a topic Storyboard the request
names) and cite its `S*` state and `T*` transition IDs instead of copying it;
never create one here. For a UI Feature whose design document defines an app
shell, add one UI placement line naming the shell regions it uses and linking
that document.

Leave actual results `not run` until a command has really run, and never paste
raw logs into the Plan. List a failure path only when this Feature can actually
cause it or must handle it. There is no case-count target; do not work through
a category checklist.

## Status And Changes

A new Plan starts as `planned`. Reopen the existing Plan when the user asks to
correct, extend, or revalidate the same Feature outcome; do not create a second
Plan or a versioned Feature ID. For a `verified` Feature whose Plan was retired,
write a new Plan under the same Feature ID from the current design and code,
consulting the old Plan in git history only when it answers a real question.
Keep its status synchronized with the Feature Map and preserve results only
when the tested behavior, source requirements, design contracts, and evidence
remain valid. Reset affected results to `not run`; if this invalidates
`verified`, set both documents to `planned` until delivery or revalidation
begins. Pure wording or link corrections do not change
status.

Apply an authorized change top-down, each by its owner: the requirement or
design, then intermediate contracts such as the Architecture Design or
Testing Strategy, then Storyboards and Map rows, then this Plan. Report a
linked source that still contradicts the change to its owner instead of
planning against either version. A replacement the Plan's Sources record as
already decided by the user or the owner, such as a decided review item, is
not a conflict: plan against it before the owner text changes;
`feature-delivery` writes it into the owner. Add one `## Decisions` line with
the reason and impact, and an external change-request link when the
organization requires one; reset only the results and segments the change
invalidates. Never rewrite an authoritative input or an expected result to
make a failing test pass.

## Risks And Questions

Read the Testing Strategy when present and apply its test levels, oracles,
fixture scale, measurement methods, skip rules, and regression conditions by
linking them. Then derive this Feature's risks from its actual users,
workloads, data, failure consequences, and changed boundaries, inspecting
project evidence first. Plan tests for the risks that matter; do not restate the
strategy.

Read prior decisions before asking; preserve confirmed answers unless new
evidence conflicts. Identify only the business bounds, such as scale, accuracy,
input ranges or trust boundary, that could change this Feature's design or
acceptance, and reuse confirmed answers. An existing finite, positive or type
check is not a realistic range: when this Feature admits a quantity, ask for
its real range unless a source states one; with none missing, ambiguous or
contradicted, proceed without an interview. Ask only unresolved questions whose
answers change design or acceptance, in user terms, with a concrete scenario
and a recommended answer, explaining the consequence: where and by whom
the app is used, whether edits overlap, what data must survive a failure, or
whether retrying manually is acceptable. In existing scenario rows or decision prose, connect a
proposed safeguard or test to its supported trigger, source, user consequence,
and simplest acceptable behavior. Do not assume local use means trusted input
or dispensable data. Search external sources only for a relevant uncertainty,
cite primary sources, and mark applicability.

A missed case under an existing requirement belongs in this Plan. A new
business rule or resource budget needs a decision by its owning source: record
it as a blocker or open question instead of inventing a threshold. Report a
reusable testing rule for `testing-strategy`.

Record in `**Non-goals and precision:**` what this Feature deliberately does
not handle and the precision, range and scale it is built for, each with its
source. A reviewer finding about a listed non-goal is answered by citing it,
not by new work; changing one needs the user. When the project has a persona
file (the `product-brief` Skill's `references/persona.md`), run its pass over
the scenarios and non-goals before finishing, and ask the material questions.

Enforce each admission rule in its canonical owner where input enters and route
every relevant entry through it; downstream code trusts admitted values.
Additional validation requires a named distinct trust boundary or invariant.
Preserve required protections; report a contract change to its owner rather
than deleting the protection.

Record each independent review or testing gate that the user's request or
project rules make mandatory as a Validation row, or an Evidence row in a
validation Plan, whose result stays `not run` until that gate passes. When a Testing Strategy condition for independent
testing applies, propose the gate with its concrete verification gap; it
becomes mandatory only when the user or project rules select it.

## Workflow

1. Read repository guidance, the brief, the target map row and its cited
   requirements, the applicable Architecture Design sections, the Testing
   Strategy when present, nearby code and tests, and any related Storyboard.
   For `validation`, read only the request, its named
   sources, and the evidence the question needs.
2. Confirm the Feature has one independently useful outcome. If it contains
   several, stop without planning them and return a scoped replanning request
   that names each outcome and the proposed Map change, for the user or an
   authorized Orchestrator to route to `feature-map`. Do not invent product
   scope.
3. Before proposing new code, check in order: delete, change, or reuse existing
   code; an existing repository facility; the standard library, framework, or
   native platform; an installed dependency; then the minimum new code. Stop at
   the first option that satisfies the intended outcome and current constraints.
   For each material limit, safeguard or fallback, compare the simplest
   alternative under the supported scenario, and clarify whether a stated
   capacity is a minimum to support or a maximum to admit. Report a
   conflicting or apparently unnecessary contract, other than a decided
   replacement, to its owner before planning
   work that depends on it; citing a requirement alone does not justify
   machinery beyond it. When a requirement itself mandates a capability that
   no current or scheduled consumer reads, such as provenance, history,
   migration or an incomplete variant, ask whether to keep it, with a
   recommendation, before planning it.
4. Derive risks and questions as described above. Define the smallest
   implementation sequence and concrete tests. Number steps and segments
   `Step 10`, `Step 20`, leaving gaps for inserted steps; never use `S10`,
   which collides with Storyboard `S*` IDs. For a behavior-preserving
   simplification, plan revalidation of the intended observable behavior
   without promoting accidental code behavior into a requirement.
5. Assess execution size, dependencies, and delegation as described below.
6. Write the Plan and run the consistency check.

Do not require or start a Storyboard solely because one is absent. Stop and
report the unresolved UI decision only when it prevents a reliable Plan.

## Execution Planning

Keep one Plan per independently useful Feature outcome. Long execution alone
calls for segments in that Plan, not new Features or Plans.

Default to one serial segment, for every class. Split only for a new or risky
mechanism that later Steps build on, a mechanical rename measured apart, or
context and diff limits, and group repetitions of a reviewed pattern. For
substantial work, replace the implementation
list with a compact table: segment ID such as `Step 10`, outcome, owned areas, prerequisites and
shared contracts, applicable constraints, focused checks, and handoff with the
remaining integration. Place boundaries by verifiable behavior, real
dependencies and executor limits: fit a subagent's or CLI worker's context
and time limit, leaving room for checks and a checkpoint; in stage-team
session mode size Steps by verifiability and context (worker time limits
apply only to CLI calls such as reviews). A segment boundary is also a recovery point that an executor
authorized to commit can commit on its own; the Plan itself authorizes no
commit.

Propose subagents only when `feature-delivery`'s delegation conditions clearly
hold, naming each delegate's task, owned paths and checks; otherwise state
`serial`. Delivery reassesses and owns launches.

Reserve a final integration segment for the whole Feature's acceptance checks,
the Testing Strategy's `fast` regression when production code changes, and the
`Feature gate` suites whose property this row owns or a dependent row needs
now; name them, or state that none applies. Other gates and `stage` suites run
at their checkpoint or development exit; note what the row contributes. When
the Testing Strategy runs several gates through one command, filter to the
owning gate classes unless project rules require the complete command, and
report the gap for `testing-strategy`.
Earlier segments list only focused and consumer checks, so each runs once. Name each segment's focused checks as a
runnable command or test filter, never "run the tests", so the executor does
not fall back to the whole suite; a single-segment Plan names them apart from
the final regression run. Reconcile Plan commands, Testing Strategy triggers and
any orchestrator-configured checks, and name who runs each; an undefined
`fast` suite does not imply the full suite, unless running the whole suite
costs less than selecting checks. Without a test runner, name the
smallest runnable check with the platform's existing tools, adding no
framework unless authorized. Multiple worker calls or sessions do not create new Feature
IDs, reset the original baseline, or replenish the run's review budget.

## Change Plans

Plan a Change Map code row above `mechanical`, or one decision that changes
behavior several delivered Features own, as one Change Plan instead of
reopening each Feature Plan, so the change is designed, delivered, reviewed
and regression-tested once. Differences from `feature` mode:

- Sources name the Change Map row or the decision's owner (a specification
  or design section or a review finding) and every affected Map row.
- For one rule crossing Features, `## Implementation` holds one table of the
  change points: entry point or symbol, owning Map row, the change, and its
  owner tests. Enforce the rule once, as Risks And Questions describes. A
  Change Map row with its own outcome uses ordinary segments.
- Happy and failure paths test the rule once in its owner tests, at the limit
  and just beyond it; other entries need one row each proving they route to
  that rule, not a copy of its boundary cases.
- Its status is the Plan's own, kept in step with its row when a Change Map
  lists it; affected Feature rows and Plans keep theirs. An affected Feature Plan that still exists gains only one
  `## Decisions` line linking this Plan; a retired one needs nothing.
- The decision or review document that requested the change links this Plan
  while it exists and the verifying revision after it is retired.

Without a Change Map row, when the change needs a Map row of its own, such
as new observable behavior, stop and request it as in Workflow step 2.

## Standalone Validation

Accept the question from the user, an authorized Orchestrator, or an open
decision reported by `architecture-design`. Do not require a Product Brief,
Feature Map, or Feature ID, and never invent one; use a stable topic slug. Write:

- the question or hypothesis and the decision it informs;
- inputs and representative data with provenance;
- the comparison baseline or oracle;
- the procedure and where experiment code lives, kept out of production code
  unless the request includes it;
- metrics and how they are measured, using Testing Strategy methods when
  present;
- the budget, such as time, model calls, or compute, and stop conditions;
- the evidence that must be collected; and
- decision criteria that map that evidence to a conclusion.

Take decision criteria from the requester or an owning source. When none exists,
record an open question instead of inventing a pass threshold.

Keep execution status separate from the conclusion. Status is `planned`,
`in_progress`, `blocked`, `completed` when every planned evidence item was
obtained, or `incomplete` when a stop condition, exhausted budget, or failure
ended execution first. Conclusion stays `pending` until `completed`, then becomes
`supported`, `not supported`, or `inconclusive` by the criteria. A negative
conclusion still completes the experiment; it never verifies a product Feature
or sets a Map status. Missing planned evidence is `incomplete`, not
`not supported` or `inconclusive`. Consuming the conclusion belongs to the
decision's owner, such as `architecture-design`.

## Consistency Check

Before finishing, re-read the Workflow step 1 sources this Plan cites. Confirm the current position matches the Plan's statuses, results, and
blockers. Report a requirement the row cites but this Plan cannot deliver; do
not weaken it. Fix stale references, names, dependencies, commands, and paths in
this Plan and its Map row when the correction is mechanical. Report Storyboard
behavior conflicts without editing the Storyboard; ask only when resolution
needs a product, UI, or technical decision.

Check the budgets from the repository root when the project has the checker
(`coding-agent-instructions` installs it); otherwise report its absence:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/Test-DocBudget.ps1 -Path <plan>,<detail folder if any> -MaxWords 2500 -Total -Section "Current position=100","Implementation=800","Validation=600","Decisions=400"
```

Use `-MaxWords 2000` for a validation Plan, and `-MaxWords 1000` without
`-Section` for a light Plan.
Fix each overrun as described in Output, or report why the override holds.

## Completion

Report the Plan path, mode, implementation or procedure outline, planned tests
and gates, questions asked or open, consistency edits, open blockers or
replanning requests, and validation performed.
