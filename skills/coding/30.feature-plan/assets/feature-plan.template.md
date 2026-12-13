# <F10: Feature Name>

**Status:** planned

**Current position:** Not started. Next: <first segment>. Remaining checks: all. Blockers: none.

**Sources:** [Product Brief](../product-brief.md), [Owning Feature Map](<actual-relative-map-path>) row `F10`

<Add cited requirement IDs and applicable Architecture Design and Testing Strategy links; delete this note when absent.>

**Storyboard:** None

**UI placement:** <shell regions this Feature uses>, per [<design document>](<path>)

<Keep UI placement only for a UI Feature in a project whose design document defines an app shell; delete it and this note otherwise.>

## Outcome

<What the user can observe when this feature is complete.>

## Scope

**In:** <behavior implemented by this feature>

**Out:** <nearby behavior left to another feature>

**Producers and consumers:** <every producer and reader of the changed behavior, including tests, fixtures, setup scripts and oracles>

**Non-goals and precision:** <what this Feature deliberately does not handle or measure, and the precision, range, or scale it is built for, with source; for example "simulation only, positions to 0.1 m, per FS-QLT-3">

<A reviewer finding about something listed here is answered by this line, not by new work. Delete this note.>

## Implementation

- Step 10: <Small vertical implementation step and likely touchpoints.>
- Step 20: <Next step.>

<For substantial work, replace this list and note with a compact table whose segments are also `Step 10`, `Step 20`:
Segment | Outcome | Owned areas | Prerequisites/contracts | Constraints | Focused checks | Handoff/remaining integration | Delegation.
Default to one serial segment; end larger sequences with whole-feature validation.>

## Happy Paths

| Scenario | Test | Expected result | Actual result |
|---|---|---|---|
| <normal user flow> | <test name or method> | <observable result> | not run |

## Failure Paths

| Scenario | Test | Expected result | Actual result |
|---|---|---|---|
| <relevant invalid or failed flow> | <test name or method> | <safe observable result> | not run |

## Validation

| Command or gate | Purpose | Result |
|---|---|---|
| `<focused test command>` | <behavior checked> | not run |
| `<broader test/build command>` | <regression checked> | not run |

<Add a row such as `Independent review` only for a gate the user or project rules select; it stays `not run` until that gate passes.>

## Decisions

- <Key decision or change, its reason, and its impact. Delete this section when empty.>

## Blockers

- None.
