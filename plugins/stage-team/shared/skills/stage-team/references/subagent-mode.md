# Subagent Mode

With `delegation: subagent` each stage of an item runs in one fresh role
delegate started with the host's subagent mechanism (`host.md`), with the
stage role's model from config. One delegate writes at a time.

1. **Read config and status.** Read `.stage-team/config.yaml` (example:
   [config.example.yaml](../assets/config.example.yaml)) and the status file
   (`status_path`, default `STATUS.md`). Missing config: use the example
   defaults for this run, say so, and mention `stage-team init`.
2. **Scope first** (SKILL.md, Gates 1) for an item's first stage.
3. **Write the brief** from [brief.template.md](../assets/brief.template.md):
   goal, sources, outputs and writable paths, writer, acceptance, stopping
   point, reviews (kind, roles and resolved models), limits. The brief is the delegate's only context; point to
   files instead of pasting them.
4. **Update STATUS.md** (stage started, owner) before launch.
5. **Launch the delegate** with the brief and the lifecycle Skill it must
   load. Its first step is the brief's environment check; a missing tool is
   reported, not installed. It follows [stage-work.md](stage-work.md) and
   [workers.md](workers.md); a live delegate is continued with the host's
   continuation instead of a new one.
6. **Delegate report.** Subagent delegates do not write report or status
   files; they return the report as text (≤ 300 words): result state,
   artifact paths, per-finding disposition, open questions for the user,
   worker run names and session ids, workers stopped.
7. **Adjudicate.** Read the report. Open the artifact only where a finding
   or a user question needs it, and only that part. Settle open disputes
   (SKILL.md, Review Discussion).
8. **Save and close.** Save the report where the brief says, check that no
   worker the stage started is still running, update STATUS.md, then tell
   the user the outcome and any questions in their language.
