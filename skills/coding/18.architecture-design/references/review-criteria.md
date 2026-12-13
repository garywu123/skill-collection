# Architecture Design Review Criteria

An Architecture Design is the single owner of durable cross-feature technical
direction that Feature Maps, Feature Plans, and delivery link instead of
restating.

## Sources to check against

- The Product Brief and the Functional Specification when present, including
  product constraints and `FS-QLT` requirements.
- The Testing Strategy when present, for verification references.
- Existing Feature Maps, Feature Plans, and any General Design, for duplicated
  or conflicting technical content.
- Manifests, configuration, and representative code; domain sources the user
  identified; supplied validation evidence.
- The persona file when one exists; limit its pass to consequences the persona
  feels (failure, upgrade, data loss) and report those questions apart.

## Bounds checks

- Every decision traces to a requirement, repository evidence, or a named
  external constraint; nothing invents business scope.
- The design is no larger than current needs. A shared abstraction, extra
  service, or document split needs current behaviour, a repository convention,
  an external boundary, or an observed constraint.
- Sound existing choices are preserved.
- A product-level budget stays with its product owner; the design links it and
  translates it into technical decisions. An unset budget is an open decision,
  not a chosen number.
- Uncertain feasibility is a bounded validation question naming the decision it
  informs, not a designed experiment.

## Rigor checks

- Each contract, data set, value, setting, and shared rule has exactly one
  owner; other documents link it.
- Each contract names its owner, consumers, and compatibility rule; dependency
  direction is consistent.
- Each material constraint states subject, operating conditions, property or
  budget, source, and a verification reference that resolves.
- Technology and deployment assumptions are compatible with the stated
  constraints.
- A split follows a domain, not a language or technology; the main design links
  every domain document.
- Each document stays near 2,500 words and states the current state only, with
  no dates, review rounds, or superseded options.

## Not a finding

- Absent requirement wording, Feature lists, delivery order, status, test
  cases, class designs, or code-level style rules. Their presence is the
  finding.
- How a constraint is measured; the Testing Strategy owns it.
- A missing layer, interface, or service for a hypothetical future need.
- Missing in-code module, file, or comment rules; `code-style` owns them.
- An open decision recorded instead of a threshold.
