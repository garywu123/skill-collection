# Delivery Runbook

How an item of the [delivery map](<map path>) goes from its row to verified
code. This is the project's delivery contract: steps, done criteria, stop
points and git rules. Roles, models, review limits and worker time limits live
in `.stage-team/config.yaml`.

## 0. Mode

Items are delivered on `<branch>` by the stage-team Skill with
`delegation: <workflow | session | subagent>`, one stage at a time. Runs (or sessions,
or role subagents), Leads, the claim, reviewers, questions, recovery and the reports
follow the stage-team Skill. Project specifics:

- **Top Lead** reads this runbook, the map, `.stage-team/config.yaml` and the
  status file, and for the first row that is not `verified` starts its
  Feature Lead (<when the user authorized running the rows in order | on the
  user's go-ahead>).
- **Feature Lead** aligns the item's scope with the user, then runs the
  item's sequence: the config `profiles` entry of the weight class in its map
  row (a lighter class skips stages and reviews as the stage-team Skill's
  Profiles says), else config `sequence`: a plan session, delivery sessions,
  a general review session.
- **Writer** of each stage commits on `<branch>` with subjects starting with
  the item ID (`<ID>: ...`) and keeps the item's status in its map row.

1. **Plan** (plan session). Write the Plan with the `feature-plan` Skill; the
   row and the Plan stay `planned`. The plan reviewer reviews it read-only.
   Commit the reviewed Plan (`<ID>: plan ...`).
2. **Deliver** (delivery sessions). The first one sets the row `in_progress`.
   Implement the Plan Step by Step with the `feature-delivery` Skill, in the
   slices the Feature Lead sets and adjusts; a session starts a Step only
   when it fits, and finishes every Step it starts (stage-team Skill,
   Stages and context budget, Delivery schedule).
   After each Step: <build command> and the focused tests of the changed
   code; each Step makes its own document edits. Each slice (normally one
   or two coherent Steps) ends green with a local commit and a slice review,
   unless the schedule defers it to a named later review: one correctness
   round on the slice's diff, its findings discussed with the reviewer, its
   fixes applied, checked and committed before the next slice (stage-team
   Skill, Delivery schedule, Slice commits, Slice review, Review
   Discussion).
3. **Item checks.** On the final tree: <fast suite>, <doc checks> and every
   gate the item owns ([Testing Strategy](<testing strategy path>)).
4. **Integration review** (delivery session; the last slice review carries
   it when every Step and the item checks are done). The integration reviewer
   (`rigor`) reviews the whole item diff from the base SHA, focused on how the
   slice-reviewed Steps fit together, the commits no slice review read and
   the fixes awaiting verification, until no blocking finding is open;
   the session then reports `done-reviewed` without closing the item.
5. **General review** (review session). In order: the `simplicity` reviewer
   on the whole item diff against the Plan's non-goals and recorded bounds
   (code, design, complexity, over-engineering, document readability); the `simplify` findings the session accepts, with the
   affected checks rerun; when those edits touch code, tests or config, a
   correctness round on them; last, only when a review flagged readability, a wording-only polish of the documents
   the item changed, by a fresh delegate with the polish model, with the document checks rerun.
   A finding that needs a behavior change goes back to a delivery session.
6. **Close** (review session). Record in the Plan the models and efforts that
   ran, the review counts and reviewer usage, each finding's disposition and the reviewed SHAs.
   Set the row `verified` with the commit, retire the Plan, commit, and
   report.

A review applies to the revision it read: a later edit to code, tests, config
or an authoritative meaning needs the affected checks and a new review. Three
kinds of edit do not: the wording-only polish (meaning, values, IDs and links
unchanged), the accepted `simplify` edits of step 5 and the
behavior-preserving fixes its correctness round asks for (the affected checks
and that round cover them), and the closeout bookkeeping of step 6.

## 1. Limits

<project limits not in config, for example the largest item diff; or None.>

## 2. Done

The [Testing Strategy](<testing strategy path>) owns the test rules. An item is
done when every test its Plan lists exists and passes, the item checks pass,
and the correctness and general reviews of the final revision have no open
blocking finding. No session edits a test or this file to make a check pass.

## 3. Stop And Ask

A question whose answer changes scope, an authoritative contract, limits or
authorization is a Question in the Plan, with a concrete example; the session
that meets it asks the user directly (the stage-team Skill's Questions rule).
Ordinary implementation details the session decides and records in the Plan. A blocking finding left at the review
limit, a check that still fails, or a worker still failed after recovery also
stops the stage.

## 4. Recovery

Pre-authorized only for execution failures (a worker that crashed, timed out
or returned nothing): stop it and its process tree, inspect its partial work,
retry once. A malformed result, an unexpected change in the checkout or an
exhausted review limit is not an execution failure: stop and report.

## 5. Git

- An item's diff is the union of its commits on `<branch>`; delivery
  sessions commit each green slice locally. Where commits are withheld, a
  slice review reads the tracked and untracked changes in the working tree.
- No push, merge or rebase without the user.
