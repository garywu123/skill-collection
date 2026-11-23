<#
.SYNOPSIS
Lists registered CLI workers and their real state.

.DESCRIPTION
Reads $env:LOCALAPPDATA\stage-team\runs\*.json. A run marked starting stays
starting until its start_deadline_utc; past it, with no runner PID recorded,
it is failed (Reason: launch failed). For a run marked running it checks the
process (PID and start time) and the log:
- failed: the runner is gone without a final state (Reason says so).
- stalled: no log after 2 minutes, or the log's last line is Codex's stdin
  prompt and nothing followed it for 60 seconds. Codex always prints that
  prompt once at start, so its mere presence is not a stall.
- overdue: past the run's timeout.
- running: otherwise. A quiet log is not a stall: a high-effort reviewer can
  reason for many minutes without output; LogIdleS shows how long.
Final states: done, failed, invalid (exit 0 but the answer lacks the required
pattern), stopped (Stop-Worker.ps1). Stalled, overdue and invalid runs need the
Lead's action. Logs are read with shared access, so a worker writing its log
never makes this script fail.

.EXAMPLE
.\Get-WorkerStatus.ps1            # every run
.\Get-WorkerStatus.ps1 -Name astra-review-r1
#>
[CmdletBinding()]
param([string] $Name = '*')

$registry = Join-Path $env:LOCALAPPDATA 'stage-team\runs'
$now = (Get-Date).ToUniversalTime()

function Read-SharedText([string] $Path, [int] $TailBytes = 0) {
    # Opens with ReadWrite sharing so a file another process is writing can be read.
    try {
        $fs = [IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
        try {
            if ($TailBytes -gt 0 -and $fs.Length -gt $TailBytes) { $fs.Seek(-$TailBytes, 'End') | Out-Null }
            (New-Object IO.StreamReader($fs)).ReadToEnd()
        } finally { $fs.Dispose() }
    } catch { $null }
}

Get-ChildItem (Join-Path $registry "$Name.json") -ErrorAction SilentlyContinue | ForEach-Object {
    $json = Read-SharedText $_.FullName
    if (-not $json) { return }
    $run = $json | ConvertFrom-Json
    $state = $run.state
    $logAge = $null
    if (Test-Path $run.log) {
        $logAge = [int]($now - (Get-Item $run.log).LastWriteTimeUtc).TotalSeconds
    }
    $started = [datetime]::Parse($run.started_utc).ToUniversalTime()
    $minutes = [int]($now - $started).TotalMinutes
    $reason = $null
    if ($state -eq 'starting') {
        $deadline = if ($run.start_deadline_utc) { [datetime]::Parse($run.start_deadline_utc).ToUniversalTime() } else { $started }
        if ($now -gt $deadline) { $state = 'failed'; $reason = 'launch failed: no runner PID by start_deadline_utc' }
    }
    if ($state -eq 'running') {
        $proc = if ($run.pid) { Get-Process -Id $run.pid -ErrorAction SilentlyContinue }
        # Same PID with another start time is a reused PID: the runner is gone.
        $alive = $proc -and $run.pid_started_utc -and
            ($proc.StartTime.ToUniversalTime().ToString('o') -eq $run.pid_started_utc)
        $tail = if ($null -ne $logAge) { Read-SharedText $run.log 4096 }
        $lastLine = if ($tail) { ($tail -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 1) }
        $waitsOnStdin = $lastLine -and $lastLine -match 'Reading additional input from stdin' -and $logAge -gt 60
        if (-not $alive) { $state = 'failed'; $reason = 'runner gone without a final state' }
        elseif ($null -eq $logAge -and $minutes -ge 2) { $state = 'stalled' }
        elseif ($waitsOnStdin) { $state = 'stalled' }
        elseif ($minutes -gt $run.timeout_minutes) { $state = 'overdue' }
    }
    [pscustomobject]@{
        Name     = $run.name
        State    = $state
        Reason   = $reason
        Pid      = $run.pid
        Minutes  = $minutes
        LogIdleS = $logAge
        OutBytes = if (Test-Path $run.out) { (Get-Item $run.out).Length } else { 0 }
        Session  = $run.session_id
        Log      = $run.log
    }
}
