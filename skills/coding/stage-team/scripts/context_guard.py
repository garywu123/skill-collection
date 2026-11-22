"""Claude Code PostToolUse hook: warn a session when its context passes a budget.

Reads the hook input from stdin, takes the context size of the session's last
main-thread assistant turn from the transcript (input + cache read + cache
creation tokens), and injects an instruction through additionalContext:
once at the soft limit, then after every tool call at the hard limit.

Usage in settings (thresholds in thousands of tokens):
    python <skill>/scripts/context_guard.py --soft 250 --hard 350
"""

import argparse
import json
import os
import sys

TAIL_BYTES = 4 * 1024 * 1024

SOFT_TEXT = (
    "[context_guard] This session's context is {k}K tokens, past the soft budget of {soft}K. "
    "Stage session: finish only the current step, commit, write the next step in the plan's "
    "current position, and return the report with result: incomplete. "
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


def state_path(session_id):
    base = os.environ.get("LOCALAPPDATA") or os.path.expanduser("~")
    folder = os.path.join(base, "stage-team", "context")
    os.makedirs(folder, exist_ok=True)
    return os.path.join(folder, f"{session_id}.json")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--soft", type=int, default=250)
    parser.add_argument("--hard", type=int, default=350)
    args = parser.parse_args()

    try:
        hook = json.load(sys.stdin)
        tokens = last_context_tokens(hook["transcript_path"])
    except Exception:
        return 0  # never block a tool call on a monitoring error
    if tokens is None:
        return 0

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
