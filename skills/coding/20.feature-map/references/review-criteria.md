# Feature Map Review Criteria

A Feature Map, or a Roadmap of child maps, holds the MVP Feature outcomes,
requirement assignments, dependencies, and statuses that Feature Plan authors
and the user plan from.

## Sources to check against

- The Product Brief, for the MVP boundary.
- The Functional Specification and Roadmap when present.
- The Architecture Design sections that rows cite.
- Existing Feature Plans, for row status, and Storyboards of changed rows.
- The persona file when one exists, for a flow the MVP misses or orders wrongly.

## Bounds checks

- Each row is one independently useful user outcome inside the Brief's MVP
  boundary, or in a Change Map one change inside its decision source. Report
  a row with several outcomes and a row that invents scope.
- `## Stage Exclusions` lists what the stage deliberately leaves out and any
  manual fallback, each with its source. A finding about a listed exclusion is
  answered by it. A stage that clearly omits something with no recorded
  decision becomes a user question.
- Later ideas sit in `## Later` without status.
- No internal artifact (a schema, shared type, or route) is a row, except a
  separately verifiable one in a Change Map. A foundation stage provides a
  separately verifiable capability used by several later stages.
- The scale layout is used only when one map cannot stay readable and a
  specification exists. A missing shared technical decision is reported for
  `architecture-design`.

## Rigor checks

- Every active `FS-*` ID is assigned to a Map or future Roadmap row; no retired
  or missing ID is cited; requirement wording is not copied.
- `Depends on` appears only where one outcome must exist before another, with
  no cycles.
- New IDs are spaced by ten (a Change Map's with its topic prefix), unique
  across child maps; no ID is reused or renumbered, existing ones included;
  no `v2` rows.
- Statuses are `planned`, `in_progress`, `blocked`, or `verified`; `blocked`
  names a concrete condition; each status matches its Plan's results, never
  code state. A row whose evidence an upstream change invalidated is reset.
- Each row's class follows the strongest signal of the changed behavior,
  traced through its writes and consumers; its minimum proof is the smallest
  evidence that verifies it. Each development check has one owning row; a
  shared expensive check sits on a checkpoint that names what it unlocks;
  stage acceptance does not block row verification.
- For a row about to be planned, the design sections it cites are complete
  enough to build from: physical types and nullability, rules for NULL and
  unexpected values, worked examples that name their inputs. A gap is an open
  design question.
- The map stays within 1,500 words (Roadmap 2,000) in full sentences, or states
  a reason the reviewer judges.

## Not a finding

- Missing test cases, commands, slices, reviewers, execution segments, or
  delegation choices; they belong in the Feature Plan.
- Missing architecture, technology, or shared constraints; their presence is
  the finding.
- A long implementation kept in one row, or absent milestones.
- Legacy technical sections awaiting migration; report the pending migration.
