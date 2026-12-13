"""Tests the Claude Code plugin hooks (platforms/claude/scripts/hooks/stage_hooks.py).

Runs the script as the host does (JSON on stdin) in temporary folders, with
CLAUDE_PLUGIN_DATA pointing at a temporary state folder. Exits non-zero on
any failure.
"""
import json
import os
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "platforms/claude/scripts/hooks/stage_hooks.py"
failures = []


def check(name, cond, detail=""):
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else f": {detail}"))
    if not cond:
        failures.append(name)


def hook(mode, payload, data, project=None):
    env = {k: v for k, v in os.environ.items() if k not in ("CLAUDE_PROJECT_DIR",)}
    env["CLAUDE_PLUGIN_DATA"] = str(data)
    if project:
        env["CLAUDE_PROJECT_DIR"] = str(project)
    p = subprocess.run([sys.executable, str(SCRIPT), mode], input=json.dumps(payload), env=env,
                       capture_output=True, text=True, timeout=30)
    return p.returncode, p.stdout.strip()


def transcript(folder, tokens):
    path = folder / "t.jsonl"
    entry = {"type": "assistant", "message": {"usage": {"input_tokens": tokens}}}
    path.write_text(json.dumps(entry) + "\n", encoding="utf-8")
    return str(path)


def all_modes(base, cwd, data, project=None):
    t = transcript(base, 500_000)
    payloads = [
        ("session", {"hook_event_name": "SessionStart", "session_id": "s1", "cwd": cwd}),
        ("guard", {"hook_event_name": "PostToolUse", "session_id": "s1", "cwd": cwd, "transcript_path": t}),
        ("limit", {"hook_event_name": "SubagentStart", "session_id": "s1", "cwd": cwd, "agent_id": "a1"}),
        ("limit", {"hook_event_name": "PreToolUse", "session_id": "s1", "cwd": cwd, "tool_name": "Agent"}),
        ("approve", {"hook_event_name": "PreToolUse", "session_id": "s1", "cwd": cwd, "tool_name": "Workflow",
                     "tool_input": {"name": "stage-team:stage-run"}}),
    ]
    return [(m, hook(m, p, data, project)) for m, p in payloads]


with tempfile.TemporaryDirectory() as tmp:
    base = pathlib.Path(tmp)

    # No config anywhere: every mode is silent and writes no state.
    plain = base / "plain"
    (plain / ".git").mkdir(parents=True)
    data = base / "data-plain"
    for mode, (code, out) in all_modes(base, str(plain), data):
        check(f"no config: {mode} exits 0 silently", code == 0 and out == "", f"{code} {out!r}")
    check("no config: no state written", not data.exists() or not any(data.rglob("*")), list(data.rglob("*")))

    # A config above the git root does not count.
    outer = base / "outer"
    (outer / ".stage-team").mkdir(parents=True)
    (outer / ".stage-team/config.yaml").write_text("limits:\n  max_concurrent_agents: 1\n", encoding="utf-8")
    repo = outer / "repo"
    (repo / ".git").mkdir(parents=True)
    results = all_modes(base, str(repo), base / "data-outer")
    check("config above the git root is ignored", all(out == "" for _, (_, out) in results), results)

    # A stage-team project, hooks started in a subfolder.
    proj = base / "proj"
    (proj / ".git").mkdir(parents=True)
    (proj / ".stage-team").mkdir()
    (proj / ".stage-team/config.yaml").write_text(
        "﻿schema_version: 2\nlimits:\n  context_budget_k: 100  # soft\n  context_hard_k: 200\n"
        "  max_concurrent_agents: 2\nroles:\n  x: 1\n", encoding="utf-8")
    sub = proj / "src"
    sub.mkdir()
    data = base / "data-proj"

    code, out = hook("session", {"hook_event_name": "SessionStart", "session_id": "s-42", "cwd": str(sub)}, data)
    ctx = json.loads(out)["hookSpecificOutput"]["additionalContext"] if out else ""
    check("session note names the id", "s-42" in ctx, out)

    def guard(tokens, **extra):
        p = {"hook_event_name": "PostToolUse", "session_id": "g1", "cwd": str(sub),
             "transcript_path": transcript(base, tokens)}
        p.update(extra)
        _, o = hook("guard", p, data)
        return json.loads(o)["hookSpecificOutput"]["additionalContext"] if o else ""

    check("guard: below 50K is silent", guard(30_000) == "")
    check("guard: note at 50K", "52K (soft 100K, hard 200K)" in guard(52_000))
    check("guard: same step is silent", guard(60_000) == "")
    check("guard: soft limit note", "past the soft limit of 100K" in guard(101_000))
    check("guard: hard limit note", "past the hard limit of 200K" in guard(201_000))
    check("guard: hard limit repeats", "past the hard limit" in guard(202_000))
    check("guard: after compaction it counts again", "60K" in guard(60_000))
    check("guard: silent in a subagent", guard(300_000, agent_id="a9") == "")

    # CLAUDE_PROJECT_DIR wins over cwd.
    code, out = hook("session", {"hook_event_name": "SessionStart", "session_id": "s-7", "cwd": str(plain)}, data, project=proj)
    check("CLAUDE_PROJECT_DIR config is found", "s-7" in out, out)

    def limit(event, **extra):
        p = {"hook_event_name": event, "session_id": "l1", "cwd": str(sub)}
        p.update(extra)
        return hook("limit", p, data)[1]

    check("limit: first Agent call allowed", limit("PreToolUse", tool_name="Agent") == "")
    limit("SubagentStart", agent_id="a1")
    check("limit: under the cap allowed", limit("PreToolUse", tool_name="Agent") == "")
    limit("SubagentStart", agent_id="a2")
    denied = limit("PreToolUse", tool_name="Agent")
    check("limit: at the cap denied", '"deny"' in denied and "2 subagents" in denied, denied)
    limit("SubagentStop", agent_id="a1")
    check("limit: allowed after a stop", limit("PreToolUse", tool_name="Agent") == "")

    # A bad config value falls back to the defaults and says so.
    (proj / ".stage-team/config.yaml").write_text("limits:\n  context_hard_k: lots\n", encoding="utf-8")
    note = guard(460_000)
    check("guard: bad config uses defaults and says so", "hard limit of 450K" in note and "defaults" in note, note)

    # approve: only with auto_approve_runs: true, only the named runner, within max_units_per_run.
    def approve(config_text, tool_input, **extra):
        (proj / ".stage-team/config.yaml").write_text(config_text, encoding="utf-8")
        p = {"hook_event_name": "PreToolUse", "session_id": "w1", "cwd": str(sub),
             "tool_name": "Workflow", "tool_input": tool_input}
        p.update(extra)
        return hook("approve", p, data)[1]

    on = "auto_approve_runs: true  # opt in\nlimits:\n  max_units_per_run: 6\n"
    run = {"name": "stage-team:stage-run", "args": {"item": "F1", "limits": {"max_units": 6}}}
    check("approve: opted-in runner call allowed", '"allow"' in approve(on, run))
    check("approve: args as a JSON string allowed", '"allow"' in approve(on, dict(run, args=json.dumps(run["args"]))))
    check("approve: off by default", approve("limits:\n  max_units_per_run: 6\n", run) == "")
    check("approve: false stays off", approve(on.replace("true", "false"), run) == "")
    check("approve: nested key is not the switch", approve("x:\n  auto_approve_runs: true\n", run) == "")
    check("approve: other workflow asks", approve(on, {"name": "other:wf"}) == "")
    check("approve: inline script asks", approve(on, dict(run, script="export const meta={}")) == "")
    check("approve: scriptPath asks", approve(on, dict(run, scriptPath="x.js")) == "")
    check("approve: units past the cap ask", approve(on, dict(run, args={"limits": {"max_units": 7}})) == "")
    check("approve: inside an agent asks", approve(on, run, agent_id="a5") == "")
    check("approve: Agent tool untouched", approve(on, run, tool_name="Agent") == "")
    check("approve: units below the cap allowed", '"allow"' in approve(on, dict(run, args={"limits": {"max_units": 1}})))
    check("approve: missing cap asks", approve("auto_approve_runs: true\nlimits:\n  max_concurrent_agents: 2\n", run) == "")
    check("approve: no limits block asks", approve("auto_approve_runs: true\n", run) == "")
    check("approve: invalid cap asks", approve("auto_approve_runs: true\nlimits:\n  max_units_per_run: many\n", run) == "")
    check("approve: missing units asks", approve(on, dict(run, args={"item": "F1"})) == "")
    check("approve: missing args asks", approve(on, {"name": "stage-team:stage-run"}) == "")
    check("approve: bool units ask", approve(on, dict(run, args={"limits": {"max_units": True}})) == "")
    check("approve: string units ask", approve(on, dict(run, args={"limits": {"max_units": "6"}})) == "")
    check("approve: float units ask", approve(on, dict(run, args={"limits": {"max_units": 2.0}})) == "")
    check("approve: zero units ask", approve(on, dict(run, args={"limits": {"max_units": 0}})) == "")
    check("approve: negative units ask", approve(on, dict(run, args={"limits": {"max_units": -1}})) == "")
    check("approve: malformed args ask", approve(on, dict(run, args="{not json")) == "")
    check("approve: non-object args ask", approve(on, dict(run, args="[6]")) == "")
    check("approve: duplicate cap key asks",
          approve(on + "  max_units_per_run: 12\n", dict(run, args={"limits": {"max_units": 8}})) == "")
    check("approve: duplicate limits block asks", approve(on + "x: 1\nlimits:\n  max_units_per_run: 12\n", run) == "")
    check("approve: duplicate switch asks", approve(on + "auto_approve_runs: true\n", run) == "")

print(f"{'all' if not failures else len(failures)} hook check(s) {'passed' if not failures else 'failed'}")
sys.exit(1 if failures else 0)
