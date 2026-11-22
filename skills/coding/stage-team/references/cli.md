# CLI Workers

Verified on Windows with codex-cli 0.162.1 and Windows PowerShell 5.1; the scripts were smoke-tested on 2026-11-20. Check
`codex exec --help` on a new host before relying on a flag.

## Codex Flags

| Need | Flags |
|---|---|
| Executor (writes) | `codex exec -C <workdir> -s workspace-write -c model_reasoning_effort=<effort> -o <out.md> "<prompt>"` |
| Reviewer | same with `-s read-only` |
| Not a git repo | add `--skip-git-repo-check` |
| Session id | header line `session id: ...` in the log; record it |
| Continue | `codex exec resume <session id> "<follow-up>"`; never `--last` |

Long prompts: write them to a file and pass `Read and follow <path>`.

## Start, Check And Close

Start every CLI worker through the scripts in `scripts/`; never call
`codex exec` directly from a shell tool or a background shell. A direct call
inherits an open stdin: Codex then prints `Reading additional input from
stdin...` and waits forever, with no window and no output.

```powershell
& <skill>/scripts/Start-Worker.ps1 -Name <stage>-<role> -WorkDir <repo> `
  -PromptFile <brief.md> -Sandbox read-only -Model <model> -Effort <effort> `
  -AddDir <extra dir> -Visibility window -LogDir <repo>/.stage-team/logs
```

| Script | Does |
|---|---|
| `Start-Worker.ps1` | Writes the run record `%LOCALAPPDATA%\stage-team\runs\<name>.json`, starts `Invoke-WorkerRun.ps1` in a window titled `stage-team: <name>` (or hidden with `-Visibility log`), waits `-StartCheckSeconds` (45) and prints the state. Refuses a name that is still running |
| `Invoke-WorkerRun.ps1` | Runs `codex exec ... < NUL` through a `.cmd` file, shows output in the window and appends it to `<name>.log` (UTF-8); at exit writes `exit_code`, `session_id` and the state: `done` (exit 0, non-empty `-o` file matching `-RequirePattern`, default `result state`), `invalid` (exit 0 but no match), `failed` otherwise |
| `Get-WorkerStatus.ps1` | Lists every run, or `-Name <name>`: `running`, `stalled` (no log after 2 min, or the log's last line is Codex's stdin prompt with nothing after it for 60 s; Codex always prints that prompt once at start), `overdue` (past `timeout_minutes`), `done`, `invalid`, `stopped`, `failed` (runner gone without a final state). A quiet log is reported as `LogIdleS`, not as a stall. The runner counts as alive only when its PID still has the recorded start time. Logs are read with shared access |
| `Wait-Worker.ps1` | `-Name <name>`: polls the status every 20 s and returns once the run is final or `stalled` / `overdue`. Run it as a background command so the host wakes the session; it never stops a worker |
| `Stop-Worker.ps1` | `-Name <name>`: stops the runner's whole process tree (deepest first, then the runner), only when the PID still has the recorded start time, and marks the run `stopped`; a run that already ended keeps its state |

Rules:

- Act on the start check: anything but `running` or `done` is reported to the
  user at once with the log path; a `stalled` worker is stopped and started
  again only after its cause is fixed.
- While waiting, run `Wait-Worker.ps1 -Name <name>` in the background instead
  of reading the log or polling by hand. When the user asks for progress, show
  the `Get-WorkerStatus.ps1` row.
- A retry after an execution failure (crash, `stalled`, `overdue`) does not
  count as a review.
- The `-o` file is `<LogDir>/<name>.out.md`; the record keeps `pid` for
  closing.

On timeout, `invalid`, failure, or cancel, close the run with
`& <skill>/scripts/Stop-Worker.ps1 -Name <name>` and report what it stopped.
An `invalid` run is a malformed result, not an execution failure: report it,
do not retry it silently.

Do not use `wt` for workers: its PID is the terminal's, not the worker's.

## Before Resume Or Retry

Check the workspace (what the worker already changed), running processes, and
whether the brief still holds. Resume restores the conversation, not the work.

## Prompt Footer For Workers

```text
Print `STEP n/N: <what>` before each step. Write only to the paths the brief
allows. End with: result state, files written, checks run and their results,
open questions.
```
