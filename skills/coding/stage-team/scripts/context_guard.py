"""Claude Code PostToolUse hook: warn a session when its context passes a budget.

Reads the hook input from stdin, takes the context size of the session's last
main-thread assistant turn from the transcript (input + cache read + cache
creation tokens), and injects an instruction through additionalContext:
once at the soft limit, then after every tool call at the hard limit.

Limits (thousands of tokens) come from `limits.context_budget_k` and
`limits.context_hard_k` in the project config (default `.stage-team/config.yaml`
under the hook's cwd), so the config is the only place to change them.
`--soft`/`--hard` override the config; the defaults apply when neither is set.

Usage in settings:
    python <skill>/scripts/context_guard.py [--config .stage-team/config.yaml]
"""

import argparse
import json
import os
import re
import sys

TAIL_BYTES = 4 * 1024 * 1024
DEFAULT_SOFT_K = 350
DEFAULT_HARD_K = 450
CONFIG_KEYS = {"context_budget_k": "soft", "context_hard_k": "hard"}

SOFT_TEXT = (
    "[context_guard] This session's context is {k}K tokens, past the soft budget of {soft}K. "
    "Stage session: finish only the current step or review round, commit, write the next step "
    "(or the next review round) in the plan's current position, and return the report with "
    "result: incomplete. "
    "Any other session: tell the user and suggest continuing in a new session."
)
HARD_TEXT = (
    "[context_guard] This session's context is {k}K tokens, past the hard limit of {hard}K. "
    "Stop starting new work now: commit what is done, write the unfinished work in the plan, "
    "and return the report with result: incomplete (any other session: tell the user)."
)


def last_context_tokens(path):
    """Return the context size of the last main-thread assistant turn, or None."""
    with open(path, "rb") as f:
        f.seek(0, os.SEEK_END)
        size = f.tell()
        f.seek(max(0, size - TAIL_BYTES))
        lines = f.read().splitlines()
    for raw in reversed(lines):
        try:
            entry = json.loads(raw)
        except ValueError:
            continue  # first line of the tail may be cut
        if entry.get("type") != "assistant" or entry.get("isSidechain"):
            continue
        usage = (entry.get("message") or {}).get("usage")
        if not usage:
            continue
        return (usage.get("input_tokens", 0)
                + usage.get("cache_read_input_tokens", 0)
                + usage.get("cache_creation_input_tokens", 0))
    return None


def config_limits(path):
    """Return {"soft": k, "hard": k} found in the config file; missing keys are absent."""
    found = {}
    try:
        with open(path, encoding="utf-8") as f:
            for line in f:
                m = re.match(r"\s*(context_budget_k|context_hard_k)\s*:\s*(\d+)", line)
                if m:
                    found[CONFIG_KEYS[m.group(1)]] = int(m.group(2))
    except OSError:
        pass
    return found


def state_path(session_id):
    base = os.environ.get("LOCALAPPDATA") or os.path.expanduser("~")
    folder = os.path.join(base, "stage-team", "context")
    os.makedirs(folder, exist_ok=True)
    return os.path.join(folder, f"{session_id}.json")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", default=os.path.join(".stage-team", "config.yaml"))
    parser.add_argument("--soft", type=int)
    parser.add_argument("--hard", type=int)
    args = parser.parse_args()

    try:
        hook = json.load(sys.stdin)
        tokens = last_context_tokens(hook["transcript_path"])
    except Exception:
        return 0  # never block a tool call on a monitoring error
    if tokens is None:
        return 0

    config = config_limits(os.path.join(hook.get("cwd") or os.getcwd(), args.config))
    args.soft = args.soft or config.get("soft", DEFAULT_SOFT_K)
    args.hard = args.hard or config.get("hard", DEFAULT_HARD_K)

    k = tokens // 1000
    session_id = hook.get("session_id", "unknown")
    path = state_path(session_id)
    try:
        with open(path, encoding="utf-8") as f:
            warned = json.load(f).get("soft_warned", False)
    except (OSError, ValueError):
        warned = False

    if k >= args.hard:
        text = HARD_TEXT.format(k=k, hard=args.hard)
    elif k >= args.soft and not warned:
        text = SOFT_TEXT.format(k=k, soft=args.soft)
        with open(path, "w", encoding="utf-8") as f:
            json.dump({"soft_warned": True, "tokens": tokens}, f)
    else:
        if k < args.soft and warned:  # context shrank (compaction): arm again
            os.remove(path)
        return 0

    json.dump({"hookSpecificOutput": {"hookEventName": "PostToolUse",
                                      "additionalContext": text}}, sys.stdout)
    return 0


if __name__ == "__main__":
    sys.exit(main())
