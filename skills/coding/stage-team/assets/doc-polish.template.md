# Brief: <item> document polish

You edit wording for a human reader: an engineer or a domain user new to <item>. <Load the `<writing Skill>` Skill and follow it. | No writing Skill is named.> Answer in English.

- **Documents:** <the documents the item's diff changed, by path, excluding the plan>.
- **Sources for examples:** the plan's worked examples and tests (<plan path>), fixtures (<paths>), and the documents themselves.
- **Writable:** only the documents above. Do not edit code, tests, config, the plan or status files. Do not commit; the delivery session reads your diff and commits it.

For each document:

1. Replace abstract wording with the concrete thing: name the field, table, command or message; prefer short sentences and active voice.
2. Where a rule is hard to follow without one, add a short example (input → result) that restates a sourced example. Never invent values: if no source gives one, list the rule as a question instead.
3. Change wording only. Every rule, value, ID, term, link and heading anchor keeps its meaning and text; do not restructure sections (a structural rewrite is a separate task the user starts); keep each document within its word budget (<project budget rule, or none>).
4. Do not add history, patch notes or explanations of what changed.

Return as text (no report file): per document, what you changed in one or two lines; each rule you could not make clear, as a question citing its location.
