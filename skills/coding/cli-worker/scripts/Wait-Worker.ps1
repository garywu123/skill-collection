<#
.SYNOPSIS
Waits until one registered CLI worker needs attention, then prints its row.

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

.EXAMPLE
.\Wait-Worker.ps1 -Name design-consult-1
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [ValidatePattern('^[A-Za-z0-9._-]+$')] [string] $Name,
    [int] $PollSeconds = 20,
    [int] $BusyMinutes = 5
)

$status = Join-Path $PSScriptRoot 'Get-WorkerStatus.ps1'
$busySince = $null
while ($true) {
    $row = & $status -Name $Name
    if (-not $row) { "No run record for '$Name'."; exit 2 }
    if ($row.State -eq 'busy') {
        if (-not $busySince) { $busySince = Get-Date }
        $waiting = ((Get-Date) - $busySince).TotalMinutes -lt $BusyMinutes
    } else {
        $busySince = $null
        $waiting = $row.State -in 'running', 'starting' -or ($row.State -eq 'stopping' -and -not $row.Reason)
    }
    if (-not $waiting) { $row | Format-List; exit 0 }
    Start-Sleep -Seconds $PollSeconds
}
