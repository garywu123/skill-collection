export const meta = {
  name: 'stage-team-stage-run',
  description: 'Run one stage-team stage of one item as bounded units in fresh agents',
  whenToUse: 'Started by a stage-team Lead with delegation: workflow; args come from the Lead (references/workflow-mode.md, Run arguments)',
  phases: [
    { title: 'Preflight', detail: 'host checks before the first stage run' },
    { title: 'Units', detail: 'plan, slice, review or closeout units, one writer at a time' },
    { title: 'Adjudicate', detail: 'read-only decision on disputed findings' },
    { title: 'Polish', detail: 'document wording, last' },
  ],
}

// Args (from the Lead, built from .stage-team/config.yaml and the brief):
// { skill, item, stage, brief, writer: {model, effort}, judge: {model, effort},
//   polish: {model, effort, skill} | null, limits: {max_units}, answers, preflight }
const A = args || {}
const SKILL = A.skill || 'stage-team'
const MAX_UNITS = (A.limits && A.limits.max_units) || 6
const opts = (role, extra) => Object.assign({}, role && role.model ? { model: role.model } : {},
  role && role.effort ? { effort: role.effort } : {}, extra || {})

const UNIT = {
  type: 'object',
  properties: {
    result: { type: 'string', enum: ['done-reviewed', 'done-unreviewed', 'incomplete', 'blocked', 'failed'] },
    next: { type: 'string', description: 'none, or the next Step, review, decision or gate that waits' },
    ready_for_polish: { type: 'array', items: { type: 'string' }, description: 'review stage: documents for doc polish, when every review is settled; else empty' },
    questions: { type: 'array', items: { type: 'string' }, description: 'Questions for the user, each with sources checked and a concrete example' },
    disputes: { type: 'array', items: { type: 'string' }, description: 'findings still open after Review Discussion: finding, both positions, requirement, checks and results' },
    reviewed_sha: { type: 'string' },
    closeout_sha: { type: 'string', description: 'or the checkpoint SHA when incomplete' },
    commits: { type: 'array', items: { type: 'string' } },
    checks: { type: 'array', items: { type: 'string' }, description: 'check run and its result' },
    reviews: { type: 'string', description: 'completed reviews per lens, slice rounds apart' },
    steps_done: { type: 'array', items: { type: 'string' } },
    step_sizes: { type: 'string', description: 'plan stage: rough S/M/L per Step' },
    decisions: { type: 'array', items: { type: 'string' } },
    workers: { type: 'array', items: { type: 'string' }, description: 'run name, final state, stopped or not' },
    cleanup_pending: { type: 'string', description: 'empty unless a worker cleanup could not be confirmed' },
    handoff: { type: 'string' },
    host_notes: { type: 'string', description: 'host behavior seen: refused tools or paths, permission prompts, waits' },
  },
  required: ['result', 'next', 'questions', 'disputes', 'commits', 'workers', 'handoff'],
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

const common = `Load the \`${SKILL}\` Skill and read references/workflow-mode.md (Units) first; it says which Stage Sessions rules apply to you and which do not.`

if (A.preflight) {
  phase('Preflight')
  const pf = await agent(
    `${common}\nYou are the preflight unit for item ${A.item}. Run the Preflight checks in references/workflow-mode.md and change no project file. Brief: ${A.brief}.`,
    opts(A.writer, { label: 'preflight', phase: 'Preflight', schema: PREFLIGHT }))
  if (!pf || !pf.ok) return { item: A.item, stage: 'preflight', result: 'failed', preflight: pf }
  if (!A.stage) return { item: A.item, stage: 'preflight', result: 'done', preflight: pf }
}

const units = []
let carry = A.answers && A.answers.length
  ? `The user answered the open Questions; record each answer (their words for authorization) in the plan and the document that owns it, and commit, before other work:\n- ${A.answers.join('\n- ')}`
  : ''
let last = null

phase('Units')
for (let n = 1; n <= MAX_UNITS; n++) {
  last = await agent(
    `${common}\nYou are unit ${n} of the ${A.stage} run of ${A.item}. Brief: ${A.brief}. ` +
    `Work from the plan's current position and git; do one unit as Units says, then return.\n${carry}`,
    opts(A.writer, { label: `${A.stage} unit ${n}`, phase: 'Units', schema: UNIT }))
  if (!last) { last = { result: 'failed', next: 'unit died or was skipped', questions: [], disputes: [], commits: [], workers: [], handoff: '' }; units.push(last); break }
  units.push(last)
  carry = ''

  if (last.cleanup_pending || last.questions.length || ['blocked', 'failed'].includes(last.result)) break

  if (last.disputes.length) {
    const d = await agent(
      `${common}\nYou adjudicate for the Lead, read-only (Review Discussion, Adjudicate) for ${A.item} ${A.stage}. Brief: ${A.brief}. ` +
      `Decide each dispute from the governing contract, both positions and the evidence; open only the files the dispute needs. ` +
      `Use 'user' only for a business or authorization decision.\n- ${last.disputes.join('\n- ')}`,
      opts(A.judge, { label: `adjudicate after unit ${n}`, phase: 'Adjudicate', schema: DECISIONS }))
    const ds = (d && d.decisions) || []
    last.adjudication = ds
    const toUser = ds.filter(x => x.decision === 'user')
    if (!d || toUser.length) {
      last.questions = toUser.map(x => `${x.finding}: ${x.reason}`)
      if (!d) last.result = 'blocked'
      break
    }
    carry = `The Lead's adjudication of the open disputes (apply it first, record it in the plan's review line):\n- ` +
      ds.map(x => `${x.decision}: ${x.finding} (${x.reason})`).join('\n- ')
    continue
  }

  if (last.ready_for_polish && last.ready_for_polish.length && A.polish) {
    phase('Polish')
    const p = await agent(
      `${common}\nYou are the doc-polish unit of ${A.item}: follow the ${SKILL} Skill's assets/doc-polish.template.md, filled from the brief ${A.brief}` +
      (A.polish.skill ? `, with the \`${A.polish.skill}\` Skill` : '') + `. Documents: ${last.ready_for_polish.join(', ')}.`,
      opts(A.polish, { label: 'doc polish', phase: 'Polish' }))
    phase('Units')
    carry = `Doc polish ran on ${last.ready_for_polish.join(', ')} (uncommitted). Its notes:\n${p || '(no answer: the polish agent died; say so and close out without it)'}\n` +
      `Read its diff, run the document checks, commit it, then close out (General review, step 5).`
    continue
  }

  if (last.result !== 'incomplete') break
}

const final = units[units.length - 1]
const stopped = final.result === 'incomplete' && units.length >= MAX_UNITS
if (stopped) log(`unit cap ${MAX_UNITS} reached; ${A.item} ${A.stage} stays incomplete at: ${final.next}`)
return { item: A.item, stage: A.stage, result: final.result, final, units, unit_cap_reached: stopped }
