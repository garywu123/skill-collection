<#
.SYNOPSIS
Waits until one registered CLI worker needs attention, then prints its row.

.DESCRIPTION
Polls Get-WorkerStatus.ps1 every -PollSeconds and returns when the run is in a
final state (done, failed, invalid, stopped) or needs the Lead's action
(stalled, overdue). A starting run is waited on until its start_deadline_utc;
past it without a runner PID it returns as failed (launch failed). Run it as a background command before ending a turn, so
the host wakes the session when it returns. It never stops a worker.

.EXAMPLE
.\Wait-Worker.ps1 -Name F32a-plan-review-1
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [ValidatePattern('^[A-Za-z0-9._-]+$')] [string] $Name,
    [int] $PollSeconds = 20
)

$status = Join-Path $PSScriptRoot 'Get-WorkerStatus.ps1'
while ($true) {
    $row = & $status -Name $Name
    if (-not $row) { "No run record for '$Name'."; exit 2 }
    if ($row.State -notin 'running', 'starting') { $row | Format-List; exit 0 }
    Start-Sleep -Seconds $PollSeconds
}
