# Stage Team Plugin

The stage-team Skill packaged as a plugin, so a host's own agent can be the
Lead of the formal development workflow: it aligns scope with the user, runs
each Feature through plan, delivery and general review in fresh units, has
them reviewed by other vendors' models through `cli-worker` (a `bounds` and
`rigor` panel or one reviewer on planning artifacts, as the stage's review
kind sets), stops on Questions, and keeps
`STATUS.md` and reports.

The plugin is the only source of both its skills: `stage-team` and
`cli-worker` live in `shared/skills/`. Use `stage-team:cli-worker` for a
one-off consult or review by another model.

## Layout

| Path | Holds |
|---|---|
| `shared/skills/stage-team/` | the host-neutral playbook: `SKILL.md` (roles, gates, routing), references per delegation mode, stage work, workers, init, and the templates |
| `platforms/claude/` | `.claude-plugin/plugin.json`, `skills/stage-team/references/host.md`, the config defaults, the runner `workflows/stage-run.js` and `hooks/hooks.json` with `scripts/hooks/stage_hooks.py` (session id, context notes, subagent cap, opt-in run approval) |
| `platforms/codex/` | Codex manifest, model defaults, session and compaction hooks, and the `codex exec` adapter for the stage runner |
| `platforms/antigravity/` | `plugin.json`, the custom agents `stage-writer` and `stage-adjudicator`, `skills/stage-team/references/host.md`, the runner `skills/stage-team/scripts/stage_run.py` and a permissions example; stopped, not deployed |
| `marketplace/claude/` | the local marketplace file the build puts beside the Claude plugin |
| `marketplace/codex/` | the local marketplace file the build puts beside the Codex plugin |
| `tests/` | runner cases for both runners, the hook tests, the cli-worker name check and the static checks |
| `dist/` | build output, ignored by git |

Each platform supplies `skills/stage-team/references/host.md` and
`assets/config.example.yaml`: how that host starts delegates, waits, binds
models and runs the runner. The Codex build packages the same stage runner
used by Claude Code, with a Codex transport for its agents.

## Build and Check

```powershell
powershell -ExecutionPolicy Bypass -File scripts/build-plugin/Build-Plugin.ps1 -Platform all
powershell -ExecutionPolicy Bypass -File plugins/stage-team/tests/Test-Plugin.ps1
claude plugin validate --strict plugins/stage-team/dist/claude
& "$env:LOCALAPPDATA\agy\bin\agy.exe" plugin validate --strict plugins/stage-team/dist/antigravity/stage-team
```

The build copies `shared/`, then the platform folder; a file from two sources fails
the build. `Test-Plugin.ps1` checks links, frontmatter, word budgets, JSON,
the manifest keys and that `shared/` names no host mechanism, then runs
`run_py_cases.py`, `run_js_cases.mjs` (Claude and Codex runner cases plus
Codex hook and adapter checks, needs `node`), `test_hooks.py` and
`Test-WorkerNameGuard.ps1`.

## Install on Codex

From the Skill Collection repo, build and add the local marketplace:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/build-plugin/Build-Plugin.ps1 -Platform codex
$market = (Resolve-Path 'plugins/stage-team/dist/codex').Path
codex plugin marketplace add $market
codex plugin add stage-team@skill-collection-local
codex plugin list --marketplace skill-collection-local
```

For a stable release, copy the complete `dist/codex` marketplace layout to
a dedicated release directory and use that directory as `$market`. Codex
installs its own copy under `$CODEX_HOME/plugins/cache/`.

Open a new local session in the target project, then:

1. Review the plugin hooks via `/hooks` in the CLI or **Settings > Hooks**
   in Codex Desktop.
2. Set the Lead's model and reasoning effort in Codex. For example, use
   `codex -m gpt-6.2-sol -c model_reasoning_effort=medium`.
   The project's `delegation: workflow` selects the Stage Team runner.
3. Invoke the plugin's Stage Team Skill from `/skills` or the composer
   and ask for `stage-team init`. If the project already has a Claude-only
   config, add `models.codex`, use `visibility: log`, and check reviewer lists against the
   [Codex example](platforms/codex/skills/stage-team/assets/config.example.yaml).
4. Start a new session after init so the session hook sees the project config.
   Invoke the Skill for one item. The Lead uses the
   [Codex host instructions](platforms/codex/skills/stage-team/references/host.md).

For document polish, the Codex defaults ask Gemini 4 Neon Low for suggested
edits. GPT-6.1 Terra applies and checks the suggestions.

To update a local release, rebuild it, update the directory the marketplace
points to, and run `codex plugin add stage-team@skill-collection-local` again.
Bump the manifest version for a published release, then open a new session
and re-review changed hooks when Codex prompts. The `marketplace upgrade`
command applies to Git marketplace sources. Use
`codex plugin remove stage-team@skill-collection-local` to uninstall.
The repository's machine-wide plugin deployment script targets Claude Code.
Codex uses the commands above.

## Install on Claude Code

For this machine, deploy with `scripts/deploy-plugin/Deploy-Plugins.ps1`
(the repository's `skill-deployment` Skill): it copies `dist/claude/` to a
release snapshot and points a user-scope marketplace at it, so a rebuild does
not reach running sessions. Claude Code reads a local marketplace in place,
so a marketplace added on `dist/claude/` itself picks up every rebuild after a
restart or `/reload-plugins`. Install for one project that way, from that
project's folder:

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
4. Invoke `/stage-team:stage-team` for one item.

Uninstall from the same folder:

```powershell
claude plugin uninstall --scope local stage-team@skill-collection-local
claude plugin marketplace remove skill-collection-local
```

## Install on Antigravity

This overlay is stopped and not deployed (see the Layout table); the steps below
are kept for reference.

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
