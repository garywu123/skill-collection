# Host: Codex

The Lead runs in a local Codex Desktop or CLI session. It owns user decisions,
briefs, `STATUS.md` and reports. Use `delegation: workflow` and launch each stage
through the packaged runner. `delegation: subagent` and `delegation: session`
are unsupported by this adapter. Check for `models.codex` before running a
config that was initialized on another host.

## Models

Choose the Lead's model and reasoning effort in Codex. For example, run
`codex -m gpt-6.2-sol -c model_reasoning_effort=medium`. In the project config,
`delegation: workflow` selects the Stage Team runner. The runner takes each
delegate's `model` and `effort` from `models.codex` independently of the Lead.
Pass both fields for the stage's writer, judge and optional polish role.
See the [config defaults](../assets/config.example.yaml). Verify that each
configured model supports its effort at preflight.

The runner launches the read-only `judge` when a unit returns an unresolved
review dispute. It sends relevant evidence and both positions. The judge's
decision tells the workflow to fix, close, keep open, or ask the user.

When `models.codex.polish.advisor` names an executor, resolve it before
launch and pass `polish.advisor` as `{ "provider": "agy", "model": "<Gemini model ID>" }`.
Include `effort` if the executor sets it. At preflight, check the exact
configured Gemini model and effort. Also pass `run_prefix`, `log_dir` and
`limits.worker_timeout_minutes` when the project customizes them. The runner
fetches advice through `cli-worker` before launching the polish unit. The
polish unit checks the suggestions against the sources and applies them to
the named documents. Missing advice skips edits. Unconfirmed worker cleanup
blocks closeout.

OpenAI is the writer vendor for `executor: self`. Resolve reviewers using
the configured provider lists (Claude and Gemini by default) and the actual
writer's vendor, including when the stage assigns an external executor.

## Identity and recovery

Use the session ID supplied by the trusted `SessionStart` hook. After init,
open a fresh session if the hook did not run. The hook runs only in projects
with `.stage-team/config.yaml`. `PostCompact` points the Lead back to the
status and report. Codex does its own context compaction. The adapter
provides no token thresholds or automatic permission approvals.

## Runner

Use the run arguments in [workflow-mode.md](workflow-mode.md). Write the
arguments as UTF-8 JSON under `.stage-team/briefs/`, setting `skill` to the
installed Stage Team Skill name. The runner supplies its installed
`skill_path`. From the checkout root run:

```powershell
node '<installed stage-team skill>/scripts/run-stage.mjs' '.stage-team/briefs/<item>-<stage>.json'
```

Wait for the command, including across pending process-tool returns. Use the
runner's `STAGE_RESULT` JSON for the report and a unique report file ID (for
example a timestamp plus a short UUID). If the command exits without a
result, treat the stage as interrupted. Inspect the plan, git and worker
status before restarting. An orphaned `.stage-team/codex-run.lock` records
the last runner PID; clear it only after confirming the runner, unit and
workers are gone. A restart continues from the plan and git.

The runner starts fresh `codex exec` units sequentially. It uses the Codex
JSON schema interface for unit, adjudication and preflight results. Writers
and polish use `workspace-write`, while the adjudicator uses `read-only`.
The runner leaves the host's approval rules in force. Check project policy,
Git writes, and test commands through preflight.

## Workers

Use the bundled `cli-worker` scripts with `-Visibility log`. Keep the unit
alive while waiting for its reviewers: run `Wait-Worker.ps1 -Name <run>`
without `-MaxWaitSeconds` and keep polling its existing command session if
the tool yields. After preflight, report the observed models,
efforts and reviewer assignments to the user. The local Lead needs `node`,
the `codex` executable on `PATH`, PowerShell, and the configured reviewer
CLIs (see `cli-worker` for provider paths).
