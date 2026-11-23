<#
.SYNOPSIS
Starts one Codex CLI worker, registers it, and checks that it really started.

.DESCRIPTION
Writes a run record to $env:LOCALAPPDATA\stage-team\runs\<Name>.json as
starting, with a new start_id and start_deadline_utc -StartCheckSeconds ahead
(at least 30 s), launches Invoke-WorkerRun.ps1 -StartId <start_id> (which runs
`codex exec` with stdin from NUL), then waits -StartCheckSeconds and reports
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

.EXAMPLE
.\Start-Worker.ps1 -Name astra-review-r1 -WorkDir D:\repo -PromptFile D:\tmp\brief.md `
  -Sandbox read-only -Model gpt-6.2-astra -Effort high -LogDir D:\repo\.stage-team\logs
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [ValidatePattern('^[A-Za-z0-9._-]+$')] [string] $Name,
    [Parameter(Mandatory)] [string] $WorkDir,
    [Parameter(Mandatory)] [string] $PromptFile,
    [ValidateSet('read-only', 'workspace-write')] [string] $Sandbox = 'read-only',
    [string] $Model,
    [string] $Effort,
    [string[]] $AddDir = @(),
    [ValidateSet('window', 'log')] [string] $Visibility = 'window',
    [string] $LogDir = (Join-Path $WorkDir '.stage-team\logs'),
    [int] $TimeoutMinutes = 30,
    [int] $StartCheckSeconds = 45,
    # A done run's -o file must match this (case-insensitive regex, checked per line), else
    # the run is invalid. Default: a line that starts with the status field, plain
    # `Result state: passed|findings`, `**Result state:** findings` or bold up to a closing
    # `**` (`**Result state: findings**`, `**Result state: findings - 2 blocking**`), then
    # the line's end or whitespace and any note.
    [string] $RequirePattern = '(?im)^(?:Result state:[ \t]*(?:passed|findings)|\*\*Result state:[ \t]*(?:passed|findings)(?:[ \t][^\r\n]*?)?\*\*|\*\*Result state:\*\*[ \t]*(?:passed|findings))(?:[ \t][^\r\n]*)?\r?$'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'RunRecord.ps1')

New-Item -ItemType Directory -Force $RunRegistry, $LogDir | Out-Null
$runFile = Join-Path $RunRegistry "$Name.json"
if (-not (Test-Path $PromptFile)) { throw "Prompt file not found: $PromptFile" }

$codexArgs = @('exec', '-C', (Resolve-Path $WorkDir).Path, '-s', $Sandbox)
if ($Model)  { $codexArgs += @('-m', $Model) }
if ($Effort) { $codexArgs += @('-c', "model_reasoning_effort=$Effort") }
foreach ($d in $AddDir) { $codexArgs += @('--add-dir', $d) }
$out = Join-Path $LogDir "$Name.out.md"
$log = Join-Path $LogDir "$Name.log"
$codexArgs += @('-o', $out, "Read and follow the brief at $((Resolve-Path $PromptFile).Path)")
$startId = [guid]::NewGuid().ToString('N')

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
    }
    # A stale -o file or log could pass as this run's result, so one that cannot go stops the start.
    foreach ($f in $out, $log) {
        if (Test-Path $f) {
            try { Remove-Item $f -Force -ErrorAction Stop }
            catch { throw "Cannot delete the old output '$f': $($_.Exception.Message) Close what holds it or choose another name." }
        }
    }

    $run = [ordered]@{
        name = $Name; tool = 'codex'; model = $Model; effort = $Effort; sandbox = $Sandbox
        workdir = $WorkDir; prompt_file = $PromptFile; args = $codexArgs
        log = $log; out = $out; pid = $null; pid_started_utc = $null; state = 'starting'
        exit_code = $null; result = $null; cleanup = $null
        require_pattern = $RequirePattern; start_id = $startId
        started_utc = (Get-Date).ToUniversalTime().ToString('o'); finished_utc = $null; stop_requested_utc = $null
        # A floor keeps -StartCheckSeconds 0 (report at once) from being a launch failure at once.
        start_deadline_utc = (Get-Date).ToUniversalTime().AddSeconds([math]::Max($StartCheckSeconds, 30)).ToString('o')
        timeout_minutes = $TimeoutMinutes; session_id = $null
    }
    Write-RunRecord $run $runFile
} finally { $lock.Dispose() }

$runner = Join-Path $PSScriptRoot 'Invoke-WorkerRun.ps1'
$psArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$runner`"", '-RunFile', "`"$runFile`"", '-StartId', $startId)
$startArgs = @{ FilePath = 'powershell.exe'; ArgumentList = $psArgs; PassThru = $true }
if ($Visibility -eq 'log') { $startArgs.WindowStyle = 'Hidden' }
# From here on this script never writes the record.
Start-Process @startArgs | Out-Null

# Start check: the run must produce output and must not wait on stdin.
Start-Sleep -Seconds $StartCheckSeconds
& (Join-Path $PSScriptRoot 'Get-WorkerStatus.ps1') -Name $Name
