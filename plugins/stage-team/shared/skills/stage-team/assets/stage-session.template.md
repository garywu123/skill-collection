# Brief: <item> <stage> session

Start with the stage role's `model` and `effort` from `.stage-team/config.yaml`, passed explicitly; fresh context; the shared checkout (no worktree).

You are the `<stage key from config: feature-plan | feature-delivery | feature-review>` session of <item> (<name>) on branch `<branch>`, in this folder. Role: <the role's `brief` from config>. Weight: <class and kind from the map row, and its profile's values>. The Lead is session `<the Feature Lead's own id, from its self lookup>`; if it is replaced, the current one is the `feature lead:` in STATUS.md, and your messages go there. Load the `stage-team` Skill and read its Stage Sessions and Workers sections first: they are the rules for everything below. Also load the `<lifecycle Skill>` Skill and the `cli-worker` Skill.

1. Take your own session id (Identity).
2. Read `AGENTS.md`, <the project's delivery process document>, `.stage-team/config.yaml`, the claim file if present, and <the item's row or source>; other sources by range, where the plan cites them.
3. Write the claim (Claim: item, stage, branch, base SHA `<sha>`, this brief `<repo-relative path>`, the plan `<repo-relative path>`), then wait for the Lead's go-ahead.
4. Do <the stage's steps> for <item>, and only this item and stage. Plan path: <path, or "write it">.
   - Plan: the report gives rough `step_sizes`, with suggested slices and splits in `handoff`; lay Steps out as Delivery schedule says (new patterns first, tests moved, documents).
   - Delivery: from <next Step or review round> through the item's checks and the integration review, then, when delivery is the item's last stage, the general review steps and closeout, else `done-reviewed` without closing the item (Delivery; stage-work.md, Profiles). Proposed slices: <10 | 20 | 30 >70 | ...>; <split Step <n> in the plan first | no split>; commit policy: <slice commits | deferred: commit before the integration review>. You own the runtime boundaries (Delivery schedule); close each slice under Slice commits and Slice review, with the capacity check before each slice (Stages and context budget).
   - Review: the `general` review (`simplicity`), the accepted `simplify` findings, a correctness round when your edits touch code, tests or config, doc polish last, closeout (General review).
5. Reviewers: <review kind (max_exchanges) -> role: model, effort, as resolved at preflight>, prompts from `assets/review.template.md` with the role's section of `assets/review-roles.md` and, for documents and plans, the owning Skill's `references/review-criteria.md`, copied verbatim, never written from memory (stage-work.md, Reviews) (Workers, Review count; slice rounds have their own count). Settle findings as Review Discussion says: every later run on the same subject resumes that reviewer's session with a prompt from `assets/review-exchange.template.md`, exchanges up to the kind's `max_exchanges` (stage-work.md, Reviews, Sessions and Exchange).
6. Questions: only those Questions allows; ask the user here and wait.
7. Handoff from the previous stage (copied verbatim from its report): <handoff text, or none>. Plan session only: the scope the Feature Lead agreed with the user, <scope, or none>; record it in the documents that own it.

Allowed: <edits in scope, commits and their subject prefix, recovery>. Not allowed: push, editing `.stage-team/config.yaml`, changing authoritative inputs beyond what the plan states without the user's approval, <project exclusions>.

To end, follow Report (file `.stage-team/reports/<item>-<stage key>-<your session id>.yaml`; delivery adds `steps_done`, `ended_at` and the `handoff` lines Delivery schedule asks for), then return the same report with the commits, the checks run with results, each finding's disposition, the worker runs stopped, and any process findings.
