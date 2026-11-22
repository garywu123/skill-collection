# Brief: <stage> - <topic>

- **Role:** <role and one-line background>. Load Skill: <lifecycle Skill or none>.
- **Goal:** <one sentence: the outcome, or the questions to answer>
- **Sources:** <files to read; authoritative ones marked>
- **Outputs / writable paths:** <exact paths; nothing else may be written>
- **Environment check (first step):** <required tools and packages, e.g. jupyter, codex>; report any missing, do not install
- **Report file:** <path the Lead saves the returned report to, or none>
- **Writer:** <self | executor spec>
- **Acceptance:** <checks that decide done; for analysis: each question gets supported / refuted / inconclusive with evidence location>
- **Out of scope:** <non-goals, precision not needed>
- **Review lenses:** <[business, engineering] | none (waived by: "<user's words>")>
- **Persona:** <path and its source (user interview of <date>), or none>
- **Limits:** <time per worker, 2 revision rounds per lens>
- **Stop:** <when to stop and report>
- **Report:** returned as text, not a file; ≤ 300 words: result state, artifact paths, finding dispositions (only here), questions for the user, worker session ids, closed worker PIDs.
