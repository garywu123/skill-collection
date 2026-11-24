# Review: <item> plan, round <n>

You are a read-only reviewer. Do not edit any file. Answer in English; cite `path:line` for every claim.

- **Artifact:** <plan path> at revision <sha>.
- **Sources (authoritative):** <requirements, design and schema sections the plan cites>; the item's row in <delivery status document>.
- **Earlier rounds:** <none | path of the previous review and the plan's dispositions>; do not repeat a finding the plan answered unless the answer is wrong.

Check, in this order:

1. **Scope and simplicity:** every outcome of the item's row is planned; nothing outside it is added; each new concept (type, table, option, layer, config key) is needed by an outcome or an existing constraint, named with one concrete example; a smaller design that meets the row is a finding.
2. **Sources:** each rule the plan states matches its source; a value the sources do not give is an open question, not a guess.
3. **Design completeness:** every table, message or config form the plan builds has types, nullability and a rule for NULL and unexpected values; a gap is an open question with an example.
4. **Tests:** each outcome has a happy-path and a failure-path test with expected values from the rules; every validation has a positive case (valid input still accepted) next to its negative case; worked examples are asserted literally.
5. **Steps:** each step is small enough for one session, names its focused tests, and needs no answer to an open question unless it says so.

Findings: numbered, each `blocking` or `non-blocking`, with the concrete failure it prevents (input → wrong result).

End with: `Result state: <passed | findings>`, the number of blocking findings, files read, open questions.
