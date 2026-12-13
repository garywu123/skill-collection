<#
.SYNOPSIS
Lists registered CLI workers and their real state.

.DESCRIPTION
Reads $env:LOCALAPPDATA\cli-worker\runs\*.json, each under its lock
(RunRecord.ps1), so it never sees a record in the middle of a write. A record
that exists but cannot be read is reported unreadable, never skipped; one whose
lock stays busy for 10 s is reported busy (its state is not known yet). A run
marked starting stays starting until its start_deadline_utc; past it, with no
runner PID recorded, it is failed (Reason: launch failed). For a run marked
running it checks the process (PID and start time) and the log:
- failed: the runner is gone without a final state (Reason says so).
- stalled: no log after 2 minutes, or the log's last line is Codex's stdin
  prompt and nothing followed it for 60 seconds. Codex always prints that
  prompt once at start, so its mere presence is not a stall.
- overdue: past the run's timeout.
- running: otherwise. A quiet log is not a stall: a high-effort reviewer can
  reason for many minutes without output; LogIdleS shows how long.
Final states: done, failed, invalid (exit 0 but the answer lacks the required
pattern), stopped (Stop-Worker.ps1; Cleanup says whether every process of the
run is confirmed gone, Result what the runner recorded if it finished first).
stopping means a stop is in progress; with Reason 'stop interrupted' its
Stop-Worker.ps1 process is gone, with 'stop overdue' it is still alive after
2 minutes. Stalled, overdue, invalid, a stopping row with a Reason,
unreadable and an unconfirmed cleanup need the caller's action. Logs are read
with shared access, so a worker writing its log never makes this script fail.
Minutes is the run's length: finished_utc minus started_utc for a run that
recorded its end, else its age so far.
Usage shows the token usage the runner recorded at the end of the run
(`total 412k (session), context 188k, peak 203k`); UsageTotal, UsageContext
(the last model call's context) and UsagePeak (the largest call's) hold the
numbers. UsageScope says what the total covers: session (agy and codex count
the whole conversation, earlier resumed runs included) or run (claude).

.EXAMPLE
.\Get-WorkerStatus.ps1            # every run
.\Get-WorkerStatus.ps1 -Name astra-review-r1
#>
[CmdletBinding()]
param([string] $Name = '*')

. (Join-Path $PSScriptRoot 'RunRecord.ps1')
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

function Format-Tokens($Count) {
    if ($null -eq $Count) { 'n/a' }
    elseif ($Count -ge 1000000) { '{0:0.0}M' -f ($Count / 1000000) }
    elseif ($Count -ge 1000) { '{0:0}k' -f ($Count / 1000) }
    else { "$Count" }
}

Get-ChildItem (Join-Path $RunRegistry "$Name.json") -ErrorAction SilentlyContinue | ForEach-Object {
    $file = $_
    $run = $null
    try {
        $lock = Enter-RunLock $file.FullName 10
        try { $run = Read-RunRecord $file.FullName } finally { $lock.Dispose() }
    } catch {
        $busy = $_.Exception -is [TimeoutException]
        [pscustomobject]@{ Name = $file.BaseName; State = $(if ($busy) { 'busy' } else { 'unreadable' }); Reason = $_.Exception.Message }
        return
    }
    if (-not $run) { return }  # removed since the listing
    $state = $run.state
    $logAge = $null
    if (Test-Path $run.log) {
        $logAge = [int]($now - (Get-Item $run.log).LastWriteTimeUtc).TotalSeconds
    }
    $started = ConvertTo-UtcTime $run.started_utc
    $finished = ConvertTo-UtcTime $run.finished_utc
    # Age drives the live checks below; Minutes shows a finished run's own length.
    $age = if ($started) { [int]($now - $started).TotalMinutes }
    $minutes = if ($started -and $finished) { [int]($finished - $started).TotalMinutes } else { $age }
    $reason = $null
    if ($state -eq 'starting') {
        $deadline = ConvertTo-UtcTime $run.start_deadline_utc
        if (-not $deadline) { $deadline = $started }
        if ($now -gt $deadline) { $state = 'failed'; $reason = 'launch failed: no runner PID by start_deadline_utc' }
    }
    if ($state -eq 'stopping') {
        $asked = ConvertTo-UtcTime $run.stop_requested_utc
        if (-not (Test-StopperAlive $run)) { $reason = 'stop interrupted' }
        # A stop takes well under 2 minutes; past that its process is wedged, not working.
        elseif (-not $asked -or ($now - $asked).TotalMinutes -gt 2) { $reason = 'stop overdue' }
    }
    if ($state -eq 'running') {
        $alive = Test-RunnerAlive $run
        $tail = if ($null -ne $logAge) { Read-SharedText $run.log 4096 }
        $lastLine = if ($tail) { ($tail -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 1) }
        $waitsOnStdin = $lastLine -and $lastLine -match 'Reading additional input from stdin' -and $logAge -gt 60
        if (-not $alive) { $state = 'failed'; $reason = 'runner gone without a final state' }
        elseif ($null -eq $logAge -and $age -ge 2) { $state = 'stalled' }
        elseif ($waitsOnStdin) { $state = 'stalled' }
        elseif ($age -gt $run.timeout_minutes) { $state = 'overdue' }
    }
    $usage = $run.usage
    $hasUsage = $usage -and ($null -ne $usage.total -or $null -ne $usage.context)
    $scope = if ($run.tool -eq 'claude') { 'run' } elseif ($run.tool) { 'session' }
    # Records from before context_last kept only context, which means the same.
    $last = if ($hasUsage) { if ($null -ne $usage.context_last) { $usage.context_last } else { $usage.context } }
    $peak = if ($hasUsage) { $usage.context_peak }
    [pscustomobject]@{
        Name     = $run.name
        State    = $state
        Reason   = $reason
        Result   = $run.result
        Cleanup  = $run.cleanup
        Pid      = $run.pid
        Minutes  = $minutes
        LogIdleS = $logAge
        OutBytes = if (Test-Path $run.out) { (Get-Item $run.out).Length } else { 0 }
        Session  = $run.session_id
        Usage    = if ($hasUsage) { "total $(Format-Tokens $usage.total) ($scope), context $(Format-Tokens $last), peak $(Format-Tokens $peak)" } else { $null }
        UsageScope   = if ($hasUsage) { $scope } else { $null }
        UsageTotal   = if ($hasUsage) { $usage.total } else { $null }
        UsageContext = $last
        UsagePeak    = $peak
        Log      = $run.log
    }
}
