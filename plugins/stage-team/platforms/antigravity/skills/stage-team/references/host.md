# Host: Google Antigravity

How the stage-team playbook runs on Antigravity (App, or the interactive `agy`
CLI; verified with `agy` 1.5.29). The Lead is the session the user started,
with any model (Orchestrator included).

## Modes

| Mode | Support |
|---|---|
| `workflow` | Supported: `run_workflow` with this Skill's runner |
| `subagent` | Partial: `invoke_subagent` with a model tier; one writer at a time |
| `session` | Not supported in v1 |

A headless `agy -p` session cannot be the Lead: it cannot ask the user.

## Lead

The Lead's conversation keeps growing and only the user can compact it, so
it stays small: it talks with the user, writes briefs and STATUS.md, and
calls the runner. It never reads source, builds, tests or runs a stage's
work itself. Start a new Lead conversation when its context gets long;
STATUS.md carries the state.

With an Orchestrator model the planner is this Lead and its executor shares
its context: the executor only runs the runner and STATUS.md edits. Set them
in App Settings > Models > Orchestrator Settings (the CLI uses its own
`/model`): a strong planner (Gemini 4 Neon High or Claude Opus)
and a light executor (Neon Low). The preflight reports which models ran.

## Identity

The Lead's id is the `Conversation ID` in its own user information block.

## Runner

Call `run_workflow` once per stage:

- `ScriptPath`: the absolute path of [scripts/stage_run.py](../scripts/stage_run.py)
  in the folder this Skill was loaded from.
- `Args`: the run arguments (workflow-mode.md); `Cwd`: the repository root;
  `Description`: `stage-team <item> <stage>`.

The host wakes the Lead when the run ends. The result is the one `Output:`
line starting `STAGE_RESULT ` followed by JSON; ignore everything else. A run cannot be resumed: an interrupted run
is started again. Approve the script once with "always"; the approval covers
this exact file, so a plugin update asks again.

## Models

`models.antigravity` holds tiers; there is no effort. Measured with an
Orchestrator (Neon) Lead: `inherit` ran the Lead's model, `pro`
Gemini 4 Hydrogen XHigh, `flash` Hydrogen High. The default
[config](../assets/config.example.yaml) gives architect and judge `inherit`,
programmer `pro`, polish `flash`. Pass them as `model` with these agents:

```json
"writer": { "model": "pro", "agent": "stage-writer" },
"judge":  { "model": "inherit", "agent": "stage-adjudicator" },
"polish": { "model": "flash", "skill": "humanizer" }
```

Writers here are Gemini (or the Lead's model with `inherit`), so reviews
resolve to Claude and Codex (SKILL.md, Gate 6).

`stage-adjudicator` is read-only by its tool list. In subagent mode pass the
role's tier as `Model` on `invoke_subagent`.

## Workers

Start a CLI worker and wait for it in one `run_command`; a worker dies with the
command that started it (`runner gone`), so never pass `-MaxWaitSeconds`:

```text
powershell -NoProfile -ExecutionPolicy Bypass -Command "& '<cli-worker>/scripts/Start-Worker.ps1' -Name <run> -WorkDir . -PromptFile <brief> -Visibility log -LogDir .stage-team/logs -Provider <provider> -Model <model> -Effort <effort>; & '<cli-worker>/scripts/Wait-Worker.ps1' -Name <run>"
```

A panel round starts all reviewers (`-StartCheckSeconds 0`), then waits for
each, in one `run_command`. An `agy` worker takes a model id from
`agy models` and no `-Effort`. A resumed run uses the same form with
`-ResumeFrom <run>` instead of `-WorkDir`. CLI paths come from the machine's `providers.json` (cli-worker,
Providers).
Wait for `run_command`'s end notice, then read the answer file. Always use
`-Visibility log` (child windows are not shown). Status checks and
`Stop-Worker.ps1` are separate commands.

## Permissions

A command the host refuses stops the unit that ran it, and the run returns
`failed`. For runs without prompts, either use the App's Turbo preset in a
checkout made for the work, or give the CLI allow rules like
[antigravity-settings.example.json](../assets/antigravity-settings.example.json)
(the first rule pre-approves the runner by its first line; add the project's
verified build and test commands). Never use
`--dangerously-skip-permissions` in a real project.

## Install

Install per project: copy the built plugin to
`<project>/.agents/plugins/stage-team/` and add `.agents/plugins/` to
`.git/info/exclude`. When another `stage-team` or `cli-worker` skill is
also listed, the Lead loads the copy
under `.agents/plugins/stage-team/` and passes its folder as `skill_path`;
units and workers use the `cli-worker` beside it.

## Gaps

- No hooks and no context notes: units size their work by Units, Size; the
  Lead watches its own context.
- No stage sessions, no run resume, no per-unit effort.
