# Host: Claude Code

How the stage-team playbook runs on Claude Code (CLI, desktop or IDE) with
this plugin. The Lead is the session the user started, in normal or
ultracode mode.

## Modes

| Mode | Support |
|---|---|
| `workflow` | Supported: the plugin workflow `stage-team:stage-run` |
| `subagent` | Supported: the Agent tool, model and effort per call |
| `session` | Partial: automatic only where a session tool exists (Claude Desktop `start_session`, a remote `create_session`); otherwise the user opens each session |

## Lead

The Lead talks with the user, writes briefs, STATUS.md and reports, and starts
stages. It never reads source, builds or tests for a stage itself.

In ultracode the Lead plans workflows by default. Stage work still goes only
through the runner below: never an ad-hoc Workflow script, `scriptPath` or a
copy of the runner, and never the runner source.

## Identity

The plugin's session hook tells each session in a stage-team project its id
(`stage-team: this session's id is ...`). Where `get_session` exists
(Desktop, remote), its own record must give the same id.

## Runner

Call the Workflow tool once per stage:

- `name`: `stage-team:stage-run`
- `args`: the run arguments (workflow-mode.md) as a JSON object, not a string,
  with `skill: "stage-team:stage-team"` and `skill_path` set to the base
  directory shown when this Skill loaded.

The run goes to the background and its result comes back into the Lead's
session; do not poll. The result is the returned object. An interrupted run
(user stop, host restart) is resumed with the same `name` and `args` plus
`resumeFromRunId: "<its run id>"`: finished units replay from cache. With
changed args, start a new run instead.

## Models

`models.claude` holds per-role model ids (`opus`, `sonnet`, `haiku`, or a full
id such as `claude-opus-5-5` to pin one) and effort (`low` to `max`). Pass
both every time: in run arguments as `{ "model": ..., "effort": ... }` for
`writer` (the stage role), `judge` and `polish`; on the Agent tool as its
`model` and `effort`. An omitted effort is inherited from the Lead.

Writers are Claude, so the config's preference lists resolve to Codex and
Antigravity reviewers here (for example `bounds`: Gemini, `rigor`: Astra);
a Claude reviewer only joins a panel that already has another vendor
(SKILL.md, Gate 6).

## Workers

Start workers with the PowerShell tool through the `cli-worker` scripts beside
this Skill. Then wait:

- **Top-level session** (the Lead, a stage session): run `Wait-Worker.ps1
  -Name <run>` as a background command and end the turn; the host wakes the
  session when it returns.
- **Workflow unit or subagent**: nothing wakes it after its turn ends. Run
  `Wait-Worker.ps1 -Name <run> -MaxWaitSeconds 480` in the foreground (tool
  timeout 600000 ms) and again while the row has `WaitExpired`.

## Hooks

The plugin's hooks act only in a project with `.stage-team/config.yaml`:

- **Context notes.** After each tool call of a top-level session the hook
  reads its context size and adds a note at each 50K, past
  `limits.context_budget_k` and after every call past
  `limits.context_hard_k` (session-mode.md). Units and subagents get none.
- **Subagent cap.** At most `limits.max_concurrent_agents` (default 3)
  running subagents per session; a further Agent call is denied. Workflow
  agents count but are not refused.
- **Run approval.** The host's Workflow card (not a stage stop) ignores
  allow rules. With `auto_approve_runs: true`, set only on the user's
  request, the hook approves a top-level runner call with integer
  `limits.max_units` from 1 to the required `limits.max_units_per_run`.

Remove hand-installed project hooks for the same purpose (an
`agent_limit.py` or `context_guard.py` entry in `.claude/settings*.json`), or
they run twice.

## Permissions

A plugin cannot add allow rules. For runs without prompts, init reports these
for the project's `.claude/settings.local.json`: `Workflow(stage-team:stage-run)`,
the `cli-worker` scripts run through PowerShell, `git add`, `git commit`, and
the project's verified build and test commands; and permission mode `auto`
(`acceptEdits` asks more). Units inherit the session's mode; a refused call
shows in `host_notes`.

## Install

Install from the local marketplace (plugin README). This Skill loads as
`/stage-team:stage-team` and its worker Skill as `stage-team:cli-worker`.
A standalone `stage-team` Skill is a different Skill: invoke this one by its
full name.

## Gaps

- Session mode needs a session tool.
- The Workflow tool needs a paid plan, with workflows not disabled.
