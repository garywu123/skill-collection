# CLI Workers

Verified on Windows with codex-cli 0.177.3, agy 1.5.30, Claude Code 2.1.346 and Windows PowerShell
5.1. Check `codex exec --help`, `agy --help`, or `claude --help` on a new host before relying on
a flag.

## Providers

| Provider | `-Provider` | CLI | Answer file | Session id |
|---|---|---|---|---|
| Codex | `codex` | `codex exec` | `-o <LogDir>/<name>.out.md` | log line `session id: ...` |
| Antigravity (Gemini and the other models `agy models` lists) | `agy` | `agy -p --output-format stream-json` | the runner writes the final `result` event's `response` | `"conversation_id"` in the log |
| Claude Code (`opus`, `sonnet`, or full model id) | `claude` | `claude -p --output-format stream-json --verbose` | the runner writes the final `result` event's `result` | `"session_id"` in the log |

Where each CLI lives is machine-local: `%USERPROFILE%\.cli-worker\providers.json`
maps a provider to its executable, and a provider it does not name is looked
up on PATH; a named path that does not exist stops the start. Create it once
per machine, never in a repository:

```json
{ "codex": "C:\\path\\to\\codex.exe", "agy": "C:\\path\\to\\agy.exe", "claude": "C:\\path\\to\\claude.exe" }
```

To add a provider (for example Copilot CLI), add one branch to
the provider switch in `scripts/Start-Worker.ps1` (its arguments, how its final
answer reaches `<name>.out.md`, its session id pattern), one row here, and its
flags below; test start, status, wait and stop with a real short run. Until
then the provider is not supported: never call its CLI directly instead.

## Codex Flags

| Need | Flags (`Start-Worker.ps1` builds them) |
|---|---|
| Read-only (default) | `codex exec -C <workdir> -s read-only -m <model> -c model_reasoning_effort=<effort> -o <out.md> "<prompt>"` |
| Writes | same with `-s workspace-write` (`-Sandbox workspace-write`) |
| Extra readable folder | `--add-dir <dir>` (`-AddDir`) |
| Not a Git repository | `--skip-git-repo-check` (`-SkipGitRepoCheck`); without it Codex refuses the folder |
| Continue a conversation | `Start-Worker.ps1 -Name <new run> -ResumeFrom <run> -PromptFile <reply>` (Resume) |

## Agy Flags

| Need | Flags (`Start-Worker.ps1` builds them) |
|---|---|
| Read-only (the only access) | `agy -p "<prompt>" --output-format stream-json --settings <LogDir>/<name>.agy-settings.json --model <model id> [--effort <effort>]` |
| Extra readable folder | `--add-dir <dir>` (`-AddDir`) |
| Continue a conversation | `--conversation <id>` (`-ResumeFrom`, Resume) |

`-Model` takes an id from `agy models` (`gemini-4-neon-high`, not the display
name); the id carries its effort, so `-Effort` is optional. The settings file
sets `toolPermission: request-review`, allows `read_file`, `git
status|diff|log|show|rev-parse|ls-files` and the read cmdlets (`Get-Content`,
`Get-ChildItem`, `Select-String`, `Test-Path`, `Get-Item`, `Resolve-Path`), and
denies `write_file`. Only the file-write deny holds: agy read-only is advisory
(Known Limits). `-Sandbox workspace-write` is refused. A result other than
`SUCCESS`, or an empty response, leaves `-o` empty, so the run is `failed`.

The prompt is always `Read and follow the brief at <path>`; the brief file
holds the task.

## Claude Flags

| Need | Flags (`Start-Worker.ps1` builds them) |
|---|---|
| Read-only (default) | `claude -p "<prompt>" --output-format stream-json --verbose --permission-prompts none --permission-mode plan --disallowedTools Edit,Write,NotebookEdit --allowedTools "Read,Glob,Grep,Bash(git status:*),..." --model <model> [--effort <effort>]` |
| Writes (`-Sandbox workspace-write`) | `claude -p "<prompt>" --output-format stream-json --verbose --permission-prompts none --permission-mode acceptEdits --model <model> [--effort <effort>]` |
| Extra readable folder | `--add-dir <dir>` (`-AddDir`) |
| Continue a conversation | `--resume <id>` (`-ResumeFrom`, Resume) |

`-Model` takes a Claude Code alias (`opus`, `sonnet`) or full model id; `-Effort` is optional (`low`, `medium`, `high`, `xhigh`, `max`). `--permission-prompts none` denies any action that would prompt rather than hanging. Under `workspace-write`, file edits auto-approve via `acceptEdits`, while shell commands follow the user's Claude Code settings/allow rules. An error result (`is_error: true`) or empty `result` leaves `-o` empty, so the run is `failed`.

## Resume

`Start-Worker.ps1 -Name <new run> -ResumeFrom <run> -PromptFile <reply>`
continues `<run>`'s conversation (`codex exec resume <session id>`, `agy
--conversation <id>`, or `claude --resume <id>`, never `--last`) as a new run: its own record (`resumed_from`, `conversation`), log
and `-o` answer, so earlier answers stay; Wait, Status and Stop work as for
any run. The earlier run must be final with confirmed cleanup and have a
session id; no other run of the conversation may be live or stopped without
confirmed cleanup (checked under a conversation lock, so two starts cannot
both pass); an unreadable record blocks unless it names another
conversation. The resumed run takes model, effort, sandbox, working folder and
`-SkipGitRepoCheck` from the earlier record (Codex resume would otherwise
fall back to the user's config); a different value passed is refused, and a
model or effort the earlier run left to the config must be passed (agy needs
only the model). Without `-LogDir` its log and answer go to the earlier run's
log folder; an explicit `-LogDir` wins. A working
folder that cannot be entered fails the run before the CLI starts. Resume takes no extra folders
(`-AddDir` is refused): folders the first run added stay readable under
read-only, not writable.

## Start, Check And Close

Start every worker through `scripts/Start-Worker.ps1`; never call the CLI
directly from a shell tool or a background shell. A direct call inherits an
open stdin: Codex then prints `Reading additional input from stdin...` and
waits forever, with no window and no output.

```powershell
& <skill>/scripts/Start-Worker.ps1 -Name <run> -WorkDir <folder> `
  -PromptFile <brief.md> -Provider codex|agy|claude -Sandbox read-only `
  -Model <model> -Effort <effort> `
  [-AddDir <dir>] [-SkipGitRepoCheck] [-Visibility window|log] [-LogDir <dir>]
```

`-Provider` is required for a fresh start (a resume takes it from the
earlier record). A model known not to run on the provider is refused before
anything starts: `codex` with `gemini-*`, `claude-*`, `opus`, `sonnet` or
`haiku`; `claude` with `gemini-*` or `gpt-*`; `agy` is not checked, since it
serves other vendors' models. `-PromptFile` is a literal path, looked up from
the caller's current folder, then from the working folder; the record keeps
its absolute path.

`-LogDir` defaults to `%TEMP%\cli-worker\logs`, outside any repository; a
caller that keeps logs elsewhere passes its own. Not under `%LOCALAPPDATA%`:
see Known Limits. Run names are
unique on the machine (one registry), so name them by task and round
(`schema-consult-1`), with a caller prefix when several checkouts run the
same task names (`repo-a-schema-consult-1`); a start refuses a name whose
record names another folder.

| Script | Does |
|---|---|
| `Start-Worker.ps1` | Deletes the old `-o` file and log (fails if one cannot be deleted), writes the run record `%LOCALAPPDATA%\cli-worker\runs\<name>.json` as `starting` with a new `start_id` and `start_deadline_utc` (now + `-StartCheckSeconds`, 45, at least 30 s), starts `Invoke-WorkerRun.ps1 -StartId <start_id>` in a window titled `cli-worker: <name>` (or hidden with `-Visibility log`), waits `-StartCheckSeconds` and prints the state (`-StartCheckSeconds 0`: at once, usually `starting`). Never writes the record after the launch. Refuses a name whose previous runner is still alive (whatever the record says), that is `starting` or `stopping`, whose runner died without a final state (stop it first), that was `stopped` with `cleanup: unconfirmed`, whose record is unreadable, or whose record names another `workdir` (names are machine-wide: prefix them per checkout) |
| `Invoke-WorkerRun.ps1` | Registers first: re-reads the record and, only if it is still `starting`, has its `-StartId` and is not past the deadline, records its own `pid`, `pid_started_utc` and `running`; otherwise, or if that write fails, exits 1 without launching the CLI. Then runs the CLI `... < NUL` through a `.cmd` file, shows output in the window and appends it to `<name>.log` (UTF-8); at exit writes `exit_code`, `session_id` and the state: `done` (exit 0, non-empty `-o` file matching `-RequirePattern`), `invalid` (exit 0 but no match), `failed` otherwise; only while the record still carries its `start_id`. The result is also kept as `result`; a run marked `stopping` or `stopped` keeps that state |
| `Get-WorkerStatus.ps1` | Lists every run, or `-Name <name>`: `unreadable` (the record exists but is damaged or lacks the identity its state needs, such as a `running` record without `pid`; never reported as absent), `busy` (its lock stayed held for 10 s; the run's state is unknown, not damaged), `starting` (until `start_deadline_utc`), `running`, `stalled` (no log after 2 min, or the log's last line is Codex's stdin prompt with nothing after it for 60 s; Codex always prints that prompt once at start), `overdue` (past `timeout_minutes`), `stopping` (`Reason: stop interrupted` when its `Stop-Worker.ps1` is gone, `stop overdue` when it is still alive after 2 min), `done`, `invalid`, `stopped`, `failed` (`Reason`: `launch failed` when no runner PID by the deadline, `runner gone` when the runner died without a final state; empty when the runner recorded it). A quiet log is reported as `LogIdleS`, not as a stall. The runner counts as alive only when its PID still has the recorded start time. Logs are read with shared access |
| `Wait-Worker.ps1` | `-Name <name>`: polls the status every 20 s and returns once the run is final or `stalled`, `overdue`, `unreadable`, or a stop was interrupted; it keeps waiting on a `starting` run until its deadline, on a stop in progress, and on `busy` for up to 5 min in a row (then returns `busy`); exit 2 only when no record exists. It returns the status row as an object (pipe it, for example to `Select-Object Name,State`) with `WaitExpired`. `-MaxWaitSeconds <n>` (default 0, no limit) returns after `n` s with exit 0, the run's real current state (`starting`, `running`, `busy`, `stopping` unchanged) and `WaitExpired: True`; call it again to keep waiting. Run it as a background command so the host wakes the session; it never stops a worker |
| `Stop-Worker.ps1` | `-Name <name>`: marks the run `stopping` with its own PID, takes one process snapshot and, only if the runner is in it with its recorded start time, stops its process tree (children started after their parent, deepest first, then the runner; identity is the PID plus the start time to the microsecond, CIM's precision; each process opened, its start time checked and killed through the same handle; a process whose start time cannot be read is left and makes cleanup `unconfirmed`), waits up to 15 s for them to go, and marks the same `start_id` `stopped` with `cleanup: confirmed` or `unconfirmed` (also after any error during cleanup). A runner that never registered is marked `stopped`, `confirmed`; a dead runner that had registered (a crash, or an interrupted stop) `stopped`, `unconfirmed`. A run that already ended keeps its state; a stop in progress is left to finish. `-ClearHash <SHA256>`: after a manual cleanup check, deletes the record only if its `Get-FileHash` is still the one in the receipt and, when readable, its runner is not alive (Known Limits) |
| `Clear-WorkerLogs.ps1` | `-Name <wildcard>` (not all runs) `-LogDir <dir>`: only runs whose recorded absolute log path is in that folder (the registry is shared by every project; a record with a relative log path is kept and listed); for each that is final with no live runner, under its lock, deletes its log, `.cmd` and agy settings file; keeps the `-o` answer and the record (resume still works). `done` qualifies; `failed`, `invalid` and `stopped` (cleanup confirmed) only with `-IncludeFailed`, since their log is the evidence. Prints `cleared`, `kept` with the reason (a record that stays locked: `busy`), or `absent` per run; `-WhatIf` previews |

Every read of a run record, and every read-change-write (start, the
runner's registration and exit, each phase of a stop), holds the record's
lock: an exclusive handle on `<name>.lock` beside it. The lock has the file
system's identity, so any casing of a name is one lock; it holds across the
user's Windows logon sessions and is released when its holder dies. Holders
keep it for one write, never during process cleanup or a worker run. A
record is replaced whole (temporary file, then swap), so no reader sees half
of one. The runner writes only while the record carries its `start_id`: a
runner that sees `stopped` or another `start_id` at registration never
launches the CLI, and one that sees another `start_id` at exit writes nothing.
A stop and the runner's result never overwrite each other: a runner that
finishes during a stop records `result`, and the run stays `stopped`. A
`running` or `stopping` record without `pid` and `pid_started_utc` is
unreadable, so a stub never passes for a run that never started.

The default `-RequirePattern` accepts a line that starts with the status
field `Result state: passed` or `Result state: findings`, the line the prompt
footer below asks for: case-insensitive, plain, `**Result state:** findings`,
bold up to a closing `**` (`**Result state: findings**`,
`**Result state: findings — 2 blocking**`), or a bold value
(`Result state: **findings**`), then the line's end or whitespace
and any note (`**Result state: findings** — 1 blocking`). An unmatched `**`, a
quote (`> Result state: ...`), `passed-over` or prose that only mentions the
field is rejected. A brief that ends otherwise passes its own
`-RequirePattern`.

## States

The start check, `Wait-Worker.ps1` and `Get-WorkerStatus.ps1` all report
these states; a start check that says `starting` means wait.

At exit the runner records `usage` = `{ total, context_last, context_peak,
context }` from the log, and `Get-WorkerStatus.ps1` shows it as `Usage`
(`total 412k (session), context 188k, peak 203k`) with `UsageScope`,
`UsageTotal`, `UsageContext` and `UsagePeak`. `total` is the provider's count
without cached reads (agy `result.usage.total_tokens`; claude input,
cache-creation and output tokens; Codex `tokens used`); `UsageScope` says
what it covers: `session` for agy and Codex (the whole conversation, earlier
resumed runs included), `run` for claude. `context_last` is the last model
call's input including cached input, the measure for whether a resume fits;
`context_peak` the largest such call of the run, for diagnosis only (agy
`step_update` events, claude calls outside subagents; Codex `null` for both);
`context` repeats `context_last` for older readers. A value the log does not
give stays `null` and never changes the state. `Minutes` is a finished run's
length (`finished_utc` minus start), else its age.

| State | Meaning and safe action |
|---|---|
| `starting` | Wait; past `start_deadline_utc` it becomes `failed` (launch failed) |
| `running` | Wait. A quiet log alone is not a stall (`LogIdleS` only shows it) |
| `done` | Read the `-o` file, never the log |
| `invalid` | Malformed answer, not an execution failure: read the `-o` file and report it; no silent retry |
| `failed` (crash or launch failure, see `Reason`), `stalled`, `overdue` | Execution failure: stop the run, then read its row again. If `Result` (or the state) is now `done` or `invalid`, the worker finished meanwhile: handle it as that state. A retry is safe only if it is still an execution failure and the stop left `cleanup: confirmed` (or the run ended on its own): fix the cause when known (`stalled`: for example an open stdin) and start once more under a new run name. With `unconfirmed`, do not retry before the cleanup check (Known Limits). How many retries are allowed is the caller's rule; without one, at most one per task |
| `stopped` | Closed by `Stop-Worker.ps1`. `Result: done` or `invalid`: the worker finished before the stop landed; handle it as that state. `Cleanup: unconfirmed`: cleanup is not confirmed (Known Limits) |
| `stopping` | A stop is in progress: wait. `Reason: stop interrupted`: run `Stop-Worker.ps1` again; it marks the run `stopped`, `cleanup: unconfirmed`. `Reason: stop overdue`: its Stop process is wedged; start no second stop: report it and do the cleanup check |
| `busy` | The record stayed locked; the run's state is unknown: do not retry, check `Get-WorkerStatus.ps1` again. If it stays busy, report it |
| `unreadable` | The record is damaged and its PID may be lost: do the cleanup check before any retry (Known Limits) |

"Stop" is `& <skill>/scripts/Stop-Worker.ps1 -Name <name>`; report what it
stopped. While waiting, run `Wait-Worker.ps1 -Name <name>` in the background
instead of reading the log or polling by hand. A caller that must wait in
the foreground and whose tool call times out (a Claude Code workflow unit or
subagent) passes `-MaxWaitSeconds 480` and calls again while `WaitExpired`
is true; a Codex unit keeps polling its existing command session; never pass
it where the worker dies with the command (Antigravity `run_command`); when the user asks for
progress, show the `Get-WorkerStatus.ps1` row. Do not use `wt` for workers:
its PID is the terminal's, not the worker's.

## Known Limits

- Cleanup is confirmed only as far as `Stop-Worker.ps1` can see: the
  runner's process tree at the stop. A runner that died without a result, or
  a child that left the tree, is not covered (no Windows job object). With
  `cleanup: unconfirmed`, `stop overdue`, `unreadable`, or a run `failed`
  with `runner gone`, do the cleanup check: look for a CLI process
  (`codex.exe`, `agy.exe`, `claude.exe`) left with the worker's workdir and stop any you find.
  Then write a cleanup receipt where the caller keeps durable notes (run
  name, the record's text or, if unreadable, that fact, its `Get-FileHash`,
  and what the check found), and only after that run
  `Stop-Worker.ps1 -Name <run> -ClearHash <hash>`, which deletes exactly that
  record and frees the name. A `result` of `done` or `invalid` in the receipt
  is handled as that state before any retry.
- `Stop-Worker.ps1` inspects one process snapshot: a descendant created
  after the snapshot, or outside the runner's tree, needs the check above.
- Scripts of different versions do not share their locking, and a session
  keeps the script paths it loaded: replace or move the scripts (deploy) only
  while no run is `starting`, `running` or `stopping` or has unconfirmed
  cleanup, and no session that loaded the previous instructions is still
  mid-task (let it finish, or have it reload them, before the deploy).
- Agy read-only is advisory. Under `toolPermission: request-review`, headless
  agy denies its `write_file` tool but runs any shell command, allowlisted or
  not (`python -c`, `powershell -File`, a write through Python), and a
  `command(...)` deny rule misses a chained command (`a; python ...`).
  Tried and rejected (agy 1.5.30, Windows): `strict` denies every read too,
  an `ask` rule on `command(*)` overrides the command allowlist, and
  `--sandbox` still lets a command write in the workspace. Saved "always allow" grants also
  apply. Treat agy output as untrusted, never rely on it for isolation, and
  check the workspace after the run; use `codex` or `claude` when a review
  must not run commands or write.
- The runner's `.cmd` file and command line use the Windows default code
  page, so a path with non-ASCII characters may fail before the worker starts.
- A packaged (MSIX) host such as the Claude desktop app redirects new
  folders under `%LOCALAPPDATA%` into its own package storage. Codex then
  sees a reparse point and refuses an `-o` file there ("path contains a
  reparse point"), so `-LogDir` never points under `%LOCALAPPDATA%`; `%TEMP%`
  and repository folders work. The run registry is redirected the same way:
  runs started from such a host are visible to `Get-WorkerStatus.ps1` only
  inside that host, not from an ordinary terminal.

## Before Resume Or Retry

Check the workspace (what the worker already changed), running processes, and
whether the brief still holds. Resume restores the conversation, not the work.

## Prompt Footer

End every brief with this footer unless the caller gives its own ending (and
then its own `-RequirePattern`):

```text
Print `STEP n/N: <what>` before each step. Write only to the paths the brief
allows. End with a line `Result state: passed` (all done) or
`Result state: findings` (something left open), then files written, checks
run and their results, open questions.
```
