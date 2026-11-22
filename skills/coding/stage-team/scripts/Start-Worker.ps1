<#
.SYNOPSIS
Starts one Codex CLI worker, registers it, and checks that it really started.

.DESCRIPTION
Writes a run record to $env:LOCALAPPDATA\stage-team\runs\<Name>.json, launches
Invoke-WorkerRun.ps1 (which runs `codex exec` with stdin from NUL), then waits
-StartCheckSeconds and reports the state: running, stalled, done or failed.
A worker that has not written its log, or waits on stdin, is reported stalled.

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
    # A done run's -o file must match this (case-insensitive regex), else the run is invalid.
    [string] $RequirePattern = 'result state'
)

$ErrorActionPreference = 'Stop'
$registry = Join-Path $env:LOCALAPPDATA 'stage-team\runs'
New-Item -ItemType Directory -Force $registry, $LogDir | Out-Null
$runFile = Join-Path $registry "$Name.json"
if (Test-Path $runFile) {
    $old = Get-Content $runFile -Raw | ConvertFrom-Json
    $oldProc = if ($old.pid) { Get-Process -Id $old.pid -ErrorAction SilentlyContinue }
    $oldAlive = $oldProc -and $old.pid_started_utc -and
        ($oldProc.StartTime.ToUniversalTime().ToString('o') -eq $old.pid_started_utc)
    if ($old.state -eq 'running' -and $oldAlive) {
        throw "Run '$Name' is still running (PID $($old.pid)). Stop it or choose another name."
    }
}
if (-not (Test-Path $PromptFile)) { throw "Prompt file not found: $PromptFile" }

$codexArgs = @('exec', '-C', (Resolve-Path $WorkDir).Path, '-s', $Sandbox)
if ($Model)  { $codexArgs += @('-m', $Model) }
if ($Effort) { $codexArgs += @('-c', "model_reasoning_effort=$Effort") }
foreach ($d in $AddDir) { $codexArgs += @('--add-dir', $d) }
$out = Join-Path $LogDir "$Name.out.md"
$log = Join-Path $LogDir "$Name.log"
$codexArgs += @('-o', $out, "Read and follow the brief at $((Resolve-Path $PromptFile).Path)")
Remove-Item $out, $log -ErrorAction SilentlyContinue

$run = [ordered]@{
    name = $Name; tool = 'codex'; model = $Model; effort = $Effort; sandbox = $Sandbox
    workdir = $WorkDir; prompt_file = $PromptFile; args = $codexArgs
    log = $log; out = $out; pid = $null; pid_started_utc = $null; state = 'starting'; exit_code = $null
    require_pattern = $RequirePattern
    started_utc = (Get-Date).ToUniversalTime().ToString('o'); finished_utc = $null
    timeout_minutes = $TimeoutMinutes; session_id = $null
}
$run | ConvertTo-Json | Set-Content $runFile -Encoding UTF8

$runner = Join-Path $PSScriptRoot 'Invoke-WorkerRun.ps1'
$psArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$runner`"", '-RunFile', "`"$runFile`"")
$startArgs = @{ FilePath = 'powershell.exe'; ArgumentList = $psArgs; PassThru = $true }
if ($Visibility -eq 'log') { $startArgs.WindowStyle = 'Hidden' }
$p = Start-Process @startArgs

# PID plus process start time identify the runner, so a reused PID is never taken for it.
$run.pid = $p.Id; $run.pid_started_utc = $p.StartTime.ToUniversalTime().ToString('o'); $run.state = 'running'
$run | ConvertTo-Json | Set-Content $runFile -Encoding UTF8

# Start check: the run must produce output and must not wait on stdin.
Start-Sleep -Seconds $StartCheckSeconds
& (Join-Path $PSScriptRoot 'Get-WorkerStatus.ps1') -Name $Name
