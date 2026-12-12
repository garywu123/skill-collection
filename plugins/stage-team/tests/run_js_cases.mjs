// Replays tests/runner-cases.json against the Claude Code runner workflows/stage-run.js.
//
// The script body runs as an async function with stub `agent`, `phase`, `log`
// and `args`, as the Workflow tool runs it (the `export` before `meta` is
// removed). Each case scripts the agents' results in call order; the harness
// checks call kinds, prompts, models and agent types, and the returned result.
// A scripted death returns null, as agent() does. Exits non-zero on any failure.
import { readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = join(dirname(fileURLToPath(import.meta.url)), '..')
const source = readFileSync(join(root, 'platforms/claude/workflows/stage-run.js'), 'utf8')
  .replace(/^export const meta/m, 'const meta')
const cases = JSON.parse(readFileSync(join(root, 'tests/runner-cases.json'), 'utf8'))
const AsyncFunction = Object.getPrototypeOf(async function () {}).constructor
const runner = new AsyncFunction('args', 'agent', 'phase', 'log', source)
const clone = x => JSON.parse(JSON.stringify(x))

function kindOf(o) {
  if (o.label === 'doc polish') return 'polish'
  const props = (o.schema && o.schema.properties) || {}
  if ('result' in props) return 'unit'
  if ('decisions' in props) return 'judge'
  if ('ok' in props) return 'preflight'
  return 'unit'
}

async function runCase(c) {
  const args = Object.assign(clone(cases.defaults.args), clone(c.args || {}))
  const calls = clone(c.calls)
  const errors = []
  async function agent(prompt, o = {}) {
    if (!calls.length) { errors.push(`unexpected agent call: ${o.label}`); return null }
    const call = calls.shift()
    const want = ['unit', 'judge', 'polish', 'preflight', 'die'].find(k => k in call)
    const kind = kindOf(o)
    if (want !== 'die' && want !== kind) errors.push(`call ${o.label}: expected ${want}, got ${kind}`)
    for (const s of call.prompt_has || []) if (!prompt.includes(s)) errors.push(`call ${o.label}: prompt lacks ${JSON.stringify(s)}`)
    for (const s of call.prompt_lacks || []) if (prompt.includes(s)) errors.push(`call ${o.label}: prompt has ${JSON.stringify(s)}`)
    if ('expect_model' in call && o.model !== call.expect_model) errors.push(`call ${o.label}: model ${o.model} != ${call.expect_model}`)
    if ('expect_effort' in call && o.effort !== call.expect_effort) errors.push(`call ${o.label}: effort ${o.effort} != ${call.expect_effort}`)
    if ('expect_agent' in call && o.agentType !== call.expect_agent) errors.push(`call ${o.label}: agentType ${o.agentType} != ${call.expect_agent}`)
    if (want === 'die') return null
    if (want === 'unit') return Object.assign(clone(cases.defaults.unit), call.unit)
    return call[want]
  }
  let res
  try {
    res = await runner(args, agent, () => {}, () => {})
  } catch (e) {
    return errors.concat(`runner threw: ${e.stack || e}`)
  }
  if (calls.length) errors.push(`${calls.length} scripted call(s) not made`)
  for (const [k, v] of Object.entries(c.expect)) {
    let got = res ? res[k] : undefined
    if (k === 'adjudications') got = (got || []).length
    if (JSON.stringify(got) !== JSON.stringify(v)) errors.push(`${k}: ${JSON.stringify(got)} != ${JSON.stringify(v)}`)
  }
  return errors
}

let failed = 0
for (const c of cases.cases) {
  const errs = await runCase(c)
  console.log((errs.length ? 'FAIL ' : 'ok   ') + c.name)
  for (const e of errs) console.log('     ' + e)
  if (errs.length) failed++
}
console.log(`${cases.cases.length - failed}/${cases.cases.length} cases passed`)
process.exit(failed ? 1 : 0)
