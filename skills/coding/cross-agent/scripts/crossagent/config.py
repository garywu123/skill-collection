"""Configuration, role specs, and stage Skill discovery."""

from __future__ import annotations

import copy
import json
import os
import re
import shutil
import tempfile
import tomllib
from dataclasses import dataclass
from pathlib import Path

from .errors import UsageError

STAGES = ("feature-map", "feature-plan", "feature-delivery", "general")
PROVIDERS = ("claude", "codex", "fake")
ROLES = ("producer", "reviewer")
# Optional [stages.<stage>] and [experts.<skill>] keys: a Skill path override and complete role specs,
# plus run settings that replace the global value for that stage or expert.
STAGE_KEYS = ("skill", *ROLES)
STAGE_SETTINGS = ("max_reviews", "thinking")

# Settings copied into each run, so a later config edit never changes an open run.
REQUIRED_SETTINGS = ("max_reviews", "timeout_minutes", "rotate_at_tokens", "backlog_rejected", "max_diff_kb")
# Optional settings and the legacy behavior they keep when a config or saved run lacks them.
LEGACY_SETTINGS = {"checkpoint_session": "fresh", "segment_review": False, "max_segment_reviews": None,
                   "final_review_reserve": None, "adjudication": "orch", "thinking": False}
RUN_SETTINGS = (*REQUIRED_SETTINGS, *LEGACY_SETTINGS)
CONFIG_KEYS = (*RUN_SETTINGS, "defaults", "cli", "stages", "experts", "projects")
REQUIRED_KEYS = (*REQUIRED_SETTINGS, "defaults", "cli", "projects")
ADJUDICATION_MODES = ("orch", "auto")

# Read-only Git commands a Producer may run besides the project's allowed_commands.
PRODUCER_BASE_COMMANDS = ("git status", "git diff", "git log", "git show")

PROJECT_KEYS = ("allowed_commands", "delivery_checks", "extra_dirs")


def config_path(project_root: Path | None = None) -> Path:
    override = os.environ.get("CROSS_AGENT_CONFIG")
    path = Path(override).expanduser() if override else (project_root or Path.cwd()) / ".cross-agent" / "config.toml"
    if not path.is_file():
        return path
    try:
        data = tomllib.loads(path.read_text(encoding="utf-8-sig"))
        if "config_file" not in data:
            return path
        reference = data["config_file"]
        if set(data) != {"config_file"} or not isinstance(reference, str) or not reference.strip():
            raise UsageError(f"Config pointer {path} must contain only a nonempty 'config_file'")
        target = (path.parent / reference).resolve()
        if not target.is_file():
            raise UsageError(f"Shared config {target} referenced by {path} does not exist")
        if "config_file" in tomllib.loads(target.read_text(encoding="utf-8-sig")):
            raise UsageError(f"Config pointers cannot be chained: {path} -> {target}")
        return target
    except (OSError, UnicodeError, tomllib.TOMLDecodeError) as exc:
        raise UsageError(f"Cannot read config {path}: {exc}") from exc


def load_config(project_root: Path | None = None) -> dict:
    """Read a complete project configuration; never fill in runtime defaults."""
    path = config_path(project_root)
    if not path.is_file():
        raise UsageError(f"Configuration file does not exist: {path}; run init explicitly")
    try:
        text = path.read_text(encoding="utf-8-sig")
    except (OSError, UnicodeError) as exc:
        raise UsageError(f"Cannot read config {path}: {exc}") from exc
    return _parse_config(text, path)


def _parse_config(text: str, path: Path) -> dict:
    try:
        config = tomllib.loads(text)
    except tomllib.TOMLDecodeError as exc:
        raise UsageError(f"Cannot read config {path}: {exc}") from exc
    unknown = set(config) - set(CONFIG_KEYS)
    if unknown:
        raise UsageError(f"Unknown config keys {sorted(unknown)} in {path}")
    missing = set(REQUIRED_KEYS) - set(config)
    if missing:
        raise UsageError(f"Missing required config keys {sorted(missing)} in {path}")
    # Stage-path overrides are optional; sibling Skill discovery is unchanged.
    config.setdefault("stages", {})
    config.setdefault("experts", {})
    for key in ("defaults", "cli", "stages", "experts", "projects"):
        if not isinstance(config[key], dict):
            raise UsageError(f"'{key}' in {path} must be a table")
    _check(config, path)
    return config


def run_settings(config: dict, stage: str | None = None, expert: str | None = None) -> dict:
    """The settings a run copies: expert, then stage, then global values, with legacy values for omitted keys."""
    settings = {key: copy.deepcopy(config.get(key, LEGACY_SETTINGS.get(key))) for key in RUN_SETTINGS}
    layers = [config["stages"].get(stage, {}) if stage else {},
              config.get("experts", {}).get(expert_name(expert), {}) if expert is not None else {}]
    for layer in layers:
        settings.update({key: layer[key] for key in STAGE_SETTINGS if key in layer})
    if stage == "feature-delivery":
        # Delivery's approach is settled in the Plan; its review is a code review, never a thinking run.
        settings["thinking"] = False
    return settings


def normalize_settings(settings: dict) -> dict:
    """Give a saved run's settings the legacy values of keys added after it started."""
    for key, value in LEGACY_SETTINGS.items():
        settings.setdefault(key, value)
    return settings


def rotation_threshold(settings: dict, role: str) -> int:
    """The role's rotation threshold; a scalar applies to both roles."""
    value = settings["rotate_at_tokens"]
    return value[role] if isinstance(value, dict) else value


def _toml_value(value) -> str:
    if isinstance(value, dict):
        return "{ " + ", ".join(f"{key} = {_toml_value(item)}" for key, item in value.items()) + " }"
    return json.dumps(value)


def _render_config(config: dict) -> str:
    """Serialize this configuration's scalar settings and named tables."""
    lines = ["# Initialized from cross-agent/assets/config.example.toml."]
    lines += [f"{key} = {_toml_value(config[key])}" for key in RUN_SETTINGS if key in config]
    for table in ("defaults", "cli"):
        lines += ["", f"[{table}]"]
        lines += [f"{key} = {json.dumps(value)}" for key, value in config[table].items()]
    for table in ("stages", "experts", "projects"):
        for name, settings in config.get(table, {}).items():
            lines += ["", f"[{table}.{json.dumps(name)}]"]
            lines += [f"{key} = {json.dumps(value)}" for key, value in settings.items()]
    return "\n".join(lines) + "\n"


def initialize(project_root: Path, input_file: str, *, producer=None, reviewer=None, check_version=True) -> dict:
    """Append a missing project without rewriting existing TOML or starting a run."""
    from . import gitops
    from .versions import check_codex_version

    project_root = project_root.resolve()
    gitops.require_work_tree(project_root)
    path = config_path(project_root).resolve()
    requested_roles = {key: value for key, value in {"producer": producer, "reviewer": reviewer}.items() if value is not None}
    for value in requested_roles.values():
        parse_spec(value)
    temporary = None
    try:
        proposed = json.loads(Path(input_file).read_text(encoding="utf-8-sig"))
        if not isinstance(proposed, dict) or set(proposed) - {*PROJECT_KEYS, "cli"}:
            raise UsageError("Initialization input accepts only allowed_commands, delivery_checks, extra_dirs, and cli")
        proposed_cli = proposed.get("cli", {})
        if not isinstance(proposed_cli, dict):
            raise UsageError("Initialization 'cli' must be a table")
        original = path.read_bytes() if path.exists() else None
        if original is None:
            template_path = Path(__file__).resolve().parents[2] / "assets" / "config.example.toml"
            config = _parse_config(template_path.read_text(encoding="utf-8-sig"), template_path)
            if "." not in config["projects"]:
                raise UsageError(f"Initialization template requires [projects.\".\"] in {template_path}")
            project_template = config["projects"]["."]
        else:
            config = _parse_config(original.decode("utf-8-sig"), path)
            project_template = next((value for key, value in config["projects"].items()
                                     if key == "." or _same_path(key, project_root)), {})
        exists = original is not None and project_configured(config, project_root)
        proposed = {**project_template, **{key: value for key, value in proposed.items() if key != "cli"}}
        _check_project(proposed, path, str(project_root))
        proposed_settings = copy.deepcopy(config)
        proposed_settings["cli"].update(proposed_cli)
        proposed_settings["defaults"].update(requested_roles)
        _check(proposed_settings, path)
        if not exists:
            # Local files use '.' so moving a checkout does not invalidate its settings.
            project_key = "." if path == project_root / ".cross-agent" / "config.toml" else project_root.as_posix()
            section = ""
            if original is None:
                proposed_settings["projects"] = {project_key: proposed}
                updated = _render_config(proposed_settings).encode("utf-8")
            else:
                section += f'\n[projects.{json.dumps(project_key, ensure_ascii=False)}]\n'
                section += "".join(f"{key} = {json.dumps(value, ensure_ascii=False)}\n" for key, value in proposed.items())
                updated = original + section.encode("utf-8")
            config = _parse_config(updated.decode("utf-8-sig"), path)
            path.parent.mkdir(parents=True, exist_ok=True)
            if original is None:
                # Exclusive creation preserves a configuration created by another session.
                with path.open("xb") as handle:
                    handle.write(updated)
            else:
                with tempfile.NamedTemporaryFile(dir=path.parent, prefix=".cross-agent-", delete=False) as handle:
                    temporary = Path(handle.name)
                    handle.write(updated)
                if path.read_bytes() != original:
                    raise UsageError("Config changed during initialization; retry without overwriting it")
                os.replace(temporary, path)
        if path.is_relative_to(gitops.repo_root(project_root)):
            gitops.ensure_excluded(project_root)
        effective = project_settings(config, project_root)
        proposed_effective = project_settings({"projects": {project_root.as_posix(): proposed}}, project_root)
        return {
            "action": "unchanged" if exists else ("created" if original is None else "project-added"),
            "config_path": str(path),
            "project_root": str(project_root),
            "project": effective,
            "defaults": config["defaults"],
            "settings": run_settings(config),
            "proposed_differences": {
                key: value for key, value in proposed.items()
                if proposed_effective[key] != effective[key]
            },
            "proposed_role_differences": {
                key: value for key, value in requested_roles.items() if value != config["defaults"][key]
            },
            "proposed_cli_differences": {
                key: value for key, value in proposed_cli.items() if value != config["cli"].get(key)
            },
            "providers_on_path": {provider: shutil.which(provider) is not None for provider in ("claude", "codex")},
            "cli_executables": cli_executables(config),
            "codex_version": check_codex_version(config["cli"].get("codex")) if check_version else {
                "status": "skipped", "installed": None, "latest": None,
            },
            "checks_configured": bool(effective["delivery_checks"]),
            "checks_executed": False,
            "workers_started": False,
        }
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        raise UsageError(f"Cannot initialize config {path}: {exc}") from exc
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def _check(config: dict, path: Path) -> None:
    for key in ("max_reviews", "timeout_minutes", "max_diff_kb"):
        if not _is_int(config[key]) or config[key] < 1:
            raise UsageError(f"'{key}' in {path} must be a positive integer")
    rotate = config["rotate_at_tokens"]
    thresholds = list(rotate.values()) if isinstance(rotate, dict) and set(rotate) == set(ROLES) else [rotate]
    if not all(_is_int(value) and value >= 0 for value in thresholds):
        raise UsageError(f"'rotate_at_tokens' in {path} must be 0 (off), a positive integer, "
                         "or a table with only producer and reviewer thresholds")
    if config.get("checkpoint_session", "fresh") not in ("fresh", "resume"):
        raise UsageError(f"'checkpoint_session' in {path} must be \"fresh\" or \"resume\"")
    if config.get("adjudication", "orch") not in ADJUDICATION_MODES:
        raise UsageError(f"'adjudication' in {path} must be \"orch\" or \"auto\"")
    if not isinstance(config.get("segment_review", False), bool):
        raise UsageError(f"'segment_review' in {path} must be true or false")
    for key in ("max_segment_reviews", "final_review_reserve"):
        if key in config and (not _is_int(config[key]) or config[key] < 1):
            raise UsageError(f"'{key}' in {path} must be a positive integer")
    if config.get("segment_review"):
        missing = [key for key in ("max_segment_reviews", "final_review_reserve") if key not in config]
        if missing:
            raise UsageError(f"segment_review = true in {path} requires {', '.join(missing)}")
        if config["max_reviews"] < config["max_segment_reviews"] + config["final_review_reserve"]:
            raise UsageError(f"segment_review = true in {path} requires "
                             "max_reviews >= max_segment_reviews + final_review_reserve")
    if not isinstance(config["backlog_rejected"], bool):
        raise UsageError(f"'backlog_rejected' in {path} must be true or false")
    for provider, executable in config["cli"].items():
        if provider not in ("claude", "codex") or not isinstance(executable, str) or not Path(executable).is_absolute():
            raise UsageError(f"[cli] in {path} accepts only absolute 'claude' or 'codex' executable paths")
    for role in ROLES:
        value = config["defaults"].get(role)
        if not isinstance(value, str):
            raise UsageError(f"Missing or invalid [defaults] {role} in {path}")
        spec = parse_spec(value)
        configured_executable(config, spec.provider, path)
    if not isinstance(config.get("thinking", False), bool):
        raise UsageError(f"'thinking' in {path} must be true or false")
    allowed = ", ".join((*STAGE_KEYS, *STAGE_SETTINGS))
    for stage, settings in config["stages"].items():
        if stage not in STAGES or not isinstance(settings, dict):
            raise UsageError(f"[stages.{stage}] in {path} must be a table for one of {', '.join(STAGES)} "
                             f"with only {allowed}")
        _check_table(config, settings, f"stages.{stage}", path)
    for expert, settings in config.get("experts", {}).items():
        if not re.fullmatch(r"[a-z][a-z0-9]*(?:-[a-z0-9]+)*", expert):
            raise UsageError(f"[experts.{expert}] in {path} requires a lowercase kebab-case Skill name")
        if not isinstance(settings, dict):
            raise UsageError(f"[experts.{expert}] in {path} must be a table with only {allowed}")
        _check_table(config, settings, f"experts.{expert}", path)
    if config.get("segment_review"):
        # Segment review runs only in feature-delivery, so only its overrides must leave room for it.
        for label, table in (("stages", config["stages"]), ("experts", config.get("experts", {}))):
            budget = table.get("feature-delivery", {}).get("max_reviews")
            if budget is not None and budget < config["max_segment_reviews"] + config["final_review_reserve"]:
                raise UsageError(f"segment_review = true in {path} requires [{label}.feature-delivery] "
                                 "max_reviews >= max_segment_reviews + final_review_reserve")
    for project, settings in config["projects"].items():
        _check_project(settings, path, project)


def _check_table(config: dict, settings: dict, label: str, path: Path) -> None:
    """Validate one [stages.*] or [experts.*] table: Skill and role strings, then run settings."""
    unknown = set(settings) - set(STAGE_KEYS) - set(STAGE_SETTINGS)
    if unknown:
        raise UsageError(f"[{label}] in {path} must be a table with only "
                         f"{', '.join((*STAGE_KEYS, *STAGE_SETTINGS))}; unknown {sorted(unknown)}")
    for key, value in settings.items():
        if key == "max_reviews":
            if not _is_int(value) or value < 1:
                raise UsageError(f"[{label}] max_reviews in {path} must be a positive integer")
            continue
        if key == "thinking":
            if not isinstance(value, bool):
                raise UsageError(f"[{label}] thinking in {path} must be true or false")
            if value and label.endswith(".feature-delivery"):
                raise UsageError(f"[{label}] thinking in {path} cannot be true: Delivery is never a thinking run")
            continue
        if not isinstance(value, str) or not value.strip():
            raise UsageError(f"[{label}] {key} in {path} must be a nonempty string")
        if key in ROLES:
            try:
                spec = parse_spec(value)
            except UsageError as exc:
                raise UsageError(f"[{label}] {key} in {path}: {exc}") from exc
            configured_executable(config, spec.provider, path)


def _check_project(settings: dict, path: Path, project: str) -> None:
    if not isinstance(settings, dict):
        raise UsageError(f"[projects.\"{project}\"] in {path} must be a table")
    missing = set(PROJECT_KEYS) - set(settings)
    if missing:
        raise UsageError(f"Missing required project keys {sorted(missing)} in [projects.\"{project}\"] of {path}")
    for key, value in settings.items():
        if key == "test_reports":
            # Optional: delivery check command -> the JUnit XML report that command writes.
            if not isinstance(value, dict) or not all(
                    command in settings.get("delivery_checks", []) and isinstance(report, str)
                    and report.strip().lower().endswith(".xml") for command, report in value.items()):
                raise UsageError(f"'test_reports' in [projects.\"{project}\"] of {path} must map configured "
                                 "delivery_checks commands to JUnit XML (.xml) report paths")
            continue
        if key == "check_paths":
            # Optional: delivery check command -> repository-relative globs; the check reruns only on a match.
            if not isinstance(value, dict) or not all(
                    command in settings.get("delivery_checks", []) and isinstance(patterns, list) and patterns
                    and all(isinstance(pattern, str) and pattern.strip() for pattern in patterns)
                    for command, patterns in value.items()):
                raise UsageError(f"'check_paths' in [projects.\"{project}\"] of {path} must map configured "
                                 "delivery_checks commands to nonempty lists of path globs")
            continue
        if key not in PROJECT_KEYS:
            raise UsageError(f"Unknown key '{key}' in [projects.\"{project}\"] of {path}")
        if not isinstance(value, list) or not all(isinstance(item, str) for item in value):
            raise UsageError(f"'{key}' in [projects.\"{project}\"] of {path} must be a list of strings")


def configured_executable(config: dict, provider: str, path: Path | None = None) -> str | None:
    if provider == "fake":
        return None
    executable = config["cli"].get(provider)
    if not executable:
        raise UsageError(f"Missing required [cli] {provider} in {path or 'configuration'}; specify an absolute executable path")
    return executable


def cli_executables(config: dict) -> dict:
    """Report configured executables only, without implicit PATH selection."""
    return {provider: shutil.which(executable) for provider, executable in config["cli"].items()}


def _is_int(value) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


@dataclass(frozen=True)
class RoleSpec:
    provider: str
    model: str
    effort: str

    def as_dict(self) -> dict:
        return {"provider": self.provider, "model": self.model, "effort": self.effort}


def parse_spec(text: str) -> RoleSpec:
    """Require an explicit provider, model, and effort for every role."""
    parts = text.strip().split(":")
    if len(parts) != 3 or not all(part.strip() for part in parts):
        raise UsageError(f"Role spec '{text}' must provide <provider>:<model>:<effort>; all three are required")
    provider = parts[0].lower()
    if provider not in PROVIDERS:
        raise UsageError(f"Unknown provider '{parts[0]}'; use claude or codex")
    model, effort = parts[1].strip(), parts[2].strip()
    return RoleSpec(provider, model, effort)


def expert_name(expert: str) -> str:
    """The logical routing key for a Skill name or an explicit SKILL.md path."""
    if not isinstance(expert, str) or not expert.strip():
        raise UsageError("Skill selection must be a nonempty name or SKILL.md path")
    path = Path(expert).expanduser()
    name = path.parent.name if path.name == "SKILL.md" else expert
    return re.sub(r"^\d+\.", "", name)


def resolve_roles(config: dict, stage: str, overrides: dict | None = None,
                  expert: str | None = None) -> tuple[dict, dict]:
    """Resolve each role: run override, expert, stage, then default."""
    roles, sources = {}, {}
    expert_settings = config.get("experts", {}).get(expert_name(expert), {}) if expert is not None else {}
    for role in ROLES:
        candidates = (("override", (overrides or {}).get(role)),
                      ("expert", expert_settings.get(role)),
                      ("stage", config["stages"].get(stage, {}).get(role)),
                      ("default", config["defaults"][role]))
        source, value = next(candidate for candidate in candidates if candidate[1])
        roles[role], sources[role] = parse_spec(value), source
    return roles, sources


def _same_path(left: str | Path, right: str | Path) -> bool:
    def norm(path):
        return os.path.normcase(str(Path(path).expanduser().resolve()))

    return norm(left) == norm(right)


def project_settings(config: dict, project_root: Path) -> dict:
    """Return the project's commands and extra directories, keyed by its root path."""
    settings = next(
        (value for key, value in config["projects"].items() if key == "." or _same_path(key, project_root)),
        None,
    )
    if settings is None:
        raise UsageError(f"Missing project configuration for {project_root}; run init explicitly")
    project = {
        "allowed_commands": list(settings["allowed_commands"]),
        "delivery_checks": list(settings["delivery_checks"]),
        "extra_dirs": [str((project_root / item).resolve()) for item in settings["extra_dirs"]],
    }
    if "test_reports" in settings:
        project["test_reports"] = dict(settings["test_reports"])
    if "check_paths" in settings:
        project["check_paths"] = {command: list(patterns) for command, patterns in settings["check_paths"].items()}
    return project


def project_configured(config: dict, project_root: Path) -> bool:
    return any(key == "." or _same_path(key, project_root) for key in config["projects"])


def skills_root() -> Path:
    """The folder that holds this Skill and its sibling lifecycle Skills."""
    return Path(__file__).resolve().parents[3]


def find_stage_skill(config: dict, stage: str) -> Path | None:
    """Locate the stage's SKILL.md: a configured path, else a sibling Skill folder.

    `general` has no lifecycle owner, so it supplies a Skill only when one is configured.
    """
    return find_skill(config, stage)


def find_skill(config: dict, stage: str, expert: str | None = None) -> Path | None:
    """Select an explicit expert Skill, or preserve the stage's existing route.

    Paths are resolved from the calling project's working directory, like
    existing stage overrides. Logical names discover sibling Skills in either
    deployed or ordinal-prefixed authoring folders. Selecting a missing expert
    never silently falls back to another Skill.
    """
    if expert is not None:
        name = expert_name(expert)
        selector = expert if Path(expert).name == "SKILL.md" else config.get(
            "experts", {}).get(name, {}).get("skill", expert)
    else:
        selector = config["stages"].get(stage, {}).get("skill")
        if not selector and stage == "general":
            return None
        selector = selector or stage
    if not isinstance(selector, str) or not selector.strip():
        raise UsageError("Skill selection must be a nonempty name or SKILL.md path")
    path = Path(selector).expanduser()
    if path.name == "SKILL.md" or path.is_absolute() or len(path.parts) > 1:
        if not path.is_file():
            raise UsageError(f"The selected Skill {path} does not exist or is not a file")
        if path.name != "SKILL.md":
            raise UsageError(f"The selected Skill {path} must be an existing SKILL.md file")
        return path.resolve()
    root = skills_root()
    matches = []
    for child in sorted(root.iterdir()):
        if child.is_dir() and re.sub(r"^\d+\.", "", child.name) == selector:
            skill = child / "SKILL.md"
            if skill.is_file():
                matches.append(skill.resolve())
    if len(matches) == 1:
        return matches[0]
    if len(matches) > 1:
        raise UsageError(f"Multiple Skills named {selector} next to cross-agent in {root}; select an explicit SKILL.md path")
    raise UsageError(
        f"Cannot find the {selector} Skill next to cross-agent in {root}; "
        "select an existing SKILL.md path"
    )
