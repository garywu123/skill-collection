<#
.SYNOPSIS
Runs the codex command of one run record; started by Start-Worker.ps1.

.DESCRIPTION
Runs `codex exec` through cmd.exe with stdin from NUL, so Codex never waits
for input. Output goes to the window and to the log. It owns the record after
the launch: under the run's named mutex it re-reads the record and, only if it
is still starting, carries -StartId and is not past start_deadline_utc,
records its own PID, the PID's start time and running. Otherwise (stopped,
replaced by a newer start, already a launch failure) or if that write fails,
it exits 1 without launching codex. At exit, again under the mutex, it writes
the exit code, the session id and the final state (done, invalid or failed).
#>
param(
    [Parameter(Mandatory)] [string] $RunFile,
    [Parameter(Mandatory)] [string] $StartId
)

function Enter-RunLock([string] $RunName) {
    # One named mutex per run name serializes every read-change-write of its record.
    $m = New-Object Threading.Mutex($false, "stage-team-run-$RunName")
    try { if (-not $m.WaitOne(30000)) { throw "The record of run '$RunName' stayed locked for 30 s." } }
    catch [Threading.AbandonedMutexException] { }  # its last holder died; the mutex is ours now
    $m
}

$runName = [IO.Path]::GetFileNameWithoutExtension($RunFile)
$host.UI.RawUI.WindowTitle = "stage-team: $runName"

$registered = $false
$lock = Enter-RunLock $runName
try {
    $run = Get-Content $RunFile -Raw -ErrorAction Stop | ConvertFrom-Json
    $expired = $run.start_deadline_utc -and
        [datetime]::Parse($run.start_deadline_utc).ToUniversalTime() -lt (Get-Date).ToUniversalTime()
    if ($run.state -eq 'starting' -and $run.start_id -eq $StartId -and -not $expired) {
        # PID plus process start time identify the runner, so a reused PID is never taken for it.
        $run.pid = $PID
        $run.pid_started_utc = (Get-Process -Id $PID).StartTime.ToUniversalTime().ToString('o')
        $run.state = 'running'
        $run | ConvertTo-Json | Set-Content $RunFile -Encoding UTF8 -ErrorAction Stop
        $registered = $true
    }
} catch {
    Write-Warning "Run '$runName' not registered: $($_.Exception.Message)"
} finally { $lock.ReleaseMutex() }
# An unregistered runner never launches codex: no untracked worker.
if (-not $registered) { exit 1 }

function ConvertTo-CmdArg([string] $a) {
    if ($a -match '[\s"&|<>^]') { '"' + ($a -replace '"', '\"') + '"' } else { $a }
}
$line = 'codex ' + (($run.args | ForEach-Object { ConvertTo-CmdArg $_ }) -join ' ') + ' < NUL 2>&1'
# A .cmd file keeps the quoting exact; passing the line to cmd.exe directly re-quotes it.
$cmdFile = [IO.Path]::ChangeExtension($run.log, '.cmd')
Set-Content -Path $cmdFile -Value "@echo off`r`n$line" -Encoding Default

cmd.exe /d /c "`"$cmdFile`"" | ForEach-Object {
    $_
    Add-Content -Path $run.log -Value $_ -Encoding UTF8
}
$code = $LASTEXITCODE

$lock = Enter-RunLock $runName
try {
    $run = Get-Content $RunFile -Raw | ConvertFrom-Json
    $sid = Select-String -Path $run.log -Pattern 'session id:\s*(\S+)' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($sid) { $run.session_id = $sid.Matches[0].Groups[1].Value }
    $hasOut = (Test-Path $run.out) -and ((Get-Item $run.out).Length -gt 0)
    $run.exit_code = $code
    if ($run.state -eq 'stopped') {
        # Stop-Worker.ps1 already closed this run; keep its state.
    } elseif ($code -ne 0 -or -not $hasOut) {
        $run.state = 'failed'
    } elseif ($run.require_pattern -and -not (Select-String -Path $run.out -Pattern $run.require_pattern -Quiet)) {
        # Exit 0 with an answer that lacks the required report shape is not a result.
        $run.state = 'invalid'
    } else {
        $run.state = 'done'
    }
    $run.finished_utc = (Get-Date).ToUniversalTime().ToString('o')
    $run | ConvertTo-Json | Set-Content $RunFile -Encoding UTF8
} finally { $lock.ReleaseMutex() }
