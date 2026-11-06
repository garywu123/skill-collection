# Thinking and Delivery Review

Read this for a thinking run, an `approach-gap` finding, or a stage's review
budget.

## Budgets

`[stages.<stage>]` and `[experts.<skill>]` may set `max_reviews` and `thinking`;
the expert value wins over the stage, the stage over the global value. The run
keeps the values it started with, and `status` shows each stage's effective
values. The template gives Feature Map, Feature Plan and a
`simplification-review` expert `thinking = true` with at most 5 reviews, and
Delivery at most 2; Delivery is never a thinking run. A clean review ends the
run earlier; the budget is a ceiling, not a target.

## Thinking runs

With `--first produce`, the run starts in `draft`: the Reviewer reads the request
and its sources and returns its own approach before the Producer writes. The
draft never reaches the Producer and costs no review. Review 1 resumes that
Reviewer and compares the two solutions. `--first review`, `explore` and a
skipped review have no blind draft; the run reports why. A failed draft
recovers with `retry-review`, and a draft that changed the work tree follows
the same write guard as a review.

The event after the draft shows you its `open_questions`, never its approach.
Before the Producer runs, ask the user any question only they can answer and
pass the answer with `cross-agent note`.

The Reviewer reports a material difference between two workable approaches as
`approach-gap`; outside thinking runs the CLI demotes it to a note. Even with
`auto` adjudication it comes to you. Decide it:

- `respond` when the Producer should weigh it: the Producer `adopted` it or
  `rebutted` it with a reason. An unanswered one counts as `not-fixed`. An
  answered gap on the last revision never forces finalization.
- `accepted` only when the artifact's approach is a real `blocker` or `major`
  defect, so the Producer must change it.
- `note-only` or `rejected` when the choice does not matter for the request.

The next Reviewer answers each earlier finding with a rationale. When it keeps a
rebuttal open, the finding returns to you with both reasons: decide from the
evidence, or ask the user when the choice is product or technical direction.
Do not let the exchange run to the budget without new evidence.

## Simplification review

The interview stays in this chat. Start `general --skill simplification-review`
only for one batch whose questions the user has answered, with those answers
and their sources in the request. When the draft or the Producer raises a new
question for the user, relay it; never answer it yourself.

## Delivery review

One Producer owns every Plan segment and never delegates implementation.
Review 1 is the full code and business review, including complexity beyond what
the Plan needs: `excess` must name a smaller design that meets the same
constraints. Review 2 confirms the fixes and may still raise a missed blocker,
a regression, or excess the fixes introduced. If the budget ends with accepted
findings open, finalization applies as usual and the run is
`completed-by-orchestrator`, not an independent pass.
