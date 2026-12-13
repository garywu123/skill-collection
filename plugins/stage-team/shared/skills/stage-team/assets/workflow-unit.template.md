# Brief: <item> <stage> run

You are a unit of the `<stage key from config: feature-plan | feature-delivery | feature-review>` run of <item> (<name>) on branch `<branch>`, in this folder. Role: <the role's `brief` from config>. Weight: <class and kind from the map row, and its profile's values>. Follow this Skill's `references/workflow-mode.md` (Units), `references/stage-work.md` and `references/workers.md`. Also load the `<lifecycle Skill>` Skill and the `cli-worker` Skill.

1. Read `AGENTS.md`, <the project's delivery process document>, `.stage-team/config.yaml` and <the item's row or source>; other sources by range, where the plan cites them. The item's base SHA is `<sha>`. Plan path: <path, or "write it">.
2. Do <the stage's steps> for <item>, and only this item and stage, one unit at a time (Units).
   - Plan: the first unit writes only the contract (scope, acceptance, `semantics`, Step outline); later units lay Steps out as stage-work.md, Plan says and return rough `step_sizes`, with suggested slices in `handoff`.
   - Delivery: slices <10 | 20 | 30 >70 | ...>, which a unit may shorten, split or regroup and says so; commit policy: <slice commits | deferred: commit before the integration review>; then the integration review in its own unit; then, when delivery is the item's last stage, the general review steps and closeout, else `done-reviewed` without closing the item (stage-work.md, Integration review, Profiles).
   - Review: the `general` review (`simplicity`), the accepted `simplify` findings, a correctness round when your edits touch code, tests or config, `ready_for_polish`, then closeout (stage-work.md, General Review).
3. Reviewers: <review kind (max_exchanges) -> role: provider, model, effort from preflight; start each with its `-Provider`, `-Model` and `-Effort`>. Build prompts verbatim from their templates, resume sessions and settle findings as stage-work.md (Reviews) and SKILL.md (Review Discussion) say.
4. Handoff from the previous stage (verbatim): <handoff text, or none>. Recorded authorizations (the user's words; each opens its whole class of edits): <list, or none>. Plan stage only: the scope the Lead agreed with the user, <scope with its example, or none>; record it in the documents that own it.

Allowed: <edits in scope, commits and their subject prefix, recovery>. Not allowed: push, editing `.stage-team/config.yaml`, STATUS.md, report or claim files, changing authoritative inputs beyond what the plan states without the user's approval, <project exclusions>.
