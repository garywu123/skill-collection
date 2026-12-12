# Workers

CLI workers (reviewers, and executors a brief assigns to another provider) use
the `cli-worker` Skill installed beside this one: its
[scripts](../../cli-worker/scripts/) and its
[states, flags and Known Limits](../../cli-worker/references/cli.md). That
Skill knows nothing of stages; this file adds:

- **Start.** Pass `-LogDir <config log_dir>` (default `.stage-team/logs`),
  `-Visibility <config visibility>` (`host.md` may require `log`), and the
  executor's model and effort from config. Start and wait the way `host.md`
  says.
- **Names.** Run names are unique on the machine and start with config
  `run_prefix` (init writes the checkout folder name):
  `<run_prefix>-<item>-<stage>-review-<n>`, a slice round
  `<run_prefix>-<item>-<stage>-slice-<first Step>-<round>`, a discussion reply
  `<review run>-reply-<n>`. `Start-Worker.ps1` refuses a name whose record
  names another folder; never reuse another checkout's name.
- **Prompt.** From the lens's review template, whose ending line the default
  `-RequirePattern` accepts.
- **`done`** of an initial review or of an implemented-fix verification
  counts as a review; a discussion reply counts only toward its round's
  exchanges. **`invalid`** is a malformed result: no silent retry; report it
  with the log path.
- **Execution failures** (`failed`, `stalled`, `overdue`): each review round
  has at most one retry, whatever failed. Write the retry in the plan's
  review line before starting it. With the retry used, report it.
- **Unconfirmed cleanup** (`cleanup: unconfirmed`, `stop overdue`,
  `unreadable`, `runner gone`, or `busy` that does not clear), and a
  `stopped` run you did not stop to retry: no retry; report
  `cleanup_pending: <run, what is left>` to the Lead and stop. The Lead does
  the cleanup check (cli-worker, Known Limits), writes the receipt in
  STATUS.md, clears the record with `Stop-Worker.ps1 -ClearHash`, then lets
  the stage continue.
- **Logs.** A worker log is the CLI's full output, read only by status checks
  and failure diagnosis, never for the answer. When the item ends `verified`,
  the Lead runs `Clear-WorkerLogs.ps1 -Name '<run_prefix>-<item>-*' -LogDir
  <log_dir>` before its report: it deletes the logs of the item's `done` runs
  and keeps answers and records; the report names logs kept as evidence.
- **Visibility.** `window` shows each worker in a console titled
  `cli-worker: <run>`; `log` runs it hidden. Answers are
  `<log_dir>/<run>.out.md`; `Get-WorkerStatus.ps1` lists every worker on the
  machine.
