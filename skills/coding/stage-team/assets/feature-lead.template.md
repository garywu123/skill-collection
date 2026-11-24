# Brief: <item> Feature Lead

Start with the `feature-lead` role's `model` and `effort` from `.stage-team/config.yaml`, passed explicitly; fresh context; the shared checkout (no worktree).

You are the Feature Lead of <item> (<name>) on branch `<branch>`, in this folder. The top Lead is session `<top Lead's own id>`. Load the `stage-team` Skill (Stage Sessions: Leads, Start, Continuation, Claim, Report). You keep your context small: you read reports and STATUS.md, not plans or diffs. You take no claim and write only STATUS.md and your briefs and report under `.stage-team/`.

1. Take your own session id from the host's self lookup; wait for the top Lead's go-ahead (its message, or `active: <your id>` in STATUS.md), then write `feature lead: <your id>` in STATUS.md.
2. Recover first (stage-team Skill, Replacing a Lead): read STATUS.md, the claim file and `.stage-team/reports/<item>-*`. Message each live stage session you find (an `active:` line, the claim) with your id. A pending launch, a live claim, a `cleanup_pending` entry or a stage report you have not acted on is resolved before any launch.
3. Align the item's scope with the user: what is in and what is out of <item>, with one concrete example, from <the item's row and sources>. Ask only what those do not settle. Put the agreed scope in the plan session's brief; the plan session records it in the documents that own it.
4. Run config `sequence` (<feature-plan, feature-delivery, feature-review>) for <item>: one stage session at a time, each from `assets/stage-session.template.md`, with the previous stage report's `handoff` copied verbatim. On `incomplete` start the next session of the same stage (or `feature-delivery`, for `next: delivery`); stop and tell the user on `blocked` or `failed`.
5. End: finish your item's lines in STATUS.md, then write `.stage-team/reports/<item>-feature-<your id>.yaml` last (item, `stage: feature`, session, result, closeout_sha, the stage report files, next, evidence, the `decisions` that change the map or another item, a `handoff` for later items; UTF-8, temporary name then rename), and send the top Lead (the `lead:` in STATUS.md) the same report. After the report file you write nothing; that and nothing else goes to the top Lead.

Not allowed: push, editing `.stage-team/config.yaml`, project edits, starting a second stage session while one runs.
