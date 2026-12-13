# Default Weight Classes

Use these when the project's Testing Strategy has no class table; a strategy
that adopts them adds a calibration line naming real rows per class. Select
the highest class whose signal applies, judged on the changed behavior, not
its whole subsystem. Before choosing, trace writes, destructive operations,
state transitions, upstream failure behavior, and consumers, including tests,
fixture builders, setup scripts and oracles. Test infrastructure is
executable work and is classified the same way.

| Class | Select when | Default obligations |
|---|---|---|
| `mechanical` | A comparison, compiler, link check or exact search proves equivalence, with no unchecked string-referenced contract (SQL, YAML, policy literals) and no bundled behavior change. | No Plan: the row is the instruction. One change, the equivalence check, closeout. Independent review only when deleting material whose ownership is uncertain. |
| `light` | One settled rule carried through existing mechanisms; every producer and consumer identified; deterministic local proof; no persistent identity, destructive, recovery, concurrency or cross-row state change (a per-run log line or counter is not state). | Light Plan with one independent rigor check; one slice; one combined correctness and simplicity review; a correctness re-check only when accepted simplify edits touch code, tests or config. |
| `standard` | Several interacting rules, consumers that evolve separately, a new public behavior (a user flow, endpoint or contract field, not one settled rule), or derived values or views that need multi-window or cross-row state, also when they feed a heavy pipeline; no heavy signal of their own. | Plan with one rigor check; slice review only before dependent work builds on a new mechanism; one integration review with simplicity folded in; a correctness re-check only when accepted simplify edits touch code, tests or config. |
| `heavy` | A schema change that migrates existing values, alters identity, retention or progress state, or breaks compatibility (a purely additive one follows the behavior it serves), a destructive operation on data that is not disposable, transaction or recovery correctness, concurrency, a security boundary, a scoring or attribution pipeline itself whose plausible wrong output silently invalidates downstream decisions, or a design decision that governs any of these. | Full Plan or the owning design; rigor review, plus a second reviewer when a distinct risk can be named; slice review of stateful or new-mechanism slices before the last; integration review; a separate simplicity review; a correctness re-check after simplify edits. |

A non-code row also has a kind, which decides the stages; its class still
sets review depth:

- `design`: the design document written and reviewed by the Skill that owns
  it; no code delivery and no product suites.
- `cleanup`: document cleanup only, delivered without a Plan and with document
  checks: `mechanical` when links and searches prove it, otherwise `light`
  with one document review against the owning Skill's criteria, else the
  sources it documents. Executable cleanup takes its own class.
