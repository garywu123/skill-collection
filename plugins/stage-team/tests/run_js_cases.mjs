// Replays tests/runner-cases.json against the Claude Code runner workflows/stage-run.js.
//
// The script body runs as an async function with stub `agent`, `phase`, `log`
// and `args`, as the Workflow tool runs it (the `export` before `meta` is
// removed). Each case scripts the agents' results in call order; the harness
// checks call kinds, prompts, models and agent types, and the returned result.
// A scripted death returns null, as agent() does. Exits non-zero on any failure.
import { strict as assert } from 'node:assert'
import { spawnSync } from 'node:child_process'
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = join(dirname(fileURLToPath(import.meta.url)), '..')
const source = readFileSync(join(root, 'platforms/claude/workflows/stage-run.js'), 'utf8')
  .replace(/^export const meta/m, 'const meta')
const cases = JSON.parse(readFileSync(join(root, 'tests/runner-cases.json'), 'utf8'))
const AsyncFunction = Object.getPrototypeOf(async function () {}).constructor
const runner = new AsyncFunction('args', 'agent', 'phase', 'log', source)
const clone = x => JSON.parse(JSON.stringify(x))
const codexSkill = join(root, 'dist/codex/stage-team/skills/stage-team')
const codexRunner = existsSync(join(codexSkill, 'scripts/run-stage.mjs'))
  ? (await import(new URL('../dist/codex/stage-team/skills/stage-team/scripts/run-stage.mjs', import.meta.url))).runStage
  : null

function kindOf(o) {
  if (o.label === 'doc polish') return 'polish'
  const props = (o.schema && o.schema.properties) || {}
  if ('result' in props) return 'unit'
  if ('decisions' in props) return 'judge'
  if ('ok' in props) return 'preflight'
  return 'unit'
}

async function runCase(c, cwd) {
  const args = Object.assign(clone(cases.defaults.args), clone(c.args || {}))
  const calls = clone(c.calls)
  const errors = []
  async function agent(prompt, o = {}) {
    if (!calls.length) { errors.push(`unexpected agent call: ${o.label}`); return null }
    const call = calls.shift()
    const want = ['unit', 'judge', 'polish', 'preflight', 'die'].find(k => k in call)
    const kind = kindOf(o)
    if (want !== 'die' && want !== kind) errors.push(`call ${o.label}: expected ${want}, got ${kind}`)
    for (let s of call.prompt_has || []) {
      if (cwd) s = s.replace(cases.defaults.args.skill_path, codexSkill)
      if (!prompt.includes(s)) errors.push(`call ${o.label}: prompt lacks ${JSON.stringify(s)}`)
    }
    for (const s of call.prompt_lacks || []) if (prompt.includes(s)) errors.push(`call ${o.label}: prompt has ${JSON.stringify(s)}`)
    if ('expect_model' in call && o.model !== call.expect_model) errors.push(`call ${o.label}: model ${o.model} != ${call.expect_model}`)
    if ('expect_effort' in call && o.effort !== call.expect_effort) errors.push(`call ${o.label}: effort ${o.effort} != ${call.expect_effort}`)
    if (!cwd && 'expect_agent' in call && o.agentType !== call.expect_agent) errors.push(`call ${o.label}: agentType ${o.agentType} != ${call.expect_agent}`)
    if (want === 'die') return null
    if (want === 'unit') return Object.assign(clone(cases.defaults.unit), call.unit)
    return call[want]
  }
  let res
  try {
    if (cwd) {
      for (const role of [args.writer, args.judge, args.polish]) if (role) role.effort ??= 'ultra'
      if (args.polish) args.polish.advisor = { provider: 'agy', model: 'gemini-4-neon-low' }
      res = await codexRunner(args, cwd, undefined, async (cli, prompt) => {
        const flag = name => cli.includes(name) ? cli[cli.indexOf(name) + 1] : undefined
        const schema = flag('--output-schema') && JSON.parse(readFileSync(flag('--output-schema'), 'utf8'))
        const o = { schema, model: flag('-m'), effort: flag('-c').split('=')[1], label: schema ? 'structured' : 'doc polish' }
        const kind = kindOf(o)
        const sandbox = kind === 'judge' ? 'read-only' : 'workspace-write'
        if (flag('--sandbox') !== sandbox || cli.at(-1) !== '-') errors.push(`${kind}: wrong sandbox or stdin arguments`)
        const role = kind === 'judge' ? args.judge : kind === 'polish' ? args.polish : args.writer
        if (o.effort !== role.effort || o.model !== role.model) errors.push(`${kind}: role settings were not forwarded`)
        const hasAdvice = prompt.includes('Advisor suggestions as JSON text: "fixture advice"')
        if (hasAdvice !== (kind === 'polish')) errors.push(`${kind}: unexpected polish advisor handoff`)
        const answer = await agent(prompt, o)
        if (answer === null) throw new Error('scripted unit death')
        if (schema && (schema.additionalProperties !== false || schema.required.length !== Object.keys(schema.properties).length)) {
          errors.push(`${kind}: expected a strict Codex output schema`)
        }
        const response = schema ? JSON.stringify(Object.fromEntries(Object.entries(schema.properties).map(([key, prop]) =>
          [key, answer[key] ?? (prop.type === 'array' ? [] : '')]))) : answer
        writeFileSync(flag('-o'), response)
      }, async (advisor, _args, docs) => {
        assert.deepEqual(advisor, { provider: 'agy', model: 'gemini-4-neon-low' })
        assert.deepEqual(docs, ['docs/a.md'])
        return { name: 'fixture-advisor', state: 'done', markdown: 'fixture advice' }
      })
    } else {
      res = await runner(args, agent, () => {}, () => {})
    }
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

async function checkCodexBoundaries(cwd) {
  const stageDir = join(cwd, '.stage-team')
  const config = join(stageDir, 'config.yaml')
  const lock = join(stageDir, 'codex-run.lock')
  const hookPath = join(codexSkill, '../../hooks/stage-hooks.mjs')
  const env = { ...process.env }
  delete env.STAGE_TEAM_CODEX_UNIT
  function hook(hook_event_name, hookEnv = env) {
    const call = spawnSync(process.execPath, [hookPath], {
      input: JSON.stringify({ cwd, hook_event_name, session_id: 'fixture-id' }),
      encoding: 'utf8', env: hookEnv,
    })
    assert.equal(call.status, 0, call.stderr)
    return call.stdout.trim()
  }
  assert.equal(hook('SessionStart'), '')
  mkdirSync(stageDir, { recursive: true })
  writeFileSync(config, 'schema_version: 3\n')
  assert.match(JSON.parse(hook('SessionStart')).hookSpecificOutput.additionalContext, /fixture-id/)
  assert.match(JSON.parse(hook('PostCompact')).hookSpecificOutput.additionalContext, /STATUS\.md/)
  assert.equal(hook('SessionStart', { ...env, STAGE_TEAM_CODEX_UNIT: '1' }), '')

  const args = { ...cases.defaults.args, writer: { model: 'gpt-6.3-astra', effort: 'ultra' },
    judge: { model: 'gpt-6.3-astra', effort: 'high' } }
  await assert.rejects(codexRunner({ ...args, polish: { model: 'gpt-6.1-terra', effort: 'low', advisor: 'neo_low' } }, cwd),
    /polish\.advisor must be resolved/)
  writeFileSync(lock, 'existing')
  await assert.rejects(codexRunner(args, cwd), { code: 'EEXIST' })
  assert.equal(readFileSync(lock, 'utf8'), 'existing')
  rmSync(lock)
  const result = await codexRunner(args, cwd, undefined, async cli => {
    writeFileSync(cli[cli.indexOf('-o') + 1], '{"result":"done-reviewed"}')
  })
  assert.equal(result.result, 'failed')
  assert.equal(existsSync(lock), false)
  console.log('ok   Codex: hook scope, writer lock and malformed response')

  const polishArgs = { ...args, stage: 'feature-review', polish: { model: 'gpt-6.1-terra', effort: 'low',
    advisor: { provider: 'agy', model: 'gemini-4-neon-low' } } }
  for (const cleanupPending of [null, 'fixture-advisor: cleanup unconfirmed']) {
    let units = 0
    const outcome = await codexRunner(polishArgs, cwd, undefined, async (cli, prompt) => {
      assert.ok(cli.includes('--output-schema'), 'Terra must be skipped without advisor output')
      const first = ++units === 1
      if (!first) assert.match(prompt, /Polish skipped/)
      const schema = JSON.parse(readFileSync(cli[cli.indexOf('--output-schema') + 1], 'utf8'))
      const unit = Object.fromEntries(Object.entries(schema.properties).map(([key, field]) =>
        [key, field.type === 'array' ? [] : '']))
      Object.assign(unit, first
        ? { unit: 'review', result: 'incomplete', next: 'polish', ready_for_polish: ['docs/a.md'] }
        : { unit: 'closeout', result: 'done-reviewed', next: 'none' })
      writeFileSync(cli[cli.indexOf('-o') + 1], JSON.stringify(unit))
    }, async () => ({ name: 'fixture-advisor', state: 'failed', cleanup_pending: cleanupPending, markdown: '' }))
    assert.equal(units, cleanupPending ? 1 : 2)
    assert.equal(outcome.result, cleanupPending ? 'blocked' : 'done-reviewed')
    assert.equal(outcome.cleanup_pending, cleanupPending ?? '')
    assert.match(outcome.workers.at(-1), /fixture-advisor/)
  }
  console.log('ok   Codex: missing polish advice skips edits and unconfirmed cleanup blocks closeout')
}

let failed = 0
for (const host of codexRunner ? ['Claude', 'Codex'] : ['Claude']) {
  const cwd = host === 'Codex' ? mkdtempSync(join(tmpdir(), 'stage-team-tests-')) : undefined
  let hostFailures = 0
  try {
    for (const c of cases.cases) {
      const errs = await runCase(c, cwd)
      console.log(`${errs.length ? 'FAIL' : 'ok  '} ${host}: ${c.name}`)
      for (const e of errs) console.log('     ' + e)
      if (errs.length) hostFailures++
    }
    if (cwd) await checkCodexBoundaries(cwd)
  } finally {
    if (cwd) rmSync(cwd, { recursive: true, force: true })
  }
  console.log(`${host}: ${cases.cases.length - hostFailures}/${cases.cases.length} cases passed`)
  failed += hostFailures
}
process.exit(failed ? 1 : 0)
