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
  `<run_prefix>-<item>-<stage>-<subject>-<role>-s<session>-<n>`. `<subject>`
  is `doc` (document or plan), `slice<first Step>`, `integration`, `general`
  or `correctness`; `<session>` counts reviewer sessions on that subject
  (stage-work.md, Reviews, Sessions); `<n>` counts runs in the session: `1`
  the first review, then each exchange, verification or later round, every
  one started with `-ResumeFrom` the session's previous run. Example:
  `shop-F30-feature-plan-doc-bounds-s1-3`. `Start-Worker.ps1` refuses a name
  whose record names another folder; never reuse another checkout's name.
- **Prompt.** Built as stage-work.md, Reviews says, from
  [review.template.md](../assets/review.template.md) or
  [review-exchange.template.md](../assets/review-exchange.template.md),
  whose ending line the default `-RequirePattern` accepts. A worker reads
  only its prompt and the project files it names, so copy role checks and
  artifact criteria into the prompt instead of pointing at Skill folders.
- **Panel.** Start every reviewer of a panel round, then wait for each (the
  way `host.md` says); their runs share nothing but the revision.
- **`done`** of a first review or of a required re-review round (a resumed
  verification run the plan calls a round, such as a slice re-review) counts
  as a review; an exchange counts toward its round's `max_exchanges`; a plain
  verification reply counts toward neither (stage-work.md, Review Count). **`invalid`** is a malformed result: no silent retry; report it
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
