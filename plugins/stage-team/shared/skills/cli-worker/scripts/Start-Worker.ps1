<#
.SYNOPSIS
Starts one CLI worker, registers it, and checks that it really started.

.DESCRIPTION
-Provider selects the CLI: codex (`codex exec`), agy (Antigravity `agy -p`,
read-only only), or claude (Claude Code `claude -p`). A fresh start must pass
-Provider (a resume takes it from the earlier record). A model known not to
run on the provider is refused before anything starts: codex with gemini-*,
claude-*, opus, sonnet or haiku; claude with gemini-* or gpt-*. agy is not
checked (it serves other vendors' models too).
-PromptFile is resolved as a literal path, first from the caller's current
folder, then from the working folder; the record keeps its absolute path. A provider is one branch in the provider switch below: its
arguments, how its answer reaches the -o file, and the log pattern of its
session id. The CLI's path comes from $env:USERPROFILE\.cli-worker\providers.json
(`{"codex": "<path>", "agy": "<path>", "claude": "<path>"}`) when it names the provider, else from PATH.
Writes a run record to $env:LOCALAPPDATA\cli-worker\runs\<Name>.json as
starting, with a new start_id and start_deadline_utc -StartCheckSeconds ahead
(at least 30 s), launches Invoke-WorkerRun.ps1 -StartId <start_id> (which runs
the CLI with stdin from NUL), then waits -StartCheckSeconds and reports
the state: starting, running, stalled, done or failed. -StartCheckSeconds 0
reports at once, usually starting.
After the launch only the runner (its PID, running, its result) and
Stop-Worker.ps1 write the record, each under the record's lock (RunRecord.ps1)
and only for the same start_id, so neither overwrites the other.
A name is refused while its previous runner is still alive (whatever the
record says), while it is starting or stopping, while it lost its runner
without a final state (run Stop-Worker.ps1 first), while its stop could not
confirm cleanup, or while its record is unreadable: a new start never takes
over a record whose processes may still run. After a manual check finds no
process of the run left, Stop-Worker.ps1 -ClearHash frees the name.
A worker that has not written its log, or waits on stdin, is reported stalled.
An old -o file or log that cannot be deleted stops the start.
Logs and the answer file go to -LogDir, by default $env:TEMP\cli-worker\logs
(a resume without -LogDir uses the earlier run's log folder), outside any repository; never under $env:LOCALAPPDATA, which a packaged host
redirects into a reparse point that Codex refuses for -o. -SkipGitRepoCheck
lets the worker run in a folder that is not a Git repository.

-ResumeFrom <run> continues that run's conversation in a new run (its own
record, log and answer, linked by resumed_from): the earlier run must be final
(done, invalid or failed, or stopped with confirmed cleanup) with a session id,
and no live run may continue the same conversation. Model, effort, sandbox,
working folder and -SkipGitRepoCheck come from the earlier record; passing a
different one is refused. Codex resume takes no extra folders: folders the
earlier run added stay readable under read-only, not writable.

.EXAMPLE
.\Start-Worker.ps1 -Name astra-review-r1 -WorkDir D:\repo -PromptFile D:\tmp\brief.md `
  -Provider codex -Sandbox read-only -Model gpt-6.3-astra -Effort high
.\Start-Worker.ps1 -Name notebook-consult-1 -WorkDir D:\notes -PromptFile D:\tmp\ask.md `
  -Provider codex -Model gpt-6.3-astra -Effort medium -SkipGitRepoCheck
.\Start-Worker.ps1 -Name astra-review-r1-reply-1 -ResumeFrom astra-review-r1 -PromptFile D:\tmp\reply.md
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [ValidatePattern('^[A-Za-z0-9._-]+$')] [string] $Name,
    [string] $WorkDir,
    [ValidatePattern('^[A-Za-z0-9._-]+$')] [string] $ResumeFrom,
    [Parameter(Mandatory)] [string] $PromptFile,
    # Required for a fresh start; a resume takes it from the earlier record.
    [ValidateSet('codex', 'agy', 'claude')] [string] $Provider,
    [ValidateSet('read-only', 'workspace-write')] [string] $Sandbox = 'read-only',
    [string] $Model,
    [string] $Effort,
    [string[]] $AddDir = @(),
    [switch] $SkipGitRepoCheck,
    [ValidateSet('window', 'log')] [string] $Visibility = 'window',
    [string] $LogDir = (Join-Path $env:TEMP 'cli-worker\logs'),
    [int] $TimeoutMinutes = 30,
    [int] $StartCheckSeconds = 45,
    # A done run's -o file must match this (case-insensitive regex, checked per line), else
    # the run is invalid. Default: a line that starts with the status field, plain
    # `Result state: passed|findings`, `**Result state:** findings` or bold up to a closing
    # `**` (`**Result state: findings**`, `**Result state: findings - 2 blocking**`), or a
    # bold value (`Result state: **findings**`), then the line's end or whitespace and any note.
    [string] $RequirePattern = '(?im)^(?:Result state:[ \t]*(?:passed|findings)|Result state:[ \t]*\*\*(?:passed|findings)\*\*|\*\*Result state:[ \t]*(?:passed|findings)(?:[ \t][^\r\n]*?)?\*\*|\*\*Result state:\*\*[ \t]*(?:passed|findings))(?:[ \t][^\r\n]*)?\r?$'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'RunRecord.ps1')

if (-not $ResumeFrom -and -not $Provider) { throw '-Provider is required for a fresh start (codex, agy or claude).' }
New-Item -ItemType Directory -Force $RunRegistry | Out-Null
$runFile = Join-Path $RunRegistry "$Name.json"
# Relative paths resolve against the caller's folder at start; a later reader's is unknown.
$callerDir = (Get-Location -PSProvider FileSystem).Path
$conversation = $null
if ($ResumeFrom) {
    if ($ResumeFrom -eq $Name) { throw "-ResumeFrom needs a new run name, not '$Name'." }
    $prevFile = Join-Path $RunRegistry "$ResumeFrom.json"
    $prevLock = Enter-RunLock $prevFile
    try { $prev = Read-RunRecord $prevFile } finally { $prevLock.Dispose() }
    if (-not $prev) { throw "No run record '$ResumeFrom' to resume." }
    # Without -LogDir a resumed run's log and answer go beside the earlier run's.
    if (-not $PSBoundParameters.ContainsKey('LogDir') -and $prev.log) { $LogDir = Split-Path -Parent $prev.log }
    if (Test-RunnerAlive $prev) { throw "Run '$ResumeFrom' is still running." }
    $final = $prev.state -in 'done', 'invalid', 'failed' -or ($prev.state -eq 'stopped' -and $prev.cleanup -eq 'confirmed')
    if (-not $final) { throw "Run '$ResumeFrom' is $($prev.state) (cleanup $($prev.cleanup)): resume only a final run with confirmed cleanup." }
    $conversation = if ($prev.conversation) { $prev.conversation } else { $prev.session_id }
    if (-not $conversation) { throw "Run '$ResumeFrom' has no session id to resume." }
    # The conversation keeps its settings; a different one passed here is refused, never applied silently.
    foreach ($pair in @(@('Provider', 'tool'), @('Sandbox', 'sandbox'), @('Model', 'model'), @('Effort', 'effort'))) {
        # A value the earlier record lacks is checked below, not compared with nothing.
        if ($PSBoundParameters.ContainsKey($pair[0]) -and "$($prev.($pair[1]))" -ne '' -and "$($PSBoundParameters[$pair[0]])" -ne "$($prev.($pair[1]))") {
            throw "-$($pair[0]) differs from run '$ResumeFrom' ($($prev.($pair[1]))); a resumed run keeps its settings."
        }
    }
    if ($PSBoundParameters.ContainsKey('WorkDir') -and (Resolve-Path $WorkDir).Path -ne $prev.workdir) {
        throw "-WorkDir differs from run '$ResumeFrom' ($($prev.workdir))."
    }
    if ($AddDir) { throw "-AddDir is not available with -ResumeFrom (a resumed conversation takes no extra folders)." }
    # Older records carry the skip flag only in their arguments.
    $prevSkip = if ($null -ne $prev.skip_git_repo_check) { [bool]$prev.skip_git_repo_check } else { @($prev.args) -contains '--skip-git-repo-check' }
    if ($PSBoundParameters.ContainsKey('SkipGitRepoCheck') -and [bool]$SkipGitRepoCheck -ne $prevSkip) {
        throw "-SkipGitRepoCheck differs from run '$ResumeFrom' ($prevSkip); a resumed run keeps its settings."
    }
    # A setting the earlier run left to the user's config is unknown: name it, never guess it.
    # An agy model id carries its effort (gemini-4-neon-high), and claude effort is optional, so they need only the model.
    foreach ($pair in @(@('Model', 'model'), @('Effort', 'effort'))) {
        if ($prev.tool -in 'agy', 'claude' -and $pair[0] -eq 'Effort') { continue }
        if (-not $prev.($pair[1]) -and -not $PSBoundParameters.ContainsKey($pair[0])) {
            throw "Run '$ResumeFrom' recorded no $($pair[1]) (it used the user's config); pass -$($pair[0]) with the value it ran with."
        }
    }
    $Provider = $prev.tool; $Sandbox = $prev.sandbox
    if ($prev.model) { $Model = $prev.model }
    if ($prev.effort) { $Effort = $prev.effort }
    if ([string]::IsNullOrWhiteSpace($Model) -or ($Provider -notin 'agy', 'claude' -and [string]::IsNullOrWhiteSpace($Effort))) {
        throw "A resumed run needs a model and an effort; pass the values run '$ResumeFrom' ran with."
    }
    $WorkDir = $prev.workdir; $SkipGitRepoCheck = $prevSkip
} elseif (-not $WorkDir) {
    throw '-WorkDir is required unless -ResumeFrom is given.'
} else {
    $WorkDir = (Resolve-Path $WorkDir).Path
}
# Refuse only pairs known not to run; agy serves other vendors' models, so it is not checked.
$incompatible = @{ codex = '^(gemini-.*|claude-.*|opus|sonnet|haiku)$'; claude = '^(gemini-|gpt-)' }
if ($Model -and $incompatible[$Provider] -and $Model -match $incompatible[$Provider]) {
    throw "Model '$Model' does not run on provider $Provider; pass the provider that serves it."
}
# The prompt file: a literal path, from the caller's folder first, then from the working folder.
$promptPath = $null
foreach ($base in @($callerDir, $WorkDir)) {
    $candidate = if ([IO.Path]::IsPathRooted($PromptFile)) { $PromptFile } else { Join-Path $base $PromptFile }
    if (Test-Path -LiteralPath $candidate -PathType Leaf) { $promptPath = (Resolve-Path -LiteralPath $candidate).Path; break }
}
if (-not $promptPath) { throw "Prompt file not found: $PromptFile (looked in '$callerDir' and '$WorkDir')." }
$ask = "Read and follow the brief at $promptPath"
if (-not [IO.Path]::IsPathRooted($LogDir)) { $LogDir = Join-Path $callerDir $LogDir }
New-Item -ItemType Directory -Force $LogDir | Out-Null
# The record keeps absolute paths: a later reader's current folder is unknown.
$LogDir = (Resolve-Path -LiteralPath $LogDir).Path
$out = Join-Path $LogDir "$Name.out.md"
$log = Join-Path $LogDir "$Name.log"
# Where a CLI lives is machine-local: providers.json, else PATH; the record keeps the full path.
$providerConfig = Join-Path $env:USERPROFILE '.cli-worker\providers.json'
$command = $null
if (Test-Path -LiteralPath $providerConfig) {
    $command = (Get-Content -LiteralPath $providerConfig -Raw | ConvertFrom-Json).$Provider
    if ($command -and -not (Test-Path -LiteralPath $command -PathType Leaf)) {
        throw "$providerConfig names '$command' for $Provider, which does not exist."
    }
}
if (-not $command) {
    $found = Get-Command $Provider -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $found) { throw "No '$Provider' CLI on PATH; set its path in $providerConfig (cli.md, Providers)." }
    $command = $found.Source
}
$answerFrom = $null
$agySettings = $null
switch ($Provider) {
    'codex' {
        if ($ResumeFrom) {
            # resume takes no -C or -s: the runner changes to the folder, sandbox_mode sets the access.
            $cliArgs = @('exec', 'resume', $conversation, '-c', "sandbox_mode=$Sandbox")
        } else {
            $cliArgs = @('exec', '-C', $WorkDir, '-s', $Sandbox)
            foreach ($d in $AddDir) { $cliArgs += @('--add-dir', $d) }
        }
        if ($Model)  { $cliArgs += @('-m', $Model) }
        if ($Effort) { $cliArgs += @('-c', "model_reasoning_effort=$Effort") }
        if ($SkipGitRepoCheck) { $cliArgs += '--skip-git-repo-check' }
        $cliArgs += @('-o', $out, $ask)
        $sessionPattern = 'session id:\s*(\S+)'
    }
    'agy' {
        # Advisory read-only (cli.md, Known Limits): the settings deny agy's file-write tool, but
        # under request-review agy 1.5.30 runs any shell command; strict would deny every read too.
        if ($Sandbox -ne 'read-only') { throw 'Provider agy supports only -Sandbox read-only.' }
        $agySettings = Join-Path $LogDir "$Name.agy-settings.json"
        $cliArgs = @('-p', $ask, '--output-format', 'stream-json', '--settings', $agySettings)
        if ($ResumeFrom) { $cliArgs += @('--conversation', $conversation) }
        else { foreach ($d in $AddDir) { $cliArgs += @('--add-dir', $d) } }
        if ($Model)  { $cliArgs += @('--model', $Model) }
        if ($Effort) { $cliArgs += @('--effort', $Effort) }
        $sessionPattern = '"conversation_id":"([0-9a-f-]{36})"'
        # agy prints its answer only in the final result event; the runner writes it to -o.
        $answerFrom = 'agy-stream-json'
    }
    'claude' {
        $cliArgs = @('-p', $ask, '--output-format', 'stream-json', '--verbose', '--permission-prompts', 'none')
        if ($Sandbox -eq 'read-only') {
            $cliArgs += @(
                '--permission-mode', 'plan',
                '--disallowedTools', 'Edit,Write,NotebookEdit',
                '--allowedTools', 'Read,Glob,Grep,Bash(git status:*),Bash(git diff:*),Bash(git log:*),Bash(git show:*),Bash(git rev-parse:*),Bash(git ls-files:*)'
            )
        } else {
            $cliArgs += @('--permission-mode', 'acceptEdits')
        }
        if ($ResumeFrom) { $cliArgs += @('--resume', $conversation) }
        else { foreach ($d in $AddDir) { $cliArgs += @('--add-dir', $d) } }
        if ($Model)  { $cliArgs += @('--model', $Model) }
        if ($Effort) { $cliArgs += @('--effort', $Effort) }
        $sessionPattern = '"session_id":"([0-9a-f-]{36})"'
        # claude prints its answer in the final type=result event; the runner writes it to -o.
        $answerFrom = 'claude-stream-json'
    }
}
$startId = [guid]::NewGuid().ToString('N')

# A conversation lock makes the continuation check and the new record one step, so two
# starts with different names cannot both continue the same conversation.
$convLock = if ($ResumeFrom) { Enter-RunLock (Join-Path $RunRegistry "conversation-$conversation.json") }
try {
if ($ResumeFrom) {
    foreach ($f in Get-ChildItem $RunRegistry -Filter *.json -ErrorAction SilentlyContinue) {
        if ($f.BaseName -eq $Name) { continue }
        $other = $null
        try { $l = Enter-RunLock $f.FullName; try { $other = Read-RunRecord $f.FullName } finally { $l.Dispose() } }
        catch {
            # An unreadable record is skipped only when its conversation is known and another one.
            $raw = try { [IO.File]::ReadAllText($f.FullName) } catch { '' }
            $ids = [regex]::Matches($raw, '"(?:conversation|session_id)"\s*:\s*"([^"]+)"') | ForEach-Object { $_.Groups[1].Value }
            if (-not $ids -or $ids -contains $conversation) {
                throw "Record '$($f.FullName)' cannot be read and may belong to this conversation: $($_.Exception.Message) Recover or clear it first (cli.md, Known Limits)."
            }
            continue
        }
        if (-not $other -or $other.conversation -ne $conversation) { continue }
        $live = $other.state -in 'starting', 'running', 'stopping' -or (Test-RunnerAlive $other)
        $unclean = $other.state -eq 'stopped' -and $other.cleanup -ne 'confirmed'
        if ($live -or $unclean) {
            throw "Run '$($other.name)' of this conversation is $($other.state) (cleanup $($other.cleanup)); stop it or confirm its cleanup first."
        }
    }
}

$lock = Enter-RunLock $runFile
try {
    $old = $null
    try { $old = Read-RunRecord $runFile }
    catch { throw "$($_.Exception.Message) Clear it after a manual cleanup check (cli.md, Known Limits: receipt, then Stop-Worker.ps1 -ClearHash), or choose another name." }
    if ($old) {
        if (Test-RunnerAlive $old) {
            throw "Run '$Name' still has a live runner (PID $($old.pid), state $($old.state)). Stop it or choose another name."
        }
        if ($old.state -eq 'stopping') {
            throw "Run '$Name' is being stopped. Wait for its stop, or, if Get-WorkerStatus.ps1 says 'stop interrupted', run Stop-Worker.ps1 -Name $Name; or choose another name."
        }
        if ($old.state -eq 'running') {
            # The runner died without a final state; its processes may still run.
            throw "Run '$Name' lost its runner without a final state. Run Stop-Worker.ps1 -Name $Name first, or choose another name."
        }
        if ($old.state -eq 'stopped' -and $old.cleanup -eq 'unconfirmed') {
            throw "Run '$Name' was stopped without confirmed cleanup. Clear it after a manual cleanup check (cli.md, Known Limits: receipt, then Stop-Worker.ps1 -ClearHash), or choose another name."
        }
        $oldDeadline = ConvertTo-UtcTime $old.start_deadline_utc
        if ($old.state -eq 'starting' -and $oldDeadline -and $oldDeadline -gt (Get-Date).ToUniversalTime()) {
            throw "Run '$Name' is still starting. Wait for its start check or choose another name."
        }
        # Names are machine-wide: a final record from another folder belongs to another caller.
        if ($old.workdir -and $old.workdir -ne $WorkDir) {
            throw "Run '$Name' already has a record for folder '$($old.workdir)', not '$WorkDir'. Choose a name with a caller prefix (for example '<checkout>-$Name')."
        }
    }
    # A stale -o file or log could pass as this run's result, so one that cannot go stops the start.
    foreach ($f in @($out, $log, $agySettings) | Where-Object { $_ }) {
        if (Test-Path $f) {
            try { Remove-Item $f -Force -ErrorAction Stop }
            catch { throw "Cannot delete the old output '$f': $($_.Exception.Message) Close what holds it or choose another name." }
        }
    }

    if ($agySettings) {
        $readOnly = [ordered]@{
            toolPermission = 'request-review'
            permissions = [ordered]@{
                allow = @('read_file(*)',
                    'command(regex:git (status|diff|log|show|rev-parse|ls-files)( .*)?)',
                    'command(regex:(Get-Content|Get-ChildItem|Select-String|Test-Path|Get-Item|Resolve-Path)( .*)?)')
                # agy has no edit_file action (it logs such an entry as invalid and ignores it).
                deny = @('write_file(*)')
            }
        }
        Set-Content -LiteralPath $agySettings -Value ($readOnly | ConvertTo-Json -Depth 4) -Encoding ASCII
    }
    $run = [ordered]@{
        name = $Name; tool = $Provider; model = $Model; effort = $Effort; sandbox = $Sandbox
        command = $command; answer_from = $answerFrom
        workdir = $WorkDir; prompt_file = $promptPath; args = $cliArgs; session_pattern = $sessionPattern
        log = $log; out = $out; pid = $null; pid_started_utc = $null; state = 'starting'
        exit_code = $null; result = $null; cleanup = $null
        require_pattern = $RequirePattern; start_id = $startId
        started_utc = (Get-Date).ToUniversalTime().ToString('o'); finished_utc = $null; stop_requested_utc = $null
        # A floor keeps -StartCheckSeconds 0 (report at once) from being a launch failure at once.
        start_deadline_utc = (Get-Date).ToUniversalTime().AddSeconds([math]::Max($StartCheckSeconds, 30)).ToString('o')
        timeout_minutes = $TimeoutMinutes; session_id = $null
        skip_git_repo_check = [bool]$SkipGitRepoCheck; resumed_from = $ResumeFrom; conversation = $conversation
    }
    Write-RunRecord $run $runFile
} finally { $lock.Dispose() }
} finally { if ($convLock) { $convLock.Dispose() } }

$runner = Join-Path $PSScriptRoot 'Invoke-WorkerRun.ps1'
$psArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$runner`"", '-RunFile', "`"$runFile`"", '-StartId', $startId)
$startArgs = @{ FilePath = 'powershell.exe'; ArgumentList = $psArgs; PassThru = $true }
if ($Visibility -eq 'log') { $startArgs.WindowStyle = 'Hidden' }
# From here on this script never writes the record.
Start-Process @startArgs | Out-Null

# Start check: the run must produce output and must not wait on stdin.
Start-Sleep -Seconds $StartCheckSeconds
& (Join-Path $PSScriptRoot 'Get-WorkerStatus.ps1') -Name $Name
