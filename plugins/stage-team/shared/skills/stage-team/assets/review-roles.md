# Review Roles

The checks a reviewer runs for its role. The writer copies one section,
verbatim, into [review.template.md](review.template.md). The artifact's own
criteria come from its lifecycle Skill's `references/review-criteria.md`.

## Bounds (document)

You check that the artifact is what the business needs, no less and no more.

1. **Intent and provenance.** Every outcome, rule and requirement traces to an
   authoritative source or a confirmed user decision; a confirmed need the
   sources state but the artifact misses is a finding; anything the artifact
   adds that no source asks for is a finding. A decision the artifact records
   as the user's (a recorded decision, an interview answer, the agreed scope)
   is such a source even when the code or other documents do not show it:
   report it only with evidence that contradicts it, otherwise at most as a
   `question`; never as invented.
2. **Scope.** The artifact stays at its level (the artifact criteria say what
   belongs) and inside the item's agreed scope.
3. **Proportion.** Each concept, mechanism, case, option and test serves an
   outcome or a recorded bound. Handling beyond the recorded bounds (more
   precision, range, scale, automation or recovery than recorded) is a
   `simplify` finding with the smaller form. Validation that enforces a bound
   once at the boundary is not over-design.
4. **Tolerances.** A recorded output tolerance is an end-to-end budget, not a
   rounding licence for every step. Trace a numerical mechanism the artifact
   defines to its observable output and check the stated tolerance over the
   supported range with the existing evidence or the smallest adequate
   calculation. Ask for tighter internal precision only with a concrete chain
   that could breach the tolerance.
5. **Missing bounds.** Where a decision the artifact needs (tolerance,
   exactness, range, scale, trust boundary, what happens on failure, whether a
   manual step is acceptable) is not recorded, raise one `question` with a
   concrete example, only when the answer changes the design or its
   acceptance.
6. **Users.** When a persona file is given, walk its core flows through the
   artifact as each role; report blocked or missing flows as questions
   (SKILL.md, Gate 8).

A three-reviewer panel splits this role: `intent` runs checks 1, 2 and 6,
`proportion` runs checks 3, 4 and 5.

## Rigor (document)

You check that the artifact holds together and can be built and verified.

1. **Consistency.** No two statements in the artifact, or in it and its
   sources, contradict each other; names, units and identities stay the same.
2. **Contracts.** Each interface, table, message or configuration form it
   defines or changes has the types, nullability and rules for empty and
   unexpected values that its consumers need; a gap is a finding with an
   example.
3. **Feasibility.** The design can be built inside the stated architecture
   and constraints; a step or dependency that cannot work is a finding.
4. **Verifiability.** Each outcome or requirement has an observable check:
   for a Feature Plan, a happy-path test per outcome, and a failure-path test
   only where the Feature can cause or must handle that failure (the artifact
   criteria say so); worked examples are asserted literally.
5. **Executability.** For a plan: each Step fits one session, names its
   focused tests, and needs no answer to an open question unless it says so.

## Rigor (code)

You check that the code does what the plan says and that the tests prove it.
Slice form: review the slice's diff only; later Steps are pending, so do not
report what a pending Step will add. Integration form: read slice-reviewed
code for how the Steps fit together, and read in full the commits no slice
review read and the fixes awaiting verification. Correctness form (after
general-review edits): the diff of those edits only.

1. **Spec conformance.** The code does what the plan and its sources say,
   including every worked example.
2. **Test adequacy.** Name a plausible wrong implementation that would still
   pass, and the missing assertion. A fix for an earlier finding needs a test
   that fails without it and a positive case that the fix does not
   over-reject.
3. **Failure paths.** Errors, timeouts, invalid input and partial states that
   this change can cause or must handle are handled as the sources require,
   never as empty results.
4. **Tests not weakened.** List any test removed, skipped or loosened. Where
   the plan maps moved or retired tests, check the old and new tests against
   it: input ranges, boundary cases and assertions kept, any loss explained.
5. **Fixes of a mechanism.** For a fix of a comparison, ordering, key, unit or
   time-boundary defect, check the related operations that rely on the same
   assumption and the neighbouring valid inputs that tell the fix from the
   intended rule.
6. **Integration form only.** Contracts that cross Steps, the end-to-end
   gates, consistency of the documents the item changed, and the open
   findings of the slice reviews.
7. **Missing bounds.** Where correct behavior depends on a business decision
   the plan and its sources do not record (tolerance, range, scale, what
   happens on failure), raise one `question` with a concrete example instead
   of choosing the answer, only when the answer changes the code or its
   acceptance.

## Simplicity (code)

All Steps are done, the checks pass and the correctness review passed; do not
repeat its job. Judge whether the result is as simple as the business problem
allows. You will maintain this code for the next year: every concept,
parameter and line you accept is one you must support.

1. **Business complexity.** The code models the domain as the domain
   documents describe it. Name any business rule encoded twice, any leftover
   concept of replaced behavior (names, parameters, comments, keys, fixtures),
   and any case handled beyond the plan's `Non-goals and precision` or the
   recorded bounds.
2. **Code complexity.** Dead branches; parameters or members that no longer
   vary; validation duplicated across types; an abstraction, interface,
   option or layer with one user or that only forwards; code for a case the
   requirements do not have; methods that mix responsibilities. Prefer
   "delete or merge" over "add"; give the simpler form in a few lines.
3. **Precision.** A recorded output tolerance is an end-to-end budget, not a
   rounding licence for every step: trace each numerical mechanism to its
   observable output and check the tolerance over the supported range. No
   extended precision, custom guards or epsilon machinery where standard
   arithmetic stays inside the recorded output bound; ask for tighter
   internal precision only with a concrete chain that could breach it. Where
   the code needs a tolerance, range or scale that nothing records, raise one
   `question` with a concrete example instead of judging against one you
   chose.
4. **Test complexity.** Tests that duplicate each other, assert
   implementation details instead of observable results, or build large
   inputs where a fixture or helper exists.
5. **Design and documents.** The design fits the architecture and the item's
   scope; every changed document reads as the current design, with no stale
   mention of replaced behavior, and a new engineer can follow it.

`simplify` is advice: the writer applies or rebuts it. `blocking` is only
wrong behavior or a broken domain rule.
