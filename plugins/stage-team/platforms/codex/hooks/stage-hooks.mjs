import { existsSync, readFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'

function hasProject(cwd) {
  let folder = resolve(cwd)
  while (true) {
    if (existsSync(join(folder, '.stage-team', 'config.yaml'))) return true
    const parent = dirname(folder)
    if (parent === folder || existsSync(join(folder, '.git'))) return false
    folder = parent
  }
}

try {
  const hook = JSON.parse(readFileSync(0, 'utf8'))
  const event = hook.hook_event_name
  if (!process.env.STAGE_TEAM_CODEX_UNIT && hook.cwd && hasProject(hook.cwd)) {
    let message
    if (event === 'SessionStart' && hook.session_id) {
      message = `stage-team: this session's id is ${hook.session_id} (references/host.md, Identity).`
    } else if (event === 'PostCompact') {
      message = 'If you are the Stage Team Lead, reload STATUS.md and the active stage report before deciding what to run next.'
    }
    if (message) {
      console.log(JSON.stringify({ hookSpecificOutput: { hookEventName: event, additionalContext: message } }))
    }
  }
} catch {
  // Missing or incompatible hook input leaves the session alone.
}
