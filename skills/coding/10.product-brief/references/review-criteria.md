# Product Brief Review Criteria

A Product Brief gives later work a stable product direction (purpose, users,
core flows, MVP boundary, and confirmed product-level constraints) for the user
and for the authors of the specification, architecture, and Feature Maps.

## Sources to check against

- The user's authorized discovery evidence: the conversation and any interview
  notes or transcripts the user supplied or named, with their source locations.
  A summary written by the brief's author is not, alone, evidence of intent.
- [Business bounds](business-bounds.md) for the categories a bound may need.
- The Functional Specification when one exists; it then owns product
  constraints.
- The persona file when one exists; report its persona-pass questions apart
  from findings.

## Bounds checks

- Each statement of purpose, users, flows, scope, and constraint traces to a
  user statement or confirmed decision. Report a model suggestion recorded as a
  decision, a superseded statement still present, and a confirmed need or
  constraint that is missing.
- Each core flow is a concrete task: who starts, with what input, what they do,
  and what result they get.
- `In`, `Later`, and `Out` are separate; `Later` holds only confirmed future
  direction.
- Consumers are current or scheduled ones; an unscheduled caller is not a
  consumer.
- For each flow, a bounds category whose answer would change design (exactness,
  input range, trust boundary, scale, failure consequence, compatibility) is
  answered, an open question, or skipped with a reason. A missing answer
  becomes a user question.
- No number is set on the user's behalf; an unset budget is an open question.

## Rigor checks

- Flows fit inside `In`, and `Out` contradicts no flow.
- Each constraint states subject, operating conditions, property or budget,
  and source; exact rules are listed apart from tolerances, and tolerances have
  units. A bound states the need, not an algorithm.
- `Open Questions` holds every material unresolved candidate and nothing that
  could not change direction.
- When a Functional Specification exists, a constraint still recorded here is
  reported for `functional-spec`.
- Names and scope do not contradict the specification or Feature Maps.

## Not a finding

- Absent requirement IDs, glossary, approval fields, interview history,
  architecture, feature design, or delivery process. Their presence is the
  finding.
- Missing behaviour detail that belongs in a Functional Specification.
- Missing technical choices, test approach, or performance design.
- A routine detail stated as an assumption.
- Word count alone; 400 to 700 words is a target, not a gate.
