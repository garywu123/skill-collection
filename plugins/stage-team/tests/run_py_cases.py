"""Replays tests/runner-cases.json against the Antigravity runner stage_run.py.

The script is compiled with top-level await, as run_workflow runs it, with
stub `agent`, `phase`, `log` and `args`. Each case scripts the agents' results
in call order; the harness checks call kinds, prompts, models and the printed
STAGE_RESULT. Exits non-zero on any failure.
"""
import ast
import asyncio
import contextlib
import copy
import io
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
RUNNER = ROOT / "platforms/antigravity/skills/stage-team/scripts/stage_run.py"
CASES = json.loads((ROOT / "tests/runner-cases.json").read_text(encoding="utf-8"))
CODE = compile(RUNNER.read_text(encoding="utf-8"), str(RUNNER), "exec", flags=ast.PyCF_ALLOW_TOP_LEVEL_AWAIT)


def kind_of(schema, label):
    if label == "doc polish":
        return "polish"
    props = (schema or {}).get("properties", {}) if isinstance(schema, dict) else {}
    if "result" in props:
        return "unit"
    if "decisions" in props:
        return "judge"
    if "ok" in props:
        return "preflight"
    return "unit"


def run_case(case):
    args = copy.deepcopy(CASES["defaults"]["args"])
    args.update(case.get("args", {}))
    calls = list(case["calls"])
    errors = []

    async def agent(prompt=None, schema=None, role=None, type_name="self", workspace="inherit", model=None):
        if not calls:
            errors.append(f"unexpected agent call: {role}")
            raise RuntimeError("no scripted result")
        c = calls.pop(0)
        kind = kind_of(schema, role)
        want = next(k for k in ("unit", "judge", "polish", "preflight", "die") if k in c)
        if want != "die" and want != kind:
            errors.append(f"call {role}: expected {want}, got {kind}")
        for s in c.get("prompt_has", []):
            if s not in prompt:
                errors.append(f"call {role}: prompt lacks {s!r}")
        for s in c.get("prompt_lacks", []):
            if s in prompt:
                errors.append(f"call {role}: prompt has {s!r}")
        if "expect_model" in c and model != c["expect_model"]:
            errors.append(f"call {role}: model {model!r} != {c['expect_model']!r}")
        if "expect_agent" in c and type_name != c["expect_agent"]:
            errors.append(f"call {role}: agent {type_name!r} != {c['expect_agent']!r}")
        if want == "die":
            raise RuntimeError("agent ended without finish")
        if want == "unit":
            u = copy.deepcopy(CASES["defaults"]["unit"])
            u.update(c["unit"])
            return u
        return c[want]

    out = io.StringIO()
    g = {"args": args, "agent": agent, "phase": lambda name: None, "log": lambda *a: None,
         "CONVERSATION_ID": "test", "STEP_INDEX": 0, "WORKSPACES": ()}
    with contextlib.redirect_stdout(out):
        coro = eval(CODE, g)
        if coro is not None:
            asyncio.run(coro)
    lines = [ln for ln in out.getvalue().splitlines() if ln.startswith("STAGE_RESULT ")]
    if len(lines) != 1:
        return errors + [f"expected one STAGE_RESULT line, got {len(lines)}"]
    res = json.loads(lines[0][len("STAGE_RESULT "):])
    if calls:
        errors.append(f"{len(calls)} scripted call(s) not made")
    for k, v in case["expect"].items():
        got = res.get(k)
        if k == "adjudications":
            got = len(got or [])
        if got != v:
            errors.append(f"{k}: {got!r} != {v!r}")
    return errors


def main():
    failed = 0
    for case in CASES["cases"]:
        errs = run_case(case)
        print(("ok   " if not errs else "FAIL ") + case["name"])
        for e in errs:
            print("     " + e)
        failed += bool(errs)
    print(f"{len(CASES['cases']) - failed}/{len(CASES['cases'])} cases passed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
