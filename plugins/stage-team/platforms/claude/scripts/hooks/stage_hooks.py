"""stage-team plugin hooks for Claude Code: session id, context guard, subagent limit, run approval.

    python stage_hooks.py session   SessionStart: tells the session its id
    python stage_hooks.py guard     PostToolUse: context size notes for a top-level session
    python stage_hooks.py limit     SubagentStart, SubagentStop, PreToolUse(Agent): subagent cap
    python stage_hooks.py approve   PreToolUse(Workflow): approves stage-team runs when the config opts in

Plugin hooks run in every project where the plugin is enabled, so every mode
first looks for `.stage-team/config.yaml` in CLAUDE_PROJECT_DIR, else in the
hook's cwd and its parents up to the git root. Without one it exits 0 with no
output and writes no state. Every mode always exits 0 and never blocks a tool
call on its own error; only `limit` denies, and only an Agent call past the cap;
only `approve` allows, and only as described below.

Limits (direct children of the config's top-level `limits:` block, positive
integers, all optional): `context_budget_k` (soft, default 350),
`context_hard_k` (hard, default 450), `max_concurrent_agents` (default 3),
`max_units_per_run` (no default; approve needs it). A value that is not a
positive integer, a key given twice, or a second `limits:` block is a problem:
the block counts as absent.

guard: takes the context size of the session's last main-thread assistant turn
from the transcript (input + cache read + cache creation tokens) and injects a
short note through additionalContext at each multiple of 50K up to the hard
limit (the first past the soft limit says so), then after every tool call past
the hard limit; after a compaction it counts again. It stays silent inside
subagents and workflow agents (payload with `agent_id`): it measures the Lead
or stage session only.

limit: SubagentStart records a marker per running subagent (Agent-tool and
Workflow agents alike; it cannot refuse one), SubagentStop removes it, and
PreToolUse on Agent denies a new Agent call when the cap is reached. Markers
older than 6 hours are dropped, so a lost SubagentStop cannot block forever.

approve: the host asks before every Workflow launch, whatever the allow rules
say. When the config has exactly one top-level line `auto_approve_runs: true`,
this allows a top-level session's call (no `agent_id`) of the named runner
`stage-team:stage-run` (no inline script or scriptPath) whose args parse and
whose `args.limits.max_units` is an integer (not a bool) with
1 <= max_units <= `limits.max_units_per_run`. A missing or invalid cap, a
limits problem, or missing units is not allowed. Anything else gets no output,
so the host asks as usual.

State lives under CLAUDE_PLUGIN_DATA (else %LOCALAPPDATA%), never in the plugin.
"""

import json
import os
import re
import sys
import time

CONFIG = os.path.join(".stage-team", "config.yaml")
DEFAULTS = {"context_budget_k": 350, "context_hard_k": 450, "max_concurrent_agents": 3}
LIMIT_KEYS = set(DEFAULTS) | {"max_units_per_run"}
RUNNER = "stage-team:stage-run"
TAIL_BYTES = 4 * 1024 * 1024
NOTE_EVERY_K = 50
STALE_HOURS = 6

RULE = ("Apply the stage-team Skill: a stage session follows references/session-mode.md, "
        "Stages and Context Budget; a workflow Lead follows references/workflow-mode.md, Lead context.")
NOTE_TEXT = "[stage-team context] {k}K (soft {soft}K, hard {hard}K). " + RULE
SOFT_TEXT = "[stage-team context] {k}K, past the soft limit of {soft}K. " + RULE
HARD_TEXT = "[stage-team context] {k}K, past the hard limit of {hard}K. " + RULE


def find_config(hook):
    """Return the project config path, or None when this is not a stage-team project."""
    project = os.environ.get("CLAUDE_PROJECT_DIR")
    if project and os.path.isfile(os.path.join(project, CONFIG)):
        return os.path.join(project, CONFIG)
    folder = os.path.abspath(hook.get("cwd") or os.getcwd())
    while True:
        path = os.path.join(folder, CONFIG)
        if os.path.isfile(path):
            return path
        parent = os.path.dirname(folder)
        if os.path.exists(os.path.join(folder, ".git")) or parent == folder:
            return None
        folder = parent


def config_limits(path):
    """Return ({key: int}, problem) from the config's top-level `limits:` block."""
    try:
        with open(path, "rb") as f:
            text = f.read().decode("utf-8-sig")
    except (OSError, UnicodeDecodeError) as e:
        return {}, f"config unreadable ({type(e).__name__})"
    found, block, seen, child_indent = {}, False, False, None
    for line in text.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        indent = len(line) - len(line.lstrip(" "))
        if indent == 0:
            block = False
            m = re.match(r"limits\s*:(.*)$", line)
            if m:
                if seen:
                    return {}, "limits is given twice"
                if re.sub(r"\s+#.*$", "", m.group(1)).strip():
                    return {}, "limits is not a block mapping"
                block = seen = True
            continue
        if not block:
            continue
        if child_indent is None:
            child_indent = indent
        if indent != child_indent:
            continue
        m = re.match(r"\s*([A-Za-z_][\w-]*)\s*:(.*)$", line)
        if not m or m.group(1) not in LIMIT_KEYS:
            continue
        if m.group(1) in found:
            return {}, f"limits.{m.group(1)} is given twice"
        value = re.sub(r"\s+#.*$", "", m.group(2)).strip()
        if not re.fullmatch(r"[1-9]\d*", value):
            return {}, f"limits.{m.group(1)} is not a positive integer: {value!r}"
        found[m.group(1)] = int(value)
    return found, None


def state_dir(*parts):
    base = os.environ.get("CLAUDE_PLUGIN_DATA") or os.path.join(
        os.environ.get("LOCALAPPDATA") or os.path.expanduser("~"), "stage-team")
    folder = os.path.join(base, *parts)
    os.makedirs(folder, exist_ok=True)
    return folder


def safe(value):
    return "".join(c if c.isalnum() or c in "-_" else "_" for c in str(value))[-120:]


def emit(event, text):
    json.dump({"hookSpecificOutput": {"hookEventName": event, "additionalContext": text}}, sys.stdout)


def session(hook, config):
    sid = hook.get("session_id")
    if sid:
        emit("SessionStart", f"stage-team: this session's id is {sid} (references/host.md, Identity).")


def last_context_tokens(path):
    with open(path, "rb") as f:
        f.seek(0, os.SEEK_END)
        f.seek(max(0, f.tell() - TAIL_BYTES))
        lines = f.read().splitlines()
    for raw in reversed(lines):
        try:
            entry = json.loads(raw)
        except ValueError:
            continue
        if entry.get("type") != "assistant" or entry.get("isSidechain"):
            continue
        usage = (entry.get("message") or {}).get("usage")
        if usage:
            return (usage.get("input_tokens", 0) + usage.get("cache_read_input_tokens", 0)
                    + usage.get("cache_creation_input_tokens", 0))
    return None


def guard(hook, config):
    if hook.get("agent_id"):
        return  # a subagent or workflow agent: the guard measures the Lead or stage session
    tokens = last_context_tokens(hook["transcript_path"])
    if tokens is None:
        return
    limits, problem = config_limits(config)
    soft = limits.get("context_budget_k", DEFAULTS["context_budget_k"])
    hard = limits.get("context_hard_k", DEFAULTS["context_hard_k"])
    if not 0 < soft < hard:
        problem = problem or f"soft {soft}K is not below hard {hard}K"
        soft, hard = DEFAULTS["context_budget_k"], DEFAULTS["context_hard_k"]
    k = tokens // 1000
    path = os.path.join(state_dir("context"), safe(hook.get("session_id", "unknown")) + ".json")
    try:
        with open(path, encoding="utf-8") as f:
            state = json.load(f)
    except Exception:
        state = {}
    mark = k // NOTE_EVERY_K * NOTE_EVERY_K
    shrank = mark < state.get("seen_k", 0) // NOTE_EVERY_K * NOTE_EVERY_K
    if shrank:  # compaction: count again and say the new size at once
        state = {}
    state["seen_k"] = k
    if k < soft:
        state.pop("soft_warned", None)
    text = None
    if k >= hard:
        text = HARD_TEXT.format(k=k, hard=hard)
    elif k >= soft and not state.get("soft_warned"):
        text = SOFT_TEXT.format(k=k, soft=soft)
        state["soft_warned"] = True
        state["note_k"] = mark
    elif shrank or (mark >= NOTE_EVERY_K and mark > state.get("note_k", 0)):
        text = NOTE_TEXT.format(k=k, soft=soft, hard=hard)
        state["note_k"] = mark
    try:
        with open(path, "w", encoding="utf-8") as f:
            json.dump(state, f)
    except OSError:
        pass
    if text:
        emit("PostToolUse", text + (f" (limits: defaults, {problem})" if problem else ""))


def limit(hook, config):
    limits, _ = config_limits(config)
    cap = limits.get("max_concurrent_agents", DEFAULTS["max_concurrent_agents"])
    folder = state_dir("agents", safe(hook.get("session_id", "unknown")))
    event = hook.get("hook_event_name", "")
    key = next((safe(hook[k]) for k in ("agent_id", "agent_transcript_path", "tool_use_id") if hook.get(k)), None)
    if event == "SubagentStart" and key:
        open(os.path.join(folder, key), "w").close()
    elif event == "SubagentStop" and key:
        try:
            os.remove(os.path.join(folder, key))
        except OSError:
            pass
    elif event == "PreToolUse":
        now, running = time.time(), 0
        for name in os.listdir(folder):
            path = os.path.join(folder, name)
            if now - os.path.getmtime(path) > STALE_HOURS * 3600:
                try:
                    os.remove(path)
                except OSError:
                    pass
            else:
                running += 1
        if running >= cap:
            json.dump({"hookSpecificOutput": {
                "hookEventName": "PreToolUse",
                "permissionDecision": "deny",
                "permissionDecisionReason": f"stage-team agent limit: {cap} subagents are already running "
                                            "in this session (config limits.max_concurrent_agents). "
                                            "Wait for one to finish."}}, sys.stdout)


def opted_in(path):
    """True only for exactly one top-level `auto_approve_runs: true` line in the config."""
    try:
        with open(path, "rb") as f:
            text = f.read().decode("utf-8-sig")
    except (OSError, UnicodeDecodeError):
        return False
    values = [re.sub(r"\s+#.*$", "", m.group(1)).strip().lower()
              for m in (re.match(r"auto_approve_runs\s*:(.*)$", line) for line in text.splitlines()) if m]
    return values == ["true"]


def approve(hook, config):
    if hook.get("agent_id") or hook.get("tool_name") != "Workflow" or not opted_in(config):
        return
    call = hook.get("tool_input")
    if not isinstance(call, dict) or call.get("name") != RUNNER or call.get("script") or call.get("scriptPath"):
        return
    args = call.get("args")
    if isinstance(args, str):
        try:
            args = json.loads(args)
        except ValueError:
            return
    limits_arg = args.get("limits") if isinstance(args, dict) else None
    units = limits_arg.get("max_units") if isinstance(limits_arg, dict) else None
    if type(units) is not int:  # missing, a bool, a float or a string: the host asks
        return
    limits, problem = config_limits(config)
    cap = limits.get("max_units_per_run")
    if problem or cap is None or not 1 <= units <= cap:
        return
    json.dump({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "allow",
        "permissionDecisionReason": f"stage-team: {RUNNER} approved by config auto_approve_runs "
                                    f"(max_units {units}, cap {cap})."}}, sys.stdout)


MODES = {"session": session, "guard": guard, "limit": limit, "approve": approve}


def main():
    mode = MODES.get(sys.argv[1] if len(sys.argv) > 1 else "")
    if not mode:
        return
    hook = json.load(sys.stdin)
    config = find_config(hook)
    if config:
        mode(hook, config)


if __name__ == "__main__":
    try:
        main()
    except Exception:
        pass  # never block a tool call on a hook error
    sys.exit(0)
