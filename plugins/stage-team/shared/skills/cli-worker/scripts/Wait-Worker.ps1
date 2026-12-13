<#
.SYNOPSIS
Waits until one registered CLI worker needs attention, then returns its row.

.DESCRIPTION
Polls Get-WorkerStatus.ps1 every -PollSeconds and returns when the run is in a
final state (done, failed, invalid, stopped) or needs the caller's action
(stalled, overdue, an interrupted stop, unreadable). It keeps waiting on a
starting run until its start_deadline_utc (past it without a runner PID it
returns as failed, launch failed), on a stop in progress (until it is
interrupted or overdue after 2 minutes), and on a busy record
for up to -BusyMinutes in a row; a record still busy then is returned as busy,
which settles nothing about the run. Exit 2 only when no record exists; an
unreadable record returns its row. Run it as a background command before
ending a turn, so the host wakes the session when it returns. It never stops a
worker.

The row is the Get-WorkerStatus.ps1 object itself (pipe it, for example to
Select-Object Name,State), with WaitExpired added. -MaxWaitSeconds (default 0,
no limit) ends the wait after that many seconds with exit 0 and the run's real
current state (starting, running, busy or stopping stay as they are) and
WaitExpired true; call it again to keep waiting. Never pass it where ending the
command kills the worker (a host that ties the worker to the command).

.EXAMPLE
.\Wait-Worker.ps1 -Name design-consult-1
.\Wait-Worker.ps1 -Name design-consult-1 -MaxWaitSeconds 480 | Select-Object Name,State,WaitExpired
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [ValidatePattern('^[A-Za-z0-9._-]+$')] [string] $Name,
    [int] $PollSeconds = 20,
    [int] $BusyMinutes = 5,
    [ValidateRange(0, [int]::MaxValue)] [int] $MaxWaitSeconds = 0
)

$status = Join-Path $PSScriptRoot 'Get-WorkerStatus.ps1'
$busySince = $null
$deadline = if ($MaxWaitSeconds -gt 0) { (Get-Date).AddSeconds($MaxWaitSeconds) }
while ($true) {
    $row = & $status -Name $Name | Select-Object -First 1
    if (-not $row) { "No run record for '$Name'."; exit 2 }
    if ($row.State -eq 'busy') {
        if (-not $busySince) { $busySince = Get-Date }
        $waiting = ((Get-Date) - $busySince).TotalMinutes -lt $BusyMinutes
    } else {
        $busySince = $null
        $waiting = $row.State -in 'running', 'starting' -or ($row.State -eq 'stopping' -and -not $row.Reason)
    }
    $expired = $waiting -and $deadline -and (Get-Date) -ge $deadline
    if (-not $waiting -or $expired) {
        $row | Add-Member -NotePropertyName WaitExpired -NotePropertyValue ([bool]$expired) -Force
        $row
        exit 0
    }
    $sleep = $PollSeconds
    if ($deadline) { $sleep = [math]::Max(1, [math]::Min($PollSeconds, [int][math]::Ceiling(($deadline - (Get-Date)).TotalSeconds))) }
    Start-Sleep -Seconds $sleep
}
