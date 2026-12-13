# <Project> Testing Strategy

**Sources:** [Architecture Design](<relative-path>), [Functional Specification](<relative-path>)

<Keep only sources that exist. Link requirements instead of copying them.>

## Projects And Commands

| Production project | Test project | Command | Verified by |
|---|---|---|---|
| <path> | <path> | `<command>` | <configuration, CI, or observed run> |

## Test Levels

- **Unit:** <what is tested in isolation and what may be faked>
- **Integration:** <real boundaries exercised>
- **End-to-end:** <user-visible flows, only when used>

## Invariants And Oracles

| Subject | Invariant or oracle | Source |
|---|---|---|
| <behavior or algorithm> | <known answers, reference implementation, or property; seeds and tolerances> | <requirement or evidence> |

## Fixtures And Mocks

- <Fixture provenance, representative and worst supported scale, and mock limits.>

## Discovery, Skips, And Environments

- <How tests are discovered, when a skip is allowed, and isolation needs.>

## Resource Measurement

| Subject | Method | Budget and owner |
|---|---|---|
| <flow> | <metric, workload, hardware, repetitions> | <linked budget, or `open decision` and its owner> |

<Delete this section when no resource behavior matters.>

## Regression And Independent Testing

- **Cadence:** focused tests per segment and after each fix; at a segment boundary, owner tests plus consumers of a changed public contract. <Which path or contract changes pull in another layer's suite.>

| Class | Command | Runs | Evidence invalidated by |
|---|---|---|---|
| fast | <cheap regression command> | once per production-code item, on its final tree | any production or test change |
| Feature gate | <one acceptance property, by filter; zero matched tests is missing evidence> | in the row that owns the property, or when a dependent row needs the answer now; else at the next checkpoint | <paths, fixtures, profile, environment> |
| stage | <real-data, end-to-end or system capacity command> | in its checkpoint row, else at development exit | <inputs> |

<Delete a row that does not apply. Reuse a passing result recorded with its SHA while no listed input changed; at development exit run every check once on the final tree.>
- **Regression triggers:** <changes that require broader checks at the final run>
- **Independent testing warranted when:** <concrete verification gaps>

## Weight Classes

<The class table, or a reference to the defaults when unchanged: start from the `feature-map` Skill's `references/weight-classes.md` defaults and change only what project rules decide.>

**Calibration:** <real rows per class, for example "a bounded change to one aggregate rule with known readers is `light`; destructive retention is `heavy`".>

## Verification And Review

- Each non-mechanical Plan gets one rigor review; further rounds only verify blocking fixes.
- The writer self-verifies wording, comments, bookkeeping and additive tests that pass. A fix that changes production logic, SQL or schema, a contract, or weakens or deletes an assertion is verified independently: by the next scheduled review, else one reply from its raiser. No review round runs only to verify notes.
- Reviewers raise a note only for an uncovered failure mode, a misleading contract or document claim, or a worthwhile simplification.
- Documentation polish runs only when a readability problem is flagged.

## Open Decisions

- <Missing oracle, budget, or data decision and its owner. Delete when empty.>
