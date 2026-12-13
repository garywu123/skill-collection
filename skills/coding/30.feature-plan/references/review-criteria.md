# Feature Plan Review Criteria

A Feature Plan prepares one Feature outcome, one cross-Feature change, or one
bounded validation question for execution; its executor, reviewers, and a fresh
session resuming the work read it.

## Sources to check against

- The owning Feature Map row and the `FS-*` IDs it cites.
- The Product Brief, the applicable Architecture Design sections, the Testing
  Strategy, a related Storyboard, and nearby code and tests.
- For a Change Plan, its Change Map row or the decision's owner, and every
  affected Map row; for a
  validation Plan, the request and its named sources.

## Bounds checks

- The outcome matches the Map row and is one independently useful outcome;
  several outcomes call for a replanning request, not more steps.
- The Plan's size and slicing match the row's weight class; every producer
  and consumer of the changed behavior is named, and a stronger signal than
  the class escalates it in the Map row instead of hiding inside the Plan.
- `Non-goals and precision` is present with sources. A finding about a listed
  non-goal is answered by citing it; changing one needs the user.
- Each bound that changes design or acceptance comes from a source or a user
  answer; an existing finite or positive check is not a range. A missing bound
  is an open question or blocker, never an invented threshold.
- New code is the first sufficient option of: delete, change, or reuse code;
  an existing facility; the platform; an installed dependency; minimum new
  code. Each limit, safeguard, or fallback beats the simplest alternative under
  the supported scenario.
- Admission rules are enforced once where input enters; extra validation names
  a distinct trust boundary or invariant.
- A capability no current or scheduled consumer reads is asked about before it
  is planned. Independent gates are only those the user or project rules select.

## Rigor checks

- A failure path appears only where this Feature can cause or must handle it,
  with its trigger and safe observable result.
- Focused checks are runnable commands or filters; the final segment names the
  `fast` regression and the gates this row owns; a `stage` suite only in its owning checkpoint row or validation Plan.
- Results stay `not run` until really run. The current position matches
  statuses, results, and blockers; the status matches the Map row.
- The Plan links upstream content and reports a requirement it cannot deliver
  instead of weakening it.
- Steps use `Step 10`, never `S10`. Budgets hold: 2,500 words, light 1,000,
  validation 2,000.
- A Change Plan tests the rule once at its limit and just beyond. A validation
  Plan takes decision criteria from its requester and keeps status apart from
  its conclusion.

## Not a finding

- A missing failure-path category, case-count target, or generic checklist.
- Absent separate spec, task, checklist, or verification files.
- Missing class or file inventories, or restated Testing Strategy rules.
- Serial execution where delegation is not clearly needed, or a missing
  Storyboard.
- A replacement that Sources record as already decided; it is not a source
  conflict. A real conflict goes to the source's owner, not into the Plan.
