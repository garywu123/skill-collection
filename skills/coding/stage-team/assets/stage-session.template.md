# Brief: <item> <stage> session

Start with the stage role's model from `.stage-team/config.yaml`, fresh context, the shared checkout (no worktree).

You are the <stage> session of <item> (<name>) on branch `<branch>`, in this folder. You do the stage's work yourself; do not start role subagents.

1. Read `AGENTS.md`, <the project's delivery process document>, `.stage-team/config.yaml` (limits, this stage's lenses and executors), the claim file if present, and <the item's row or source>. Load the `<lifecycle Skill>` Skill and the `stage-team` Skill (workers: `references/cli.md`).
2. Write or update the claim (item, stage, branch, base SHA, this session, start time, worker run names).
3. Do <the stage's steps> for <item>. Plan path: <path, or "write it">.
4. Reviewers: <lens -> executor>, started with `scripts/Start-Worker.ps1`, read-only, at most `limits.max_reviews` reviews; close them with `scripts/Stop-Worker.ps1`.
5. A question the sources do not answer: write it in the plan, finish every step that does not depend on it, then return.

Allowed: <edits in scope, commits and their subject prefix, recovery>. Not allowed: push, editing `.stage-team/config.yaml`, changing authoritative inputs beyond what the plan states without the user's approval, <project exclusions>.

End with the stage-team report YAML (item, stage, result, reviewed_sha, reviews, next, evidence), the commits, the checks run with results, each finding's disposition, the worker runs stopped, and any process findings.
