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
After the launch only the runner writes the record: it records its own PID and
running, then the final state, so a fast exit is never overwritten. A runner
that has not recorded its PID by the deadline is a launch failure (failed); a
runner whose start_id no longer matches the record never launches codex.
Every read-change-write of a record (start, runner, stop) holds the run's
named mutex, so a stop is never overwritten by a runner's stale copy.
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
    # the run is invalid. Default: a whole line `Result state: passed|findings`, plain,
    # `**Result state: findings**` or `**Result state:** findings`, optionally followed by a
    # dash-delimited note; an unmatched ** is rejected.
    [string] $RequirePattern = '(?im)^(?:Result state:[ \t]*(?:passed|findings)(?:[ \t]+[-\u2013\u2014][^\r\n]*?)?(?<!\*)|\*\*Result state:[ \t]*(?:passed|findings)(?:[ \t]+[-\u2013\u2014][^\r\n]*?)?\*\*|\*\*Result state:\*\*[ \t]*(?:passed|findings)(?:[ \t]+[-\u2013\u2014][^\r\n]*?)?(?<!\*))[ \t]*\r?$'
)

$ErrorActionPreference = 'Stop'

function Enter-RunLock([string] $RunName) {
    # One named mutex per run name serializes every read-change-write of its record.
    $m = New-Object Threading.Mutex($false, "stage-team-run-$RunName")
    try { if (-not $m.WaitOne(30000)) { throw "The record of run '$RunName' stayed locked for 30 s." } }
    catch [Threading.AbandonedMutexException] { }  # its last holder died; the mutex is ours now
    $m
}

$registry = Join-Path $env:LOCALAPPDATA 'stage-team\runs'
New-Item -ItemType Directory -Force $registry, $LogDir | Out-Null
$runFile = Join-Path $registry "$Name.json"
if (-not (Test-Path $PromptFile)) { throw "Prompt file not found: $PromptFile" }

$codexArgs = @('exec', '-C', (Resolve-Path $WorkDir).Path, '-s', $Sandbox)
if ($Model)  { $codexArgs += @('-m', $Model) }
if ($Effort) { $codexArgs += @('-c', "model_reasoning_effort=$Effort") }
foreach ($d in $AddDir) { $codexArgs += @('--add-dir', $d) }
$out = Join-Path $LogDir "$Name.out.md"
$log = Join-Path $LogDir "$Name.log"
$codexArgs += @('-o', $out, "Read and follow the brief at $((Resolve-Path $PromptFile).Path)")
$startId = [guid]::NewGuid().ToString('N')

$lock = Enter-RunLock $Name
try {
    if (Test-Path $runFile) {
        $old = Get-Content $runFile -Raw | ConvertFrom-Json
        $oldProc = if ($old.pid) { Get-Process -Id $old.pid -ErrorAction SilentlyContinue }
        $oldAlive = $oldProc -and $old.pid_started_utc -and
            ($oldProc.StartTime.ToUniversalTime().ToString('o') -eq $old.pid_started_utc)
        if ($old.state -eq 'running' -and $oldAlive) {
            throw "Run '$Name' is still running (PID $($old.pid)). Stop it or choose another name."
        }
        if ($old.state -eq 'starting' -and $old.start_deadline_utc -and
            [datetime]::Parse($old.start_deadline_utc).ToUniversalTime() -gt (Get-Date).ToUniversalTime()) {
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
        log = $log; out = $out; pid = $null; pid_started_utc = $null; state = 'starting'; exit_code = $null
        require_pattern = $RequirePattern; start_id = $startId
        started_utc = (Get-Date).ToUniversalTime().ToString('o'); finished_utc = $null
        # A floor keeps -StartCheckSeconds 0 (report at once) from being a launch failure at once.
        start_deadline_utc = (Get-Date).ToUniversalTime().AddSeconds([math]::Max($StartCheckSeconds, 30)).ToString('o')
        timeout_minutes = $TimeoutMinutes; session_id = $null
    }
    $run | ConvertTo-Json | Set-Content $runFile -Encoding UTF8
} finally { $lock.ReleaseMutex() }

$runner = Join-Path $PSScriptRoot 'Invoke-WorkerRun.ps1'
$psArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$runner`"", '-RunFile', "`"$runFile`"", '-StartId', $startId)
$startArgs = @{ FilePath = 'powershell.exe'; ArgumentList = $psArgs; PassThru = $true }
if ($Visibility -eq 'log') { $startArgs.WindowStyle = 'Hidden' }
# From here on only the runner writes the record (its PID, running, the final state).
Start-Process @startArgs | Out-Null

# Start check: the run must produce output and must not wait on stdin.
Start-Sleep -Seconds $StartCheckSeconds
& (Join-Path $PSScriptRoot 'Get-WorkerStatus.ps1') -Name $Name
