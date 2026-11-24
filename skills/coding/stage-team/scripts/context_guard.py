"""Claude Code PostToolUse hook: warn a session when its context passes a budget.

Reads the hook input from stdin, takes the context size of the session's last
main-thread assistant turn from the transcript (input + cache read + cache
creation tokens), and injects an instruction through additionalContext:
once at the soft limit, then after every tool call at the hard limit.

Limits (thousands of tokens) come from `limits.context_budget_k` and
`limits.context_hard_k` in the project config (default `.stage-team/config.yaml`
under the hook's cwd), so the config is the only place to change them.
Only direct children of a top-level block `limits:` count, and each value must
be a positive integer. The `limits` block and both keys are optional: when
absent, the defaults apply silently. The config is read as UTF-8 with or
without a BOM. `--soft`/`--hard` override the config. A missing,
unreadable or malformed config, or soft >= hard, falls back to the defaults
350/450; that is written to stderr and appended to any warning. The state
file is best effort and the hook always exits 0, so it never blocks a tool call.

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
    "Plan session: ignore this. Delivery session: at the next step boundary, continue only if "
    "at most one step plus the review phases remain; otherwise commit, write the next step "
    "in the plan's current position and return the report with result: incomplete; in the "
    "review phases, end after the current round or phase. "
    "Any other session: tell the user and suggest continuing in a new session."
)
HARD_TEXT = (
    "[context_guard] This session's context is {k}K tokens, past the hard limit of {hard}K. "
    "Stop starting new work now: commit what is done, write the unfinished unit and any partial "
    "edits in the plan, "
    "wait for or stop (Stop-Worker.ps1) every worker still running and keep the claim if their "
    "cleanup cannot be confirmed, then return the report with result: incomplete "
    "(any other session: tell the user)."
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
    """Return ({"soft": k, "hard": k}, problem) from the config's top-level `limits:` block.

    Keys that are absent are left out. problem is None, or the reason the
    config cannot be used; the caller then uses the defaults.
    """
    try:
        with open(path, "rb") as f:
            text = f.read().decode("utf-8-sig")  # a BOM must not hide a first-line `limits:`
    except FileNotFoundError:
        return {}, f"no config at {path}"
    except (OSError, UnicodeDecodeError) as e:
        return {}, f"config unreadable ({type(e).__name__})"
    found = {}
    block = False
    child_indent = None
    for line in text.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        indent = len(line) - len(line.lstrip(" "))
        if indent == 0:
            if block:
                break  # the limits block ended
            m = re.match(r"limits\s*:(.*)$", line)
            if m:
                if re.sub(r"\s+#.*$", "", m.group(1)).strip():
                    return {}, "limits is not a block mapping"
                block = True
            continue
        if not block:
            continue
        if child_indent is None:
            child_indent = indent
        if indent != child_indent:
            continue  # inside a nested mapping, or not a direct child
        m = re.match(r"\s*([A-Za-z_][\w-]*)\s*:(.*)$", line)
        if not m or m.group(1) not in CONFIG_KEYS:
            continue
        value = re.sub(r"\s+#.*$", "", m.group(2)).strip()
        if not re.fullmatch(r"[1-9]\d*", value):
            return {}, f"limits.{m.group(1)} is not a positive integer: {value!r}"
        found[CONFIG_KEYS[m.group(1)]] = int(value)
    return found, None


def state_path(session_id):
    base = os.environ.get("LOCALAPPDATA") or os.path.expanduser("~")
    folder = os.path.join(base, "stage-team", "context")
    try:
        os.makedirs(folder, exist_ok=True)
    except OSError:
        pass  # best effort: the read and write below fail quietly
    return os.path.join(folder, f"{session_id}.json")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", default=os.path.join(".stage-team", "config.yaml"))
    parser.add_argument("--soft", type=int)
    parser.add_argument("--hard", type=int)
    try:
        args = parser.parse_args()
    except SystemExit:
        return 0  # bad hook arguments must not block a tool call either

    try:
        hook = json.load(sys.stdin)
        tokens = last_context_tokens(hook["transcript_path"])
    except Exception:
        return 0  # never block a tool call on a monitoring error
    if tokens is None:
        return 0

    config, problem = config_limits(os.path.join(hook.get("cwd") or os.getcwd(), args.config))
    if problem:
        config = {}
    soft = args.soft if args.soft is not None else config.get("soft", DEFAULT_SOFT_K)
    hard = args.hard if args.hard is not None else config.get("hard", DEFAULT_HARD_K)
    if not 0 < soft < hard:
        problem = problem or f"soft {soft}K is not below hard {hard}K"
        soft, hard = DEFAULT_SOFT_K, DEFAULT_HARD_K
    note = f" (limits: defaults, {problem})" if problem else ""
    if problem:
        print(f"[context_guard] limits: defaults, {problem}", file=sys.stderr)

    k = tokens // 1000
    session_id = hook.get("session_id", "unknown")
    path = state_path(session_id)
    try:
        with open(path, encoding="utf-8") as f:
            warned = json.load(f).get("soft_warned", False)
    except Exception:
        warned = False  # best effort: a missing or broken marker means not warned

    if k >= hard:
        text = HARD_TEXT.format(k=k, hard=hard) + note
    elif k >= soft and not warned:
        text = SOFT_TEXT.format(k=k, soft=soft) + note
        try:
            with open(path, "w", encoding="utf-8") as f:
                json.dump({"soft_warned": True, "tokens": tokens}, f)
        except OSError:
            pass  # best effort: the warning still goes out
    else:
        if k < soft and warned:  # context shrank (compaction): arm again
            try:
                os.remove(path)
            except OSError:
                pass
        return 0

    json.dump({"hookSpecificOutput": {"hookEventName": "PostToolUse",
                                      "additionalContext": text}}, sys.stdout)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception:
        sys.exit(0)  # never block a tool call
