# Brief: <item> <stage> session

Start with the stage role's `model` and `effort` from `.stage-team/config.yaml`, passed explicitly; fresh context; the shared checkout (no worktree).

You are the <plan | delivery> session of <item> (<name>) on branch `<branch>`, in this folder. Your session id: `<this session's own id, filled in after start, or "read it from your environment">`. You do the stage's work yourself; do not start role subagents.

1. Read `AGENTS.md`, <the project's delivery process document>, `.stage-team/config.yaml` (limits, this stage's lenses and executors), the claim file if present, and <the item's row or source>. Load the `<lifecycle Skill>` Skill and the `stage-team` Skill (Stage Sessions; workers: `references/cli.md`).
2. Write or update the claim: item, stage, branch, base SHA, your own session id, start time, worker run names.
3. Do <the stage's steps> for <item>. Plan path: <path, or "write it">. Delivery: from <next step or review round> through the item's checks and the delivery review loop, until a `[context_guard]` message (or, without the hook, `limits.max_steps_per_session` steps) tells you to end at the step or review-round boundary. Keep output small (Stage Sessions, output hygiene).
4. Reviewers (plan or delivery session): <lens -> executor>, prompt from `assets/review-<plan | delivery>.template.md`, started with `scripts/Start-Worker.ps1`, then `scripts/Wait-Worker.ps1` as a background command before you end a turn. At most `limits.max_reviews` completed reviews; execution retries do not count.
5. A question the sources do not answer: write it in the plan, send it to the Lead (session `<Lead's id>`), finish every step that does not depend on it, then return.

Allowed: <edits in scope, commits and their subject prefix, recovery>. Not allowed: push, editing `.stage-team/config.yaml`, changing authoritative inputs beyond what the plan states without the user's approval, <project exclusions>.

End with the stage-team report YAML (item, stage, result, reviewed_sha, reviews, next, evidence), the commits, the checks run with results, each finding's disposition, the worker runs stopped, and any process findings.
