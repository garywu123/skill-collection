# Init

Only when the user asks for `stage-team init` (setting this workflow up for a
project). It writes setup files only and starts no item.

1. Read `AGENTS.md`, the delivery map, the Testing Strategy if present, an
   existing `.stage-team/config.yaml`, and the runbook `AGENTS.md` routes (by
   default `docs/delivery-runbook.md`).
2. Start from the host's default [config](../assets/config.example.yaml):
   every value in it is a working default. Ask, in one message and each with
   a concrete example, only what neither those files nor the defaults
   answer: the branch and commit-subject prefix, whether `run_prefix` (the
   checkout folder name) suits, and whether the project wants a runbook.
   Show the defaults that matter (delegation, role models, review kinds with
   the reviewers they resolve to on this host, `sequence`) in one compact
   block the user may change; never ask about each.
3. Check that every stage's `skill` and the `cli-worker` Skill are available
   to this session, and that each executor's CLI starts (the preflight
   `host.md` names, when it has one). Report what is missing instead of
   writing a config that names it.
4. For each missing file, fill its template ([runbook](../assets/runbook.template.md))
   or the defaults with the answers, keeping the two consistent (the same
   delegation, stages, review kinds and prefix; checks from the commands
   `AGENTS.md` lists as verified). Show it, and write it on the user's OK.
5. Never edit an existing config or runbook: report how it differs from the
   defaults and the answers (a missing key such as `run_prefix` or
   `models.<host>`, an older `schema_version` with `lenses` instead of
   `reviews`, a runbook step the delegation mode contradicts).
6. Report, without doing them: whether `AGENTS.md` needs a route to the
   runbook (the `coding-agent-instructions` Skill owns that edit), whether
   `.stage-team/` should be kept out of git, and the host setup `host.md`
   lists (permissions, install scope, hooks).

Init stops after that report.
