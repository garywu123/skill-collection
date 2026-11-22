# Persona

A persona set describes the roles that use the product or read its output. It
is used to ask better business questions, never to answer them. This file is
the only owner of the persona rules; other Skills link here.

## Find The Roles

Derive the role list from the product, not from one obvious user:

- people who do the daily tasks;
- people who install, configure, back up, or upgrade it;
- consumers of its output: other programs (API clients, add-ons, imports,
  exports, feeds) are written as the developer or operator who maintains
  them;
- anyone whose work fails when the product is wrong.

Look for evidence in the README, API description, export and integration
features, configuration, and the user's words. Merge roles only when they
care about the same things; split a role whose tasks have different concerns,
such as daily use and upgrading. Keep at most four roles. Mark each role
`confirmed` (the user said so) or `inferred` (from product evidence, with the
location); `explore` asks the user to confirm inferred roles.

## File

Default path `docs/persona.md`, one section per role:

- **Who**: role and context, such as "warehouse shift manager, 40 AGVs".
- **A day**: the tasks they do with the product, in order, with real inputs.
- **Cares about**: what they check first, what they measure the product by.
- **Cannot accept**: failures, delays, errors, or changes that stop their work.
- **Source**: the turn, file, or line each statement comes from.

## Rules

1. Statements about a role come only from the user or a located source. A
   statement without a source is removed or asked; never fill a gap from
   general knowledge.
2. An empty or unsourced **Cannot accept** means the role is unfinished: list
   it as a question for the user, not as an answer.
3. Build the set in `explore` after core flows are confirmed and before
   business bounds. Read it back and wait for confirmation.
4. A persona pass returns questions and risks, not requirements. Material
   questions go to the user; the answer, not the question, enters a document.
5. The reviewer reads the persona file and the artifact, not the conversation
   or an answer key.

## Persona Pass

One reviewer session plays every role in turn. For each role, in its own
section:

1. Restate the role's **A day** and **Cannot accept** in two or three lines
   before reading the artifact, so the role does not drift into the previous
   one.
2. Walk the day through the artifact. For each task ask: what would this role
   need to see, decide, or trust that the artifact does not say? For each
   **Cannot accept** item ask: what bound or rule would prevent it?
3. Keep at most three questions per role.

Then merge across roles, drop duplicates, and report at most seven items, each
with the role, the task, the question, and why it would change direction,
scope, a bound, or acceptance. Skip items that would change nothing.

Owner Skills apply the pass in `review` with their own focus:

| Skill | Focus |
|---|---|
| product-brief | missing roles, flows, bounds |
| functional-spec | quality values (`FS-QLT`): precision, range, capacity, compatibility |
| architecture-design | consequences only: failure, upgrade, data loss as each role feels them |
| feature-map | MVP missing a flow a role cannot work without; order |
| feature-plan | acceptance scenarios and non-goals |
| simplification-review | reuse the roles as business context instead of re-interviewing |
