# Document Taste (Gary)

Scope: English repository documents that Gary reads and reviews (designs, maps, plans, handoffs, reports). How agents talk to him in chat is in [communication-style.md](communication-style.md).

## Reader profile

Gary is a pragmatic product owner who wants a product running and correct before it is complete. He reads English as a second language and scans first: headings, tables and examples, then prose. He checks his understanding against concrete cases, thinks visually, and would rather rebuild a document than patch it. He explores loosely in conversation, but a committed document states only the conclusion.

## Document rules

1. **Plain English and named things.** Use everyday words, define a new term at first use, and name items instead of numbering them. Bad: "the oracle covers case 103". Good: "the expected results cover the CMH3 2026-11-08 IDF case".
2. **One term per concept.** Bad: "vehicle" in one section and "truck" in the next. Good: "vehicle" throughout.
3. **Current state only.** No history, patch notes, "was changed because" remarks or research leftovers; git keeps those. Bad: "Case 1 and case 2 showed that...". Good: "A day counts when the vehicle logs in at least 4 hours."
4. **One worked example per new rule.** Use real numbers or timestamps. Bad: "an outlier day is flagged". Good: "vehicle 27632 logged 5 downtime lines on 2026-11-27, above its peer line of 4, so the day counts".
5. **Tables and pictures for structure.** Parameters go in a table with explained columns; several related tables get a small diagram grouped by domain. Bad: a paragraph listing ten settings. Good: a table of setting, default and meaning.
6. **Scannable before complete.** Short paragraphs and short table cells; procedures as numbered steps; detail moves to the document that owns it. Bad: a 150-word table cell. Good: one outcome sentence in the cell, the mechanism in the Plan.
7. **One recommendation per open decision.** State the question, one example, the recommended choice and what changes otherwise. Bad: options A to E with no choice. Good: "Recommended: keep 14 days; example: ...".

## Shapes by document type

### Procedure or handoff

One heading, then numbered steps 1, 2, 3. Each step gives the exact command or input and what to check or send back. Rewrite an outdated item instead of adding to it.

### Feature map row

One short outcome a user can see, its exclusions, its weight class and the smallest proof. Implementation detail stays in the Plan.

### Review report

Conclusion first, then one line per finding in plain words. A non-obvious tradeoff gets a table or a worked example.

### Open question in a document

What is undecided, one worked example, the recommended choice, and what changes if Gary picks differently.
