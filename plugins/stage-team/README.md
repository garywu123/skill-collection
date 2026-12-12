# Stage Team Plugin

The stage-team Skill packaged as a plugin, so a host's own agent can be the
Lead of the formal development workflow: it aligns scope with the user, runs
each Feature through plan, delivery and general review in fresh units, has
them reviewed by Codex through `cli-worker`, stops on Questions, and keeps
`STATUS.md` and reports.

The standalone Skills in `skills/coding/stage-team/` and
`skills/coding/cli-worker/` are unchanged by this plugin; `cli-worker` is the
plugin's source for its second skill.

## Layout

| Path | Holds |
|---|---|
| `shared/skills/stage-team/` | the host-neutral playbook: `SKILL.md` (roles, gates, routing), references per delegation mode, stage work, workers, init, and the templates |
| `platforms/claude/` | `.claude-plugin/plugin.json`, `references/host.md`, the config defaults, the runner `workflows/stage-run.js` and `hooks/hooks.json` with `scripts/hooks/stage_hooks.py` (session id, context notes, subagent cap) |
| `platforms/antigravity/` | `plugin.json`, the custom agents `stage-writer` and `stage-adjudicator`, `references/host.md`, the runner `scripts/stage_run.py` and a permissions example; stopped, not deployed |
| `marketplace/claude/` | the local marketplace file the build puts beside the Claude plugin |
| `tests/` | runner cases for both runners, the hook tests, the cli-worker name check and the static checks |
| `dist/` | build output, ignored by git |

Each platform supplies `skills/stage-team/references/host.md` and
`assets/config.example.yaml`: how that host starts delegates, waits, binds
models and runs the runner. Codex comes later.

## Build and Check

```powershell
powershell -ExecutionPolicy Bypass -File scripts/build-plugin/Build-Plugin.ps1 -Platform all
powershell -ExecutionPolicy Bypass -File plugins/stage-team/tests/Test-Plugin.ps1
claude plugin validate --strict plugins/stage-team/dist/claude
& "$env:LOCALAPPDATA\agy\bin\agy.exe" plugin validate --strict plugins/stage-team/dist/antigravity/stage-team
```

The build copies `shared/`, then `skills/coding/cli-worker/` to
`skills/cli-worker/`, then the platform folder; a file from two sources fails
the build. `Test-Plugin.ps1` checks links, frontmatter, word budgets, JSON,
the manifest keys and that `shared/` names no host mechanism, then runs
`run_py_cases.py`, `run_js_cases.mjs` (needs `node`), `test_hooks.py` and
`Test-WorkerNameGuard.ps1`.

## Install on Claude Code

Build first. The marketplace reads `dist/claude/` in place, so a rebuild
reaches the installed plugin after a restart or `/reload-plugins`. Install
for one project, from that project's folder:

```powershell
claude plugin marketplace add --scope local D:\path\to\skill-collection\plugins\stage-team\dist\claude
claude plugin install --scope local stage-team@skill-collection-local
```

Use `--scope user` on both to enable it everywhere; the hooks then still act
only in projects with `.stage-team/config.yaml`. In the project:

1. Remove hand-installed hooks for the same purpose (`agent_limit.py`,
   `context_guard.py` entries in `.claude/settings*.json`).
2. Run `/stage-team:stage-team init`, or write `.stage-team/config.yaml` from
   `skills/stage-team/assets/config.example.yaml` with `run_prefix` filled in.
3. Add the allow rules init reports (host.md, Permissions) to
   `.claude/settings.local.json`.
4. Invoke `/stage-team:stage-team` for one item. `/stage-team` still opens a
   standalone Skill of that name if one is deployed.

Uninstall from the same folder:

```powershell
claude plugin uninstall --scope local stage-team@skill-collection-local
claude plugin marketplace remove skill-collection-local
```

## Install on Antigravity

Install per project, so the plugin's files are inside the workspace:

```powershell
$project = 'D:\path\to\project'
Copy-Item -Recurse plugins\stage-team\dist\antigravity\stage-team "$project\.agents\plugins\stage-team"
Add-Content "$project\.git\info\exclude" '.agents/plugins/'
```

Then, in the project:

1. Open an Antigravity App or `agy` session (any model, including an
   Orchestrator model) and run `stage-team init`, or write
   `.stage-team/config.yaml` from
   `skills/stage-team/assets/config.example.yaml` (the Antigravity
   defaults) with `run_prefix` filled in. Worker CLI paths come from
   `%USERPROFILE%\.cli-worker\providers.json` on each machine (cli-worker,
   Providers).
2. For runs without prompts, use the App's Turbo preset in a checkout made
   for the work, or CLI allow rules from
   `skills/stage-team/assets/antigravity-settings.example.json`.
3. Ask the Lead to use the stage-team Skill under `.agents/plugins/stage-team/`
   for one item.

Uninstall by deleting `<project>\.agents\plugins\stage-team\`. To update,
rebuild and copy again; the runner script then needs approval again.
