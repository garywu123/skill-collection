<#
.SYNOPSIS
Stops one registered CLI worker and its whole process tree.

.DESCRIPTION
Reads $env:LOCALAPPDATA\stage-team\runs\<Name>.json. The runner is stopped
only when its PID still has the recorded start time, so a reused PID is never
touched. Every descendant (cmd.exe, codex.exe and their children) is stopped
first, deepest first, then the runner. The record is marked stopped. The whole
read-stop-write holds the run's named mutex, which the runner also holds while
it registers, so a runner still starting either is stopped here or sees
stopped and never launches codex.

.EXAMPLE
.\Stop-Worker.ps1 -Name astra-review-r1
#>
[CmdletBinding()]
param([Parameter(Mandatory)] [ValidatePattern('^[A-Za-z0-9._-]+$')] [string] $Name)

$ErrorActionPreference = 'Stop'

function Enter-RunLock([string] $RunName) {
    # One named mutex per run name serializes every read-change-write of its record.
    $m = New-Object Threading.Mutex($false, "stage-team-run-$RunName")
    try { if (-not $m.WaitOne(30000)) { throw "The record of run '$RunName' stayed locked for 30 s." } }
    catch [Threading.AbandonedMutexException] { }  # its last holder died; the mutex is ours now
    $m
}

$runFile = Join-Path $env:LOCALAPPDATA "stage-team\runs\$Name.json"
if (-not (Test-Path $runFile)) { throw "No run record: $runFile" }

$lock = Enter-RunLock $Name
try {
    $run = Get-Content $runFile -Raw | ConvertFrom-Json

    $proc = if ($run.pid) { Get-Process -Id $run.pid -ErrorAction SilentlyContinue }
    $owned = $proc -and $run.pid_started_utc -and
        ($proc.StartTime.ToUniversalTime().ToString('o') -eq $run.pid_started_utc)

    $stopped = @()
    if ($owned) {
        # Collect descendants breadth-first from one process snapshot.
        $all = Get-CimInstance Win32_Process
        $tree = @(); $frontier = @([int]$run.pid)
        while ($frontier.Count -gt 0) {
            $children = @($all | Where-Object { $frontier -contains [int]$_.ParentProcessId -and $_.ProcessId -ne $run.pid })
            $tree += $children
            $frontier = @($children | ForEach-Object { [int]$_.ProcessId })
        }
        # Deepest first, so no child outlives its parent and gets reparented.
        [array]::Reverse($tree)
        foreach ($c in $tree) {
            Stop-Process -Id $c.ProcessId -Force -ErrorAction SilentlyContinue
            $stopped += "$($c.ProcessId) $($c.Name)"
        }
        Stop-Process -Id $run.pid -Force -ErrorAction SilentlyContinue
        $stopped += "$($run.pid) runner"
    }

    if ($stopped.Count -eq 0 -and $run.state -in 'done', 'failed', 'invalid', 'stopped') {
        # The run already ended on its own; keep its final state.
        "Run '$Name' already $($run.state); nothing to stop."
        return
    }
    $run.state = 'stopped'
    $run.finished_utc = (Get-Date).ToUniversalTime().ToString('o')
    $run | ConvertTo-Json | Set-Content $runFile -Encoding UTF8
} finally { $lock.ReleaseMutex() }

if ($stopped.Count -eq 0) { "Run '$Name': runner not alive (or PID reused); nothing stopped; marked stopped." }
else { "Run '$Name' stopped: " + ($stopped -join ', ') }
