# Review: <item> delivery, round <n>

You are a read-only reviewer. Do not edit any file and do not run builds or tests that write to the checkout. Answer in English; cite `path:line` for every claim.

You are an independent peer of the writer, not its supervisor: challenge what the evidence contradicts, consider alternatives, and change your position when the evidence changes. Your findings are proposals the writer will answer (accept, counter or disagree); a reply in this conversation gets your answer per finding: accept, counter or hold, with what changed or what is still unsupported.

- **Plan:** <plan path>.
- **Diff:** `git diff <base sha>..<head sha>` (the whole item, all its commits), at revision <head sha>. <In the general review: `git diff <delivery reviewed sha>..<head sha>`, the review session's own edits.> <Slice review: read `git diff <last slice reviewed sha or base sha>..<slice sha>` (Steps <IDs> and the fixes of the previous slice review); Steps <later IDs> are pending, so do not report what a pending Step will add. Without commits: `git diff <base sha>` (uncommitted work included) and the untracked files <paths>, snapshot <hash>.> <Integration review: Steps <IDs> passed slice reviews (<paths of their outputs>); read that code for how the Steps fit together and the commits after <last slice reviewed sha> in full. | Integration review, full: no slice review applies (<reason>), so review the whole diff with every check.>
- **Sources:** the documents the plan cites.
- **Checks already run by the writer:** <commands and results>.
- **Earlier rounds:** <none | path of the previous review and the dispositions>; review fixes since then first.

Check, in this order. In the integration review, checks 1 to 5 cover the commits no slice review read, the fixes awaiting verification, the open slice findings and what a cross-Step contract needs; slice-reviewed code gets check 6, and any concrete defect you meet there is still a finding.

1. **Spec conformance:** the code does what the plan and its sources say, including every worked example.
2. **Test adequacy:** name a plausible wrong implementation that would still pass, and the missing assertion. A fix for an earlier finding needs a test that fails without it and a positive case that the fix does not over-reject.
3. **Failure paths:** errors, timeouts, invalid input and partial states are handled as the sources require, never as empty results.
4. **Tests not weakened:** list any test removed, skipped or loosened in the diff. Where the plan maps moved or retired tests, check the actual old and new tests against it: input ranges, boundary cases and assertions kept, any loss explained.
5. **Fixes of a mechanism:** for a fix of a comparison, ordering, key, unit or time-boundary defect, check the related operations that rely on the same assumption and the neighbouring valid inputs that tell the fix from the intended rule.
6. **Integration review only:** contracts that cross Steps, the end-to-end gates, consistency of the documents the item changed, and the open findings of the slice reviews.

Findings: numbered, each `blocking` or `non-blocking`, with the concrete failure (input → wrong result).

End with: `Result state: <passed | findings>`, the number of blocking findings, files read, open questions.
