export const meta = {
  name: 'stage-run',
  description: 'stage-team: run one stage of one item as bounded units in fresh agents and return one aggregated result',
  whenToUse: 'Called by name (stage-team:stage-run) by a stage-team Lead with delegation: workflow, with the run arguments of references/workflow-mode.md. Without args (a user typed the bare command) it starts nothing.',
  phases: [
    { title: 'Preflight', detail: 'host checks before the first stage run' },
    { title: 'Units', detail: 'contract, plan, slice, integration, review or closeout units, one writer at a time' },
    { title: 'Adjudicate', detail: 'read-only decision on disputed findings' },
    { title: 'Polish', detail: 'document wording, last' },
  ],
}

// Runs one stage of one item as bounded units, one at a time, and returns one
// aggregated result. It decides only from the units' returned JSON and reads
// no file. Same contract as the Antigravity runner (tests/runner-cases.json).
// Args: { skill, skill_path, item, stage, brief, writer: {model, effort, agent}, judge: {...},
//         polish: {model, effort, agent, skill} | null, limits: {max_units}, answers, preflight }
let A = args
if (typeof A === 'string') { try { A = JSON.parse(A) } catch { A = null } }
A = A || {}
if (!A.item && !A.preflight) {
  log('stage-run was started without run arguments; nothing was started')
  return { result: 'failed', next: 'call this workflow from a stage-team Lead with the run arguments (references/workflow-mode.md)' }
}
const SKILL = A.skill || 'stage-team'
const SKILL_PATH = A.skill_path || ''
const MAX_UNITS = Number((A.limits && A.limits.max_units) || 10)
const ITEM = A.item
const STAGE = A.stage
const BRIEF = A.brief

const STR_LIST = { type: 'array', items: { type: 'string' } }
const strList = description => Object.assign({ description }, STR_LIST)
const UNIT = {
  type: 'object',
  properties: {
    unit: { type: 'string', enum: ['contract', 'plan', 'slice', 'integration', 'review', 'closeout', 'preflight'] },
    result: { type: 'string', enum: ['done-reviewed', 'done-unreviewed', 'incomplete', 'blocked', 'failed'] },
    next: { type: 'string', description: 'none, or the next Step, review, decision or gate that waits' },
    questions: strList('Questions for the user, each with sources checked and a concrete example'),
    semantics: strList('plan stage: undecided business rules, each: rule, sources, alternatives, example, proposal'),
    disputes: strList('findings still open after Review Discussion: finding, both positions, requirement, checks and results'),
    ready_for_polish: strList('review stage: documents for doc polish once every review is settled; else empty'),
    reviewed_sha: { type: 'string' },
    closeout_sha: { type: 'string', description: 'or the checkpoint SHA when incomplete' },
    commits: STR_LIST,
    checks: strList('check run and its result'),
    findings: strList('each review finding with its disposition'),
    fixes_awaiting: strList('fixes recorded as awaiting verification by a later review'),
    reviews: { type: 'string', description: 'completed rounds per review kind, slice rounds apart, with per reviewer role: actual model, exchanges used and token usage' },
    steps_done: STR_LIST,
    step_sizes: { type: 'string', description: 'plan stage: rough S/M/L per Step' },
    decisions: STR_LIST,
    workers: strList('run name, final state, stopped or not'),
    cleanup_pending: { type: 'string', description: 'empty unless a worker cleanup could not be confirmed' },
    handoff: { type: 'string' },
    host_notes: { type: 'string', description: 'refused tools or paths, permission prompts, waits' },
  },
  required: ['unit', 'result', 'next', 'questions', 'disputes', 'commits', 'checks', 'findings', 'workers', 'handoff'],
}
const PREFLIGHT = {
  type: 'object',
  properties: {
    ok: { type: 'boolean' },
    checks: {
      type: 'array',
      items: {
        type: 'object',
        properties: { check: { type: 'string' }, ok: { type: 'boolean' }, observed: { type: 'string' } },
        required: ['check', 'ok', 'observed'],
      },
    },
  },
  required: ['ok', 'checks'],
}
const DECISIONS = {
  type: 'object',
  properties: {
    decisions: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          finding: { type: 'string' },
          decision: { type: 'string', enum: ['fix', 'close', 'open', 'user'] },
          reason: { type: 'string' },
        },
        required: ['finding', 'decision', 'reason'],
      },
    },
  },
  required: ['decisions'],
}
const AGGREGATE = ['commits', 'checks', 'findings', 'fixes_awaiting', 'workers', 'decisions', 'semantics', 'steps_done']
const COMMON = `Load the \`${SKILL}\` Skill` + (SKILL_PATH ? ` from ${SKILL_PATH} (not another copy of that name)` : '') +
  ' and read its references/workflow-mode.md (Units) first; it says which rules apply to you.'

// Role -> model, effort and agent type, from the Lead's config (host.md, Models).
function opts(role, label, phaseName, schema) {
  const o = { label, phase: phaseName }
  if (schema) o.schema = schema
  if (role && role.model) o.model = role.model
  if (role && role.effort) o.effort = role.effort
  if (role && role.agent) o.agentType = role.agent
  return o
}

// A unit that dies, is skipped or throws returns null.
async function run(prompt, role, schema, label, phaseName, documents) {
  try {
    const options = opts(role, label, phaseName, schema)
    if (role?.advisor && documents) options.documents = documents
    const r = await agent(prompt, options)
    if (r === null || r === undefined) log(`${label} died or was skipped`)
    return r === undefined ? null : r
  } catch (e) {
    log(`${label} died: ${e && e.message ? e.message : e}`)
    return null
  }
}

const lst = (u, key) => (u && Array.isArray(u[key]) ? u[key].filter(Boolean) : [])

if (A.preflight) {
  phase('Preflight')
  const pf = await run(`${COMMON}\nYou are the preflight unit for ${ITEM}. Run the Preflight checks in ` +
    `references/workflow-mode.md and change no project file. Brief: ${BRIEF}.`, A.writer, PREFLIGHT, 'preflight', 'Preflight')
  if (!pf || !pf.ok) return { item: ITEM, stage: 'preflight', result: 'failed', preflight: pf }
  if (!STAGE) return { item: ITEM, stage: 'preflight', result: 'done', preflight: pf }
}

const units = []
const questions = []      // collected for the user; they block only the work that depends on them
const openDisputes = []   // adjudicated 'open': acceptance unproven, blocks dependent Steps
const adjudications = []
const answers = A.answers || []
let carry = answers.length
  ? 'The user answered the open Questions; record each answer (their words for authorization) in the ' +
    'plan and the document that owns it, and commit, before other work:\n- ' + answers.join('\n- ')
  : ''
let stopReason = null

phase('Units')
for (let n = 1; n <= MAX_UNITS; n++) {
  let blocks = ''
  if (questions.length || openDisputes.length) {
    blocks = '\nOpen until the Lead returns: do not start a Step that depends on any of these; do the ' +
      'independent work first, and return blocked when only dependent work is left:\n- ' +
      questions.concat(openDisputes.map(d => `open dispute: ${d}`)).join('\n- ')
  }
  const u = await run(`${COMMON}\nYou are unit ${n} of the ${STAGE} run of ${ITEM}. Brief: ${BRIEF}. Work from the plan's ` +
    `current position and git; do one unit as Units says, then return.\n${carry}${blocks}`,
  A.writer, UNIT, `${STAGE} unit ${n}`, 'Units')
  carry = ''
  if (!u) {
    units.push({ unit: 'unknown', result: 'failed', next: 'unit died or ended without a result',
      questions: [], disputes: [], commits: [], checks: [], findings: [], workers: [], handoff: '' })
    stopReason = 'unit died'
    break
  }
  units.push(u)
  for (const q of lst(u, 'questions')) if (!questions.includes(q)) questions.push(q)

  if (u.cleanup_pending) { stopReason = 'cleanup pending'; break }
  if (u.result === 'blocked' || u.result === 'failed') { stopReason = u.result; break }

  const disputes = lst(u, 'disputes')
  if (disputes.length) {
    const d = await run(`${COMMON}\nYou adjudicate for the Lead, read-only (Review Discussion, Adjudicate) for ${ITEM} ` +
      `${STAGE}. Brief: ${BRIEF}. Decide each dispute from the governing contract, both positions and ` +
      "the evidence; open only the files the dispute needs. Use 'user' only for a business or " +
      "authorization decision, 'open' when acceptance stays unproven.\n- " + disputes.join('\n- '),
    A.judge, DECISIONS, `adjudicate after unit ${n}`, 'Adjudicate')
    if (!d) {
      openDisputes.push(...disputes)
      stopReason = 'adjudicator died'
      break
    }
    const ds = d.decisions || []
    u.adjudication = ds
    adjudications.push(...ds)
    for (const x of ds) {
      if (x.decision === 'user') questions.push(`${x.finding}: ${x.reason}`)
      else if (x.decision === 'open') openDisputes.push(`${x.finding} (${x.reason})`)
    }
    const applied = ds.filter(x => x.decision === 'fix' || x.decision === 'close')
    if (applied.length) {
      carry = "The Lead's adjudication (apply it first, record it in the plan's review line):\n- " +
        applied.map(x => `${x.decision}: ${x.finding} (${x.reason})`).join('\n- ')
    }
    continue
  }

  const polishDocs = lst(u, 'ready_for_polish')
  if (polishDocs.length && A.polish) {
    const p = A.polish
    const notes = await run(`${COMMON}\nYou are the doc-polish unit of ${ITEM}: follow the ${SKILL} Skill's ` +
      `assets/doc-polish.template.md, filled from the brief ${BRIEF}` +
      (p.skill ? `, with the \`${p.skill}\` Skill` : '') + `. Documents: ${polishDocs.join(', ')}.`,
    p, null, 'doc polish', 'Polish', polishDocs)
    carry = `Doc polish ran on ${polishDocs.join(', ')} (uncommitted). Its notes:\n` +
      (notes || '(no answer: the polish agent died; say so and close out without it)') +
      '\nRead its diff, run the document checks, commit it, then close out (General review, step 5).'
    continue
  }

  if (u.result !== 'incomplete') { stopReason = 'finished'; break }
}

const final = units[units.length - 1]
let result = final.result
if (result === 'failed' || stopReason === 'unit died') result = 'failed'
else if (final.cleanup_pending || questions.length || openDisputes.length || stopReason === 'adjudicator died') result = 'blocked'
const unitCap = stopReason === null && final.result === 'incomplete' && units.length >= MAX_UNITS
if (unitCap) log(`unit cap ${MAX_UNITS} reached; ${ITEM} ${STAGE} stays incomplete at: ${final.next}`)

const lastWith = key => { for (let i = units.length - 1; i >= 0; i--) if (units[i][key]) return units[i][key]; return '' }
const out = {
  item: ITEM, stage: STAGE, result, next: final.next,
  unit_count: units.length, unit_cap_reached: unitCap, stop: stopReason || (unitCap ? 'unit cap' : null),
  questions, open_disputes: openDisputes, adjudications,
  cleanup_pending: final.cleanup_pending || '',
  reviewed_sha: lastWith('reviewed_sha'),
  closeout_sha: final.closeout_sha || '',
  reviews: final.reviews || '', step_sizes: final.step_sizes || '',
  handoff: final.handoff || '',
  host_notes: units.map((x, i) => (x.host_notes ? `unit ${i + 1}: ${x.host_notes}` : '')).filter(Boolean),
  units: units.map(x => ({ unit: x.unit, result: x.result, next: x.next })),
}
for (const key of AGGREGATE) out[key] = units.flatMap(x => lst(x, key))
return out
