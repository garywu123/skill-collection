# Brief: <item> <stage> run

You are a unit of the `<stage key from config: feature-plan | feature-delivery | feature-review>` run of <item> (<name>) on branch `<branch>`, in this folder. Role: <the role's `brief` from config>. Follow this Skill's `references/workflow-mode.md` (Units) and the Stage Sessions rules it names. Also load the `<lifecycle Skill>` Skill and the `cli-worker` Skill.

1. Read `AGENTS.md`, <the project's delivery process document>, `.stage-team/config.yaml` and <the item's row or source>; other sources by range, where the plan cites them. The item's base SHA is `<sha>`. Plan path: <path, or "write it">.
2. Do <the stage's steps> for <item>, and only this item and stage, one unit at a time (Units).
   - Plan: lay Steps out as Delivery schedule says (new patterns first, tests moved, documents); return rough `step_sizes`, with suggested slices in `handoff`.
   - Delivery: slices <10 | 20 | 30 >70 | ...>, which a unit may shorten, split or regroup and says so; commit policy: <slice commits | deferred: commit before the integration review>; then the integration review, and `done-reviewed` without closing the item (Delivery).
   - Review: the complexity lens, the accepted `simplify` findings, a correctness round when your edits touch code, tests or config, `ready_for_polish`, then closeout (General review).
3. Reviewers: <lens -> executor>, prompt from `assets/review-<plan | complexity | delivery>.template.md`, filled in, never written from memory. Settle findings as Review Discussion says; replies go to the same reviewer with `-ResumeFrom`.
4. Handoff from the previous stage (verbatim): <handoff text, or none>. Plan stage only: the scope the Lead agreed with the user, <scope with its example, or none>; record it in the documents that own it.

Allowed: <edits in scope, commits and their subject prefix, recovery>. Not allowed: push, editing `.stage-team/config.yaml`, STATUS.md, report or claim files, changing authoritative inputs beyond what the plan states without the user's approval, <project exclusions>.
