# stage-team stage runner (Antigravity run_workflow script)
#
# Runs one stage of one item as bounded units in fresh agents, one at a time,
# and returns one aggregated result. The Lead calls it with run_workflow
# (ScriptPath = this file, Args = the run arguments in
# references/workflow-mode.md). It decides only from the units' returned JSON
# and reads no file. The result is printed as one JSON line prefixed with
# STAGE_RESULT.
#
# Args: { skill, skill_path, item, stage, brief, writer: {model, agent}, judge: {model, agent},
#         polish: {model, agent, skill} | null, limits: {max_units}, answers, preflight }

import json

A = args or {}  # noqa: F821 (run_workflow global)
SKILL = A.get("skill") or "stage-team"
SKILL_PATH = A.get("skill_path") or ""
MAX_UNITS = int((A.get("limits") or {}).get("max_units") or 10)
ITEM = A.get("item")
STAGE = A.get("stage")
BRIEF = A.get("brief")

STR_LIST = {"type": "array", "items": {"type": "string"}}
UNIT = {
    "type": "object",
    "properties": {
        "unit": {"type": "string", "enum": ["contract", "plan", "slice", "integration", "review", "closeout", "preflight"]},
        "result": {"type": "string", "enum": ["done-reviewed", "done-unreviewed", "incomplete", "blocked", "failed"]},
        "next": {"type": "string", "description": "none, or the next Step, review, decision or gate that waits"},
        "questions": dict(STR_LIST, description="Questions for the user, each with sources checked and a concrete example"),
        "semantics": dict(STR_LIST, description="plan stage: undecided business rules, each: rule, sources, alternatives, example, proposal"),
        "disputes": dict(STR_LIST, description="findings still open after Review Discussion: finding, both positions, requirement, checks and results"),
        "ready_for_polish": dict(STR_LIST, description="review stage: documents for doc polish once every review is settled; else empty"),
        "reviewed_sha": {"type": "string"},
        "closeout_sha": {"type": "string", "description": "or the checkpoint SHA when incomplete"},
        "commits": STR_LIST,
        "checks": dict(STR_LIST, description="check run and its result"),
        "findings": dict(STR_LIST, description="each review finding with its disposition"),
        "fixes_awaiting": dict(STR_LIST, description="fixes recorded as awaiting verification by a later review"),
        "reviews": {"type": "string", "description": "completed rounds per review kind, slice rounds apart, with per reviewer role: actual model, exchanges used and token usage"},
        "steps_done": STR_LIST,
        "step_sizes": {"type": "string", "description": "plan stage: rough S/M/L per Step"},
        "decisions": STR_LIST,
        "workers": dict(STR_LIST, description="run name, final state, stopped or not"),
        "cleanup_pending": {"type": "string", "description": "empty unless a worker cleanup could not be confirmed"},
        "handoff": {"type": "string"},
        "host_notes": {"type": "string", "description": "refused tools or paths, permission prompts, waits"},
    },
    "required": ["unit", "result", "next", "questions", "disputes", "commits", "checks", "findings", "workers", "handoff"],
}
PREFLIGHT = {
    "type": "object",
    "properties": {
        "ok": {"type": "boolean"},
        "checks": {"type": "array", "items": {
            "type": "object",
            "properties": {"check": {"type": "string"}, "ok": {"type": "boolean"}, "observed": {"type": "string"}},
            "required": ["check", "ok", "observed"]}},
    },
    "required": ["ok", "checks"],
}
DECISIONS = {
    "type": "object",
    "properties": {"decisions": {"type": "array", "items": {
        "type": "object",
        "properties": {
            "finding": {"type": "string"},
            "decision": {"type": "string", "enum": ["fix", "close", "open", "user"]},
            "reason": {"type": "string"}},
        "required": ["finding", "decision", "reason"]}}},
    "required": ["decisions"],
}
AGGREGATE = ["commits", "checks", "findings", "fixes_awaiting", "workers", "decisions", "semantics", "steps_done"]
COMMON = (f"Load the `{SKILL}` Skill" + (f" from {SKILL_PATH} (not another copy of that name)" if SKILL_PATH else "")
          + " and read its references/workflow-mode.md (Units) first; it says which rules apply to you.")


def spec(role, schema, label):
    # Role -> host model tier and custom agent type, from the Lead's config.
    role = role or {}
    kw = {"schema": schema, "role": label}
    if role.get("model"):
        kw["model"] = role["model"]
    if role.get("agent"):
        kw["type_name"] = role["agent"]
    return kw


async def run(prompt, role, schema, label):
    # A unit that raises (ended without finish, cancelled, crashed) returns None.
    try:
        return await agent(prompt, **spec(role, schema, label))  # noqa: F821
    except Exception as e:  # noqa: BLE001
        log(f"{label} died: {type(e).__name__}: {e}")  # noqa: F821
        return None


def emit(result):
    print("STAGE_RESULT " + json.dumps(result, ensure_ascii=False))
    return result


def lst(u, key):
    v = (u or {}).get(key)
    return [x for x in v if x] if isinstance(v, list) else []


async def main():
    if A.get("preflight"):
        phase("Preflight")  # noqa: F821
        pf = await run(f"{COMMON}\nYou are the preflight unit for {ITEM}. Run the Preflight checks in "
                       f"references/workflow-mode.md and change no project file. Brief: {BRIEF}.",
                       A.get("writer"), PREFLIGHT, "preflight")
        if not pf or not pf.get("ok"):
            return emit({"item": ITEM, "stage": "preflight", "result": "failed", "preflight": pf})
        if not STAGE:
            return emit({"item": ITEM, "stage": "preflight", "result": "done", "preflight": pf})

    units = []
    questions = []      # collected for the user; they block only the work that depends on them
    open_disputes = []  # adjudicated 'open': acceptance unproven, blocks dependent Steps
    adjudications = []
    answers = A.get("answers") or []
    carry = ("The user answered the open Questions; record each answer (their words for authorization) in the "
             "plan and the document that owns it, and commit, before other work:\n- " + "\n- ".join(answers)) if answers else ""
    stop_reason = None

    phase("Units")  # noqa: F821
    for n in range(1, MAX_UNITS + 1):
        blocks = ""
        if questions or open_disputes:
            blocks = ("\nOpen until the Lead returns: do not start a Step that depends on any of these; do the "
                      "independent work first, and return blocked when only dependent work is left:\n- "
                      + "\n- ".join(questions + [f"open dispute: {d}" for d in open_disputes]))
        u = await run(f"{COMMON}\nYou are unit {n} of the {STAGE} run of {ITEM}. Brief: {BRIEF}. Work from the plan's "
                      f"current position and git; do one unit as Units says, then return.\n{carry}{blocks}",
                      A.get("writer"), UNIT, f"{STAGE} unit {n}")
        carry = ""
        if u is None:
            units.append({"unit": "unknown", "result": "failed", "next": "unit died or ended without a result",
                          "questions": [], "disputes": [], "commits": [], "checks": [], "findings": [],
                          "workers": [], "handoff": ""})
            stop_reason = "unit died"
            break
        units.append(u)
        questions += [q for q in lst(u, "questions") if q not in questions]

        if u.get("cleanup_pending"):
            stop_reason = "cleanup pending"
            break
        if u.get("result") in ("blocked", "failed"):
            stop_reason = u["result"]
            break

        if lst(u, "disputes"):
            phase("Adjudicate")  # noqa: F821
            d = await run(f"{COMMON}\nYou adjudicate for the Lead, read-only (Review Discussion, Adjudicate) for {ITEM} "
                          f"{STAGE}. Brief: {BRIEF}. Decide each dispute from the governing contract, both positions and "
                          "the evidence; open only the files the dispute needs. Use 'user' only for a business or "
                          "authorization decision, 'open' when acceptance stays unproven.\n- " + "\n- ".join(u["disputes"]),
                          A.get("judge"), DECISIONS, f"adjudicate after unit {n}")
            phase("Units")  # noqa: F821
            if d is None:
                open_disputes += u["disputes"]
                stop_reason = "adjudicator died"
                break
            ds = d.get("decisions") or []
            u["adjudication"] = ds
            adjudications += ds
            for x in ds:
                if x["decision"] == "user":
                    questions.append(f"{x['finding']}: {x['reason']}")
                elif x["decision"] == "open":
                    open_disputes.append(f"{x['finding']} ({x['reason']})")
            applied = [x for x in ds if x["decision"] in ("fix", "close")]
            if applied:
                carry = ("The Lead's adjudication (apply it first, record it in the plan's review line):\n- "
                         + "\n- ".join(f"{x['decision']}: {x['finding']} ({x['reason']})" for x in applied))
            continue

        polish_docs = lst(u, "ready_for_polish")
        if polish_docs and A.get("polish"):
            p = A["polish"]
            phase("Polish")  # noqa: F821
            notes = await run(f"{COMMON}\nYou are the doc-polish unit of {ITEM}: follow the {SKILL} Skill's "
                              f"assets/doc-polish.template.md, filled from the brief {BRIEF}"
                              + (f", with the `{p['skill']}` Skill" if p.get("skill") else "")
                              + f". Documents: {', '.join(polish_docs)}.",
                              p, {"type": "string"}, "doc polish")
            phase("Units")  # noqa: F821
            carry = (f"Doc polish ran on {', '.join(polish_docs)} (uncommitted). Its notes:\n"
                     + (notes or "(no answer: the polish agent died; say so and close out without it)")
                     + "\nRead its diff, run the document checks, commit it, then close out (General review, step 5).")
            continue

        if u.get("result") != "incomplete":
            stop_reason = "finished"
            break

    final = units[-1]
    result = final.get("result")
    if result in ("failed",) or stop_reason == "unit died":
        result = "failed"
    elif final.get("cleanup_pending") or questions or open_disputes or stop_reason == "adjudicator died":
        result = "blocked"
    unit_cap = stop_reason is None and final.get("result") == "incomplete" and len(units) >= MAX_UNITS
    if unit_cap:
        log(f"unit cap {MAX_UNITS} reached; {ITEM} {STAGE} stays incomplete at: {final.get('next')}")  # noqa: F821

    out = {
        "item": ITEM, "stage": STAGE, "result": result, "next": final.get("next"),
        "unit_count": len(units), "unit_cap_reached": unit_cap, "stop": stop_reason or ("unit cap" if unit_cap else None),
        "questions": questions, "open_disputes": open_disputes, "adjudications": adjudications,
        "cleanup_pending": final.get("cleanup_pending") or "",
        "reviewed_sha": next((x["reviewed_sha"] for x in reversed(units) if x.get("reviewed_sha")), ""),
        "closeout_sha": final.get("closeout_sha") or "",
        "reviews": final.get("reviews") or "", "step_sizes": final.get("step_sizes") or "",
        "handoff": final.get("handoff") or "",
        "host_notes": [f"unit {i + 1}: {x['host_notes']}" for i, x in enumerate(units) if x.get("host_notes")],
        "units": [{"unit": x.get("unit"), "result": x.get("result"), "next": x.get("next")} for x in units],
    }
    for key in AGGREGATE:
        out[key] = [v for x in units for v in lst(x, key)]
    return emit(out)


_result = await main()  # noqa: F704 (top-level await; assigned so no trailing repr is printed)
