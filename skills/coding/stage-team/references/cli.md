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
| Continue | `codex exec resume <session id> -m <model> -c model_reasoning_effort=<effort> -c sandbox_mode=read-only "<follow-up>"`; never `--last` |

Long prompts: write them to a file and pass `Read and follow <path>`.

Resume does not keep the original model, effort or sandbox: without the flags
it falls back to the user's Codex config (a reviewer started on `gpt-6.2-sol`,
read-only, came back as `gpt-6-astra`, `workspace-write`). Always pass all
three. Resume takes no `-s` or `-C` (codex-cli 0.171.0 does take `-o`; check
`codex exec resume --help`), so write the line to a `.cmd` file ending in
`< NUL` and run it from the worker's workdir. `Start-Worker.ps1` does not
resume; an acceptance review round always starts a fresh session.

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
| `Start-Worker.ps1` | Deletes the old `-o` file and log (fails if one cannot be deleted), writes the run record `%LOCALAPPDATA%\stage-team\runs\<name>.json` as `starting` with a new `start_id` and `start_deadline_utc` (now + `-StartCheckSeconds`, 45, at least 30 s), starts `Invoke-WorkerRun.ps1 -StartId <start_id>` in a window titled `stage-team: <name>` (or hidden with `-Visibility log`), waits `-StartCheckSeconds` and prints the state (`-StartCheckSeconds 0`: at once, usually `starting`). Never writes the record after the launch. Refuses a name that is still starting or running |
| `Invoke-WorkerRun.ps1` | Registers first: re-reads the record and, only if it is still `starting`, has its `-StartId` and is not past the deadline, records its own `pid`, `pid_started_utc` and `running`; otherwise, or if that write fails, exits 1 without launching codex. Then runs `codex exec ... < NUL` through a `.cmd` file, shows output in the window and appends it to `<name>.log` (UTF-8); at exit writes `exit_code`, `session_id` and the state: `done` (exit 0, non-empty `-o` file matching `-RequirePattern`), `invalid` (exit 0 but no match), `failed` otherwise |
| `Get-WorkerStatus.ps1` | Lists every run, or `-Name <name>`: `starting` (until `start_deadline_utc`), `running`, `stalled` (no log after 2 min, or the log's last line is Codex's stdin prompt with nothing after it for 60 s; Codex always prints that prompt once at start), `overdue` (past `timeout_minutes`), `done`, `invalid`, `stopped`, `failed` (`Reason`: `launch failed` when no runner PID by the deadline, `runner gone` when the runner died without a final state; empty when the runner recorded it). A quiet log is reported as `LogIdleS`, not as a stall. The runner counts as alive only when its PID still has the recorded start time. Logs are read with shared access |
| `Wait-Worker.ps1` | `-Name <name>`: polls the status every 20 s and returns once the run is final or `stalled` / `overdue`; a `starting` run is waited on until its deadline. Run it as a background command so the host wakes the session; it never stops a worker |
| `Stop-Worker.ps1` | `-Name <name>`: stops the runner's whole process tree (deepest first, then the runner), only when the PID still has the recorded start time, and marks the run `stopped`; a run that already ended keeps its state |

Every read-change-write of a run record (start, the runner's registration
and exit, stop) holds a named mutex per run name, so a stop is never
overwritten by a runner still starting: that runner sees `stopped` and never
launches codex. A delayed runner whose `start_id` was replaced by a newer
start under the same name never launches either.

The default `-RequirePattern`, for every worker, accepts only a whole line
`Result state: passed` or `Result state: findings`, the line the prompt
footer below and the review templates ask for: case-insensitive, plain,
`**Result state: findings**` or `**Result state:** findings`, optionally
followed by ` — <note>`. An unmatched `**`, a quote (`> Result state: ...`),
`passed-over` or prose that only mentions the field is rejected. A brief that
ends otherwise passes its own `-RequirePattern`.

What the stage session does for each state. The start check, `Wait-Worker.ps1`
and `Get-WorkerStatus.ps1` all use this table; a start check that says
`starting` means wait, not escalate.

| State | Action |
|---|---|
| `starting` | Wait; past `start_deadline_utc` it becomes `failed` (launch failed) |
| `running` | Wait. A quiet log alone is not a stall (`LogIdleS` only shows it) |
| `done` | Read the `-o` file, never the log; it counts as a review |
| `invalid` | Malformed result, not an execution failure: read the `-o` file, tell the Lead; no silent retry |
| `failed` (crash or launch failure, see `Reason`), `stalled`, `overdue` | Execution failure: stop the run. Each review round has at most one retry, whatever failed: a failed launch and the stall of its retry together use that one retry. If the round's retry is unused, first write it in the plan's review line (so it survives an interruption), fix the cause when known (`stalled`: for example an open stdin), then start once more under a new run name; the retry counts no review. If the retry is used: tell the Lead with the log path |
| `stopped` | Closed by `Stop-Worker.ps1`; tell the Lead unless the stage session stopped it to retry |

"Stop" is `& <skill>/scripts/Stop-Worker.ps1 -Name <name>`; report what it
stopped.

- While waiting, run `Wait-Worker.ps1 -Name <name>` in the background instead
  of reading the log or polling by hand. When the user asks for progress, show
  the `Get-WorkerStatus.ps1` row.
- The `-o` file is `<LogDir>/<name>.out.md`; the record keeps `pid` for
  closing.

Do not use `wt` for workers: its PID is the terminal's, not the worker's.

## Known Limits

- A dead runner or a `stopped` record does not prove that every descendant
  process is gone (no Windows job object): keep the claim until cleanup is
  confirmed, for example no `codex.exe` left with the worker's workdir.
- The runner's `.cmd` file and command line use the Windows default code
  page, so a path with non-ASCII characters may fail before the worker starts.

## Before Resume Or Retry

Check the workspace (what the worker already changed), running processes, and
whether the brief still holds. Resume restores the conversation, not the work.

## Prompt Footer For Workers

```text
Print `STEP n/N: <what>` before each step. Write only to the paths the brief
allows. End with a line `Result state: passed` (all done) or
`Result state: findings` (something left open), then files written, checks
run and their results, open questions.
```
