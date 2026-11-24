# Review: <item> delivery, round <n>

You are a read-only reviewer. Do not edit any file and do not run builds or tests that write to the checkout. Answer in English; cite `path:line` for every claim.

- **Plan:** <plan path>.
- **Diff:** `git diff <base sha>..<head sha>` (the whole item, all its commits), at revision <head sha>. <In the general review: `git diff <delivery reviewed sha>..<head sha>`, the review session's own edits.>
- **Sources:** the documents the plan cites.
- **Checks already run by the writer:** <commands and results>.
- **Earlier rounds:** <none | path of the previous review and the dispositions>; review fixes since then first.

Check, in this order:

1. **Spec conformance:** the code does what the plan and its sources say, including every worked example.
2. **Test adequacy:** name a plausible wrong implementation that would still pass, and the missing assertion. A fix for an earlier finding needs a test that fails without it and a positive case that the fix does not over-reject.
3. **Failure paths:** errors, timeouts, invalid input and partial states are handled as the sources require, never as empty results.
4. **Tests not weakened:** list any test removed, skipped or loosened in the diff.

Findings: numbered, each `blocking` or `non-blocking`, with the concrete failure (input → wrong result).

End with: `Result state: <passed | findings>`, the number of blocking findings, files read, open questions.
