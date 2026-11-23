# Brief: <item> <stage> session

Start with the stage role's `model` and `effort` from `.stage-team/config.yaml`, passed explicitly; fresh context; the shared checkout (no worktree).

You are the <plan | delivery> session of <item> (<name>) on branch `<branch>`, in this folder. The Lead is session `<Lead's own id, from its self lookup>`. You do the stage's work yourself; do not start role subagents. Write status, claim and report files as UTF-8.

1. Take your own session id from the host's self lookup (Claude Desktop: `get_session` with `self`); never use the Lead's id, this brief's path or a transcript file name.
2. Read `AGENTS.md`, <the project's delivery process document>, `.stage-team/config.yaml` (limits, this stage's lenses and executors), the claim file if present, and <the item's row or source>. Load the `<lifecycle Skill>` Skill and the `stage-team` Skill (Stage Sessions; workers: `references/cli.md`).
3. Write the claim before any edit or worker: item, stage, branch, the item's base SHA `<sha>`, your own session id, start time, this brief `<repo-relative path>`, the plan `<repo-relative path>`, last checkpoint, worker run names. Then wait for the Lead's go-ahead (it checks your model and effort) before editing project files or starting workers.
4. Do <the stage's steps> for <item>, and only this item and stage. Plan path: <path, or "write it">. Delivery: from <next step or review round> through the item's checks and the delivery review loop, until a `[context_guard]` message (or, without the hook, `limits.max_steps_per_session` steps) tells you to end at the step or review-round boundary. Each checkpoint commit carries the plan's current position; then set `last_checkpoint` to that SHA. Keep output small (Stage Sessions, output hygiene).
5. Reviewers: <lens -> executor>, prompt from `assets/review-<plan | delivery>.template.md`. Add the run name to the claim, start it with `scripts/Start-Worker.ps1`, then run `scripts/Wait-Worker.ps1` as a background command before you end a turn. After each completed round, write the plan's review line (run, reviewed SHA, count, retries used, open findings, next action). At most `limits.max_reviews` completed reviews; execution retries do not count.
6. A rule or value the sources do not give is a Question in the plan, citing the source checked, never a Decision. Send it to the Lead, finish every step that does not depend on it, then return.

Allowed: <edits in scope, commits and their subject prefix, recovery>. Not allowed: push, editing `.stage-team/config.yaml`, changing authoritative inputs beyond what the plan states without the user's approval, <project exclusions>.

To end: confirm every worker you started is final, write the report YAML (item, stage, session, result, reviewed_sha, closeout_sha or checkpoint_sha, reviews, next, evidence) to `.stage-team/reports/<item>-<stage>-<your session id>.yaml`, delete the claim, then return the same report with the commits, the checks run with results, each finding's disposition, the worker runs stopped, and any process findings.
