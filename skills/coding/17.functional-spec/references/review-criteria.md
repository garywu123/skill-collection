# Functional Specification Review Criteria

A Functional Specification states the numbered observable requirements of a
product so an engineer can confirm intended behaviour and Feature Map authors
can assign scope without inventing it.

## Sources to check against

- The final Product Brief.
- The user's authorized discovery evidence and documents the user confirms as
  authoritative. A summary by the specification's author is not, alone,
  evidence of intent.
- The Roadmap and every Feature Map, for requirement assignment.
- The persona file when one exists; run its persona pass on `FS-QLT` and report
  those questions apart from findings.

## Bounds checks

- The gate holds: the user asked for a specification, or the MVP needs more
  than one Feature Map. Report one created unasked for a one-map product.
- Each requirement comes from a confirmed decision. Report a suggestion,
  superseded statement, or author-only summary written as a requirement, and a
  confirmed need that is missing.
- No requirement exceeds the Brief's scope or restates its product prose.
- `FS-QLT` items state subject, operating conditions, property or budget, and
  source; exact rules apart from tolerances with units; scale as a maximum to
  admit or a minimum to support; input ranges with where abnormal input is
  rejected.
- A quantity that a requirement computes, shows, admits, or stores without a
  recorded bound becomes a user question or an unresolved decision, never an
  invented bound.
- Deliberate exclusions are listed.

## Rigor checks

- Each requirement is one observable behaviour with its boundary and the
  evidence that would show it, so it can be confirmed by observation.
- Each requirement appears once, in its owning area, and none contradicts
  another.
- IDs are stable and never renumbered; a retired requirement is marked in place
  with one line of reason.
- Stories, diagrams, and examples agree with the requirements and add none.
- Every active requirement is assigned to a Map or future Roadmap row; no
  retired or missing ID is cited; each citing row's outcome still matches.
- An existing path, format, and IDs are kept unless a migration was scoped. An
  HTML file is self-contained, with each requirement ID as its element `id`.

## Not a finding

- Absent status, verification notes, traceability tables, architecture,
  component ownership, technology, delivery order, or test design. Their
  presence is the finding.
- A requirement without its own story; stories are optional.
- Missing test cases or acceptance checklists.
- A requirement for an unscheduled consumer that no source asks for.
- Word count alone; length never splits the document.
