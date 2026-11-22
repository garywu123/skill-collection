<#
.SYNOPSIS
Lists registered CLI workers and their real state.

.DESCRIPTION
Reads $env:LOCALAPPDATA\stage-team\runs\*.json. For a run marked running it
checks the process (PID and start time) and the log: a dead process is failed;
a log that waits on stdin, or has not grown for -StallMinutes, is stalled; a
run past its timeout is overdue. Final states: done, failed, invalid (exit 0
but the answer lacks the required pattern), stopped (Stop-Worker.ps1). Stalled,
overdue and invalid runs need the Lead's action.

.EXAMPLE
.\Get-WorkerStatus.ps1            # every run
.\Get-WorkerStatus.ps1 -Name astra-review-r1
#>
[CmdletBinding()]
param([string] $Name = '*', [int] $StallMinutes = 5)

$registry = Join-Path $env:LOCALAPPDATA 'stage-team\runs'
$now = (Get-Date).ToUniversalTime()
Get-ChildItem (Join-Path $registry "$Name.json") -ErrorAction SilentlyContinue | ForEach-Object {
    $run = Get-Content $_.FullName -Raw | ConvertFrom-Json
    $state = $run.state
    $logAge = $null
    if (Test-Path $run.log) {
        $logAge = [int]($now - (Get-Item $run.log).LastWriteTimeUtc).TotalSeconds
    }
    $started = [datetime]::Parse($run.started_utc).ToUniversalTime()
    $minutes = [int]($now - $started).TotalMinutes
    if ($state -eq 'running') {
        $proc = if ($run.pid) { Get-Process -Id $run.pid -ErrorAction SilentlyContinue }
        # Same PID with another start time is a reused PID: the runner is gone.
        $alive = $proc -and $run.pid_started_utc -and
            ($proc.StartTime.ToUniversalTime().ToString('o') -eq $run.pid_started_utc)
        $waitsOnStdin = (Test-Path $run.log) -and (Select-String -Path $run.log -SimpleMatch 'Reading additional input from stdin' -Quiet) -and $logAge -gt 30
        if (-not $alive) { $state = 'failed' }
        elseif ($waitsOnStdin) { $state = 'stalled' }
        elseif ($null -eq $logAge -and $minutes -ge 1) { $state = 'stalled' }
        elseif ($logAge -gt $StallMinutes * 60) { $state = 'stalled' }
        elseif ($minutes -gt $run.timeout_minutes) { $state = 'overdue' }
    }
    [pscustomobject]@{
        Name     = $run.name
        State    = $state
        Pid      = $run.pid
        Minutes  = $minutes
        LogIdleS = $logAge
        OutBytes = if (Test-Path $run.out) { (Get-Item $run.out).Length } else { 0 }
        Session  = $run.session_id
        Log      = $run.log
    }
}
