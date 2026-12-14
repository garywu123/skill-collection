# Skill Collection

Reusable [Agent Skills](https://code.visualstudio.com/docs/copilot/customization/custom-instructions)
for Claude Code and Codex/Agents — designed, tested, and
deployed from this one repository instead of copy-pasted between projects.

This repository is a Skill *authoring workspace*, not an application. See
[AGENTS.md](AGENTS.md) for the canonical contributor rules; this file is the
human-facing overview.

## What's here

| Collection | Audience | Docs |
|---|---|---|
| [`skills/coding/`](skills/coding/README.md) | Solo devs, small teams, and AI-led delivery | [Coding Skill Kit guide](skills/coding/_doc/coding-skill-kit.md) |
| [`skills/work/`](skills/work/README.md) | Presentation and workplace communication artifacts | [Work Skill Kit guide](docs/work-skill-kit.md) |

Each collection owns its own `README.md` as the source of truth for its
Skill list and capabilities. Each collection also has an onboarding tutorial
with one real, end-to-end example: the coding one is in
[`skills/coding/_doc/`](skills/coding/_doc/coding-skill-kit.md) and the work one
is in [`docs/`](docs/work-skill-kit.md), next to the sample documents under
`docs/diagram-conversion/`. Tutorials link back to the collection `README.md`
rather than duplicating it.

For a one-off consult or review by another model, see
[`cli-worker`](plugins/stage-team/shared/skills/cli-worker/SKILL.md); for
formal multi-stage development with independent reviews, see
[`stage-team`](plugins/stage-team/shared/skills/stage-team/SKILL.md). Both
ship only in the [stage-team plugin](plugins/stage-team/README.md)
for Claude Code and local Codex (the Antigravity overlay is stopped and not
deployed).

Reusable development tools are listed under [`tools/`](tools/README.md), including the [SQLFluff formatting package](tools/sqlfluff/README.md).

<details>
<summary>Full repository structure</summary>

```text
skill-collection/
├── AGENTS.md                  # canonical contributor rules (read this first)
├── docs/
│   ├── work-skill-kit.md      # onboarding guide + real example (work collection)
│   └── diagram-conversion/    # sample lifecycle documents
├── plugins/
│   └── stage-team/            # stage-team as a host plugin: shared playbook + per-host overlay
├── scripts/
│   ├── Install-Skills.ps1     # link (default) or copy this repo's Skills into one target project
│   ├── skill-presets.json     # presets and target directories for Install-Skills.ps1
│   ├── external-skills/       # public Git Skills: config, sync script, ignored cache
│   ├── build-plugin/
│   │   └── Build-Plugin.ps1   # assemble plugins/stage-team/dist/<host>/
│   ├── deploy-plugin/
│   │   ├── Deploy-Plugins.ps1 # build and install configured plugins machine-wide
│   │   └── deploy-plugins.json
│   └── deploy-skill/
│       ├── Deploy-Skills.ps1  # sync configured Skills machine-wide
│       ├── Install-WorkspaceSkill.ps1 # install skill-deployment into this project
│       └── deploy-skills.json # explicit local + external Skill mappings and their targets
├── tools/                     # reusable development tools (SQLFluff package)
└── skills/
    ├── coding/                # product-brief -> ... -> feature-delivery, plus utilities
    └── work/                  # crown-ppt, it-ticket-submission
```

</details>

## Quick start

**Use these Skills in another project** (local, project-scoped):

```powershell
powershell -ExecutionPolicy Bypass -File scripts/Install-Skills.ps1
```

**Deploy them machine-wide** for Claude Code and Codex/Agents
(read [`skill-deployment`](skills/coding/skill-deployment/SKILL.md) first):

```powershell
powershell -ExecutionPolicy Bypass -File scripts/deploy-skill/Deploy-Skills.ps1 -ListOnly
powershell -ExecutionPolicy Bypass -File scripts/deploy-plugin/Deploy-Plugins.ps1 -ListOnly
```

Drop `-ListOnly` once the preview looks right. For `stage-team` and
`cli-worker`, follow the host-specific installation in the
[Stage Team plugin guide](plugins/stage-team/README.md).

## Adding or changing a Skill

Read [`skill-authoring`](skills/coding/skill-authoring/SKILL.md) before
touching a Skill folder. It defines the smallest-reliable-Skill process: one
responsibility, concrete trigger language in the frontmatter `description`,
and a check for overlap with an existing Skill before creating a new folder.

## Repository rules

[AGENTS.md](AGENTS.md) is the single authoritative instruction file.
