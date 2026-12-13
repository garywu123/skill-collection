---
name: feature-map
description: Explore or create the right-sized delivery structure - one concise Feature Map, at scale a Roadmap of child Feature Maps, or a Change Map for one multi-row redesign or refactor of delivered Features - holding row outcomes, requirement assignments, dependencies, weight classes, checkpoints, and statuses linked to the project's Architecture Design. Use when the user asks to discuss, define, split, or revise MVP Features, change rows, delivery stages, or dependencies. Do not author architecture or shared technical direction (use architecture-design), per-feature implementation plans, or requirements.
disable-model-invocation: false
---

# Feature Map

Turn a Product Brief into a small build map. This is the only default document
for MVP Feature outcomes, their dependencies and sequence, each row's weight,
and delivery status. Shared technical direction and cross-feature architecture
belong to the project's Architecture Design, owned by `architecture-design`;
the map links it and never edits implementation.

## Mode Selection

A request to discuss or explore a map selects exploration: read the relevant
inputs, discuss candidate outcomes, boundaries, dependencies, and delivery
order, and distinguish confirmed decisions from suggestions. Do not write
files, assign durable new IDs, or change delivery status. Missing product or
technical decisions remain with their owning Skills. Ask only about decisions
that change scope, dependencies, or acceptance.

A concrete request to create, update, or finalize a map authorizes writing
within that scope. The user may delegate the decomposition decisions; do not
require approval for each routine row. Continue from confirmed discussion when
available, then follow Output and Workflow. Readiness or leaving an
interactive session does not authorize writing.

## Output

For a single-map project, create or update `docs/feature-map.md` from
[the template](assets/feature-map.template.md), unless the project already has
one clear canonical map. A scale project uses the scale layout, a multi-row
change a Change Map, both below.

Keep the map concise and each Feature one independently useful outcome.
Execution segments and subagent choices belong in the Plan; a long
implementation alone does not justify another row. Give new Features stable
IDs spaced by ten, such as `F10` and `F20`, unique across every child map; the
numbers between them are reserved for inserted rows. Never reuse or renumber
an ID. Put only MVP features in the main table and later ideas in one short
`## Later` section without status. Record in `## Stage Exclusions` what this
stage deliberately leaves out and any manual fallback meanwhile, each with its
source; write only exclusions the user or an upstream document decided. A
reviewer finding about a listed exclusion is answered by citing it; changing
one needs the user.

A Feature Map, child map or Change Map has a budget of 1,500 words and a
Roadmap 2,000. Past it, first remove repeated upstream content, history and
status narrative, and cut optional scope. Do not compress into shorthand:
write full sentences, cite requirement IDs in full, and keep slash lists to two
items. Report checks run and tool, permission or task limits in your reply,
not in the map. When a map genuinely needs more, state why in
`<!-- budget: <words>; reason: <why> -->` at its top; the reviewer judges it.

When the project has a Functional Specification, at whatever canonical path
and format it uses, the `Requirements` column lists the `FS-*` IDs each row
delivers. Assign every active requirement to a Map row or a future Roadmap
row, and do not copy requirement wording.

### Scale layout

Use it only when the remaining MVP cannot be read clearly as one map, for
example because several delivery stages with distinct requirement areas and
dependencies no longer fit one coherent table; row or word count alone never
justifies it. It needs a Functional Specification: when scale is clear and
none exists, report why one map would lose useful boundaries, recommend that
the user explicitly invoke `functional-spec`, and stop without creating the
specification, Roadmap, or child maps. Ask only when cutting MVP scope versus
adopting the scale layout would change the intended product boundary.

| Document | Path | Holds |
|---|---|---|
| Roadmap | `docs/feature-maps/00.roadmap.md` | One row per child map: ID, outcome, assigned requirement IDs, dependencies, and path |
| Child Feature Map | `docs/feature-maps/<NN>.<slug>.md` | The template table for one delivery stage; link the Architecture Design sections it uses |

Slice child maps by user outcome or delivery stage, not by subsystem. The
Roadmap carries no delivery status. Show a future child map's path as code
until that file exists, and write a child map only when preparing its stage.

Shared contracts must be decided in the Architecture Design before planning
dependent child maps, but keep delivery vertical. A DTO, schema, shared type,
route, dependency registration, or other internal artifact is not a Feature or
Roadmap item by itself; the earliest user-visible Feature implements only the
minimum of a cross-feature contract that it needs. Add a dependency only when
one independently useful outcome must exist before another, never to schedule
internal files or layers. A foundation stage is valid only when it provides a
separately verifiable enabling capability used by several later stages.

### Change Map

Use a Change Map when one decided redesign, migration or cross-cutting
refactor of delivered Features needs several ordered rows; one change set is a
`feature-plan` Change Plan instead. Write `docs/change-map-<topic>.md` from
the template and link the decision source in its header. Its rows are changes:
a separately verifiable internal artifact, such as a schema or an upgrade
script, may be a row. IDs use a short topic prefix spaced by ten, such as
`DB10`. Each code row is planned as a Change Plan; the rest of this Skill
applies unchanged.

### Weight

Each row's `Weight and minimum proof` cell names its class and the smallest
evidence that verifies it, for example `light: historical inventory,
independent values, threshold, run-level counts`. Select the class from the
Testing Strategy's class table, else from
[the default classes](references/weight-classes.md): `mechanical`, `light`,
`standard` or `heavy`, by failure consequence and independence of proof, not
size, and with no small-map exemption. A non-code row also names its kind,
`design` or `cleanup`. The class sets the default Plan, review and suite
obligations; record only an exception, with its reason. Slices, commands and
reviewers stay in the Plan.

A `## Checkpoints` section names each shared expensive check placed before
development exit: its owner row, the evidence it requires, and what it
unlocks (planning of a row, dependent implementation, or the end of a stage).
Omit it when no evidence is needed before development exit.

### Lifecycle

- Reopen the existing ID to correct, extend, or revalidate the same outcome;
  never create `v2` rows. A separate independently useful outcome gets a new
  ID, even when it uses an existing component.
- When a linked Architecture Design or another upstream source changed,
  identify every affected row and Plan. When recorded evidence no longer
  proves the changed design or behavior, reset affected Plan results to
  `not run` and move a `verified` row to `planned`, with its Plan when one
  still exists (a retired Plan is reported for `feature-plan` to write anew);
  keep `planned`, `in_progress`, or `blocked` only while truthful, and keep
  both statuses synchronized. Report the Plan for `feature-plan` to revise;
  do not rewrite its outcome, steps, or tests here.

### Status

Use only `planned` (delivery has not started), `in_progress`, `blocked` (a
named, concrete condition prevents progress; never ordinary unfinished work),
and `verified` (every check and review the row owns passes). Initialize new
rows `planned`; use no milestones or `later` status.

A requirement is delivered when at least one row cites it and every citing
row is `verified`. A shared acceptance check belongs to one checkpoint row,
which cites the same requirement. Stage-wide regression, live acceptance,
deployment and user acceptance belong to stage checkpoints and do not block a
row's verification. The map header records `Development exit: open` or
`passed @ <sha>` and, when the stage needs them, live acceptance, deployment
and user acceptance separately; overall acceptance stays open until all pass.
A checkpoint failure caused by an earlier row reopens that row.

Development exit runs a map-exit review: every outcome has current evidence,
cross-row contracts hold, no interim structure or stale pointer is left, and
the exit checks passed on the final SHA. It may be combined with the last
row's own review but never replaces an earlier heavy row's reviews.

### Architecture Link

Link the project's Architecture Design; never write technical direction,
architecture, or shared technical constraints in a map. Without a design, a
map may still record outcomes and dependencies. Report a dependency or
sequence decision that needs an unrecorded shared technical choice for
`architecture-design` instead of inventing it. An existing map that still
holds `Technical Direction`, `Architecture`, or `Shared Constraints` sections,
or links a General Design, keeps that content unchanged until
`architecture-design` migrates it; do not expand it, and report the pending
migration.

## Workflow

1. Read repository guidance, the Product Brief, the Functional Specification
   when present, the Testing Strategy, existing maps and designs, manifests,
   and a representative repository structure.
2. If product direction is missing or too unclear to map without inventing
   scope, report the missing decision and stop. Do not create or revise the
   Product Brief or Functional Specification here.
3. Identify the smallest coherent set of outcomes or change rows and its
   dependency order. Preserve existing IDs; give a new row the next unused
   multiple of ten, or an unused number between two IDs when inserted.
4. Decide whether the set fits one map, as Scale layout says.
5. Link the Architecture Design and report any missing shared technical
   decision.
6. Write the rows, then run the second pass:
   1. Minimal change: remove speculative outcomes and infrastructure without
      a consumer, reuse existing proofs, and keep only independently
      necessary rows.
   2. Contracts and bridges: every contract a row creates or consumes is
      decided, with its source, before its first dependent row (a checkpoint
      may unlock that row's planning); a temporary structure that a later row
      removes is avoided by reordering, or names its removal row.
   3. Weight: assign each row its class and, for a non-code row, its kind.
   4. Checkpoints and pruning: place shared expensive checks on a
      foundation, measurement or exit checkpoint, and remove repeated runs
      and verification that another row owns.
   5. Coverage: run the consistency check; each development check has exactly
      one owning row.
7. When the project has a persona file (rules in the `product-brief` Skill's
   `references/persona.md`), run its persona pass for a flow the map misses
   or orders wrongly, and ask the user the material questions.

If one row contains several independently useful outcomes, split it before
planning, including on a scoped replanning request from `feature-plan` or an
authorized Orchestrator. Keep the original ID and its still-valid evidence for
the outcome its Plan already covers, give each other outcome a new ID, and
report the Plan for `feature-plan` to narrow. Ask the user only when the split
changes the intended MVP.

## Consistency Check

Before finishing, re-read the brief, every active `FS-*` requirement, the
Roadmap, all maps, and any Storyboard or Feature Plan whose row or linked
design changed. Report every active requirement assigned to no Map or future
Roadmap row and every retired or missing ID still cited; an ID assigned only
to the Roadmap is not delivered. Keep outcomes and dependencies only here,
architecture only in the Architecture Design, product meaning only in the
brief, and requirements only in the specification. Fix stale IDs, names,
paths, and design links in maps. For each row about to be planned, check that
the design sections it cites are complete enough to build from: every table
or message it creates has physical types and nullability, every value the row
copies or maps has a rule for NULL and unexpected values, and every worked
example names its inputs. Report each gap as an open design question with an
example (a reset row whose `reset_type` is NULL: copy, drop or fail?) instead
of leaving it to the Plan. Copy a matching Plan's explicit status to its row
only when the Plan's recorded results and blockers still support the current
sources; otherwise report the conflict. Never infer delivery progress from
code or repository state. When a changed row or design invalidates visible
states or planned behavior, reset evidence as Lifecycle says and report the
Storyboard or Plan for revision.

Check the budget of each written map from the repository root when the project
has the checker (`coding-agent-instructions` installs it); otherwise report its
absence. Use `-MaxWords 2000` for a Roadmap:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/Test-DocBudget.ps1 -Path <map> -MaxWords 1500
```

## Completion

Report rows added, removed, or changed with their weight; checkpoints;
consistency edits; missing architecture decisions or pending migrations;
unresolved decisions; and validation performed.
