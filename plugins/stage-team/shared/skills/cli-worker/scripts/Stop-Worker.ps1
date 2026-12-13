<#
.SYNOPSIS
Stops one registered CLI worker and its whole process tree.

.DESCRIPTION
Reads $env:LOCALAPPDATA\cli-worker\runs\<Name>.json in three phases, so the
record's lock (RunRecord.ps1) is never held during process cleanup and a
runner finishing meanwhile can still record its result:
1. Under the lock: a run that already ended keeps its state, and a stop still
   in progress (its Stop-Worker process alive) is left to finish. A runner
   that never registered (no PID) is marked stopped, cleanup confirmed; it
   then sees stopped and never launches the CLI. A dead runner that had
   registered (a crash, or a stop interrupted after its kills) is marked
   stopped, cleanup unconfirmed: its processes can no longer be traced.
   Otherwise the run is marked stopping, with this script's PID and start
   time.
2. Without the lock: one process snapshot; only if the runner is in it with
   its recorded start time are its descendants collected (a real child
   starts after its parent, so a stale parent PID never adopts an older
   process) and stopped, deepest first, then the runner. Each target is
   opened, its start time checked through that handle, and killed through
   the same handle. The script waits up to 15 s for all of them to be gone.
   An error in this phase ends the stop as unconfirmed.
3. Under the lock, only if the record still carries the same start_id: the
   run is marked stopped, cleanup confirmed or unconfirmed. A runner that
   ended on its own between phases 1 and 2 counts as confirmed only if it
   recorded its result.

Process identity is the PID plus the start time compared to the microsecond,
the precision of CIM's CreationDate (the process handle gives the full tick);
a target whose identity cannot be read is skipped and left for the check.

-ClearHash <SHA256> is for after a manual check found no process of the run
left (cleanup unconfirmed, stop overdue, a lost runner, an unreadable or old
record): the caller first copies the record and its Get-FileHash into a
cleanup receipt; under the lock this deletes the record only if its hash is
still that one and, when readable, its runner is not alive. That frees the
name.

.EXAMPLE
.\Stop-Worker.ps1 -Name astra-review-r1
.\Stop-Worker.ps1 -Name astra-review-r1 -ClearHash 9F86D0...   # after a manual cleanup check
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [ValidatePattern('^[A-Za-z0-9._-]+$')] [string] $Name,
    [string] $ClearHash
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'RunRecord.ps1')

$runFile = Join-Path $RunRegistry "$Name.json"
if (-not (Test-Path $runFile)) { throw "No run record: $runFile" }

function Close-Run($Run, [string] $Cleanup) {
    $Run.state = 'stopped'
    Set-RunField $Run 'finished_utc' (Get-Date).ToUniversalTime().ToString('o')
    Set-RunField $Run 'cleanup' $Cleanup
    Write-RunRecord $Run $runFile
}

if ($ClearHash) {
    $lock = Enter-RunLock $runFile
    try {
        $hash = (Get-FileHash -LiteralPath $runFile -Algorithm SHA256).Hash
        if ($hash -ne $ClearHash) { throw "Run '$Name' changed since its receipt (hash $hash); nothing cleared." }
        $run = $null
        try { $run = Read-RunRecord $runFile } catch { }  # an unreadable record has no runner to check
        if ($run -and (Test-RunnerAlive $run)) { throw "Run '$Name' still has a live runner (PID $($run.pid)); stop it first." }
        Remove-Item -LiteralPath $runFile -Force
        "Run '$Name' cleared (hash $hash)."
    } finally { $lock.Dispose() }
    return
}

# Phase 1: decide under the lock.
$lock = Enter-RunLock $runFile
try {
    $run = Read-RunRecord $runFile
    if (-not $run) { throw "No run record: $runFile" }
    if ($run.state -eq 'stopping' -and (Test-StopperAlive $run)) {
        "Run '$Name': a stop is in progress (PID $($run.stop_pid)); wait for it."
        return
    }
    if (-not (Test-RunnerAlive $run)) {
        if ($run.state -in 'done', 'failed', 'invalid', 'stopped') {
            # The run already ended on its own; keep its final state.
            "Run '$Name' already $($run.state); nothing to stop."
            return
        }
        $cleanup = if (-not $run.pid) { 'confirmed' } else { 'unconfirmed' }
        Close-Run $run $cleanup
        "Run '$Name': runner not alive (or PID reused); nothing stopped; marked stopped, cleanup $cleanup."
        return
    }
    $startId = $run.start_id
    $runnerPid = [int]$run.pid
    $runnerStart = ConvertTo-UtcTime $run.pid_started_utc
    $run.state = 'stopping'
    Set-RunField $run 'stop_requested_utc' (Get-Date).ToUniversalTime().ToString('o')
    Set-RunField $run 'stop_pid' $PID
    Set-RunField $run 'stop_pid_started_utc' (Get-Process -Id $PID).StartTime.ToUniversalTime().ToString('o')
    Write-RunRecord $run $runFile
} finally { $lock.Dispose() }

# Phase 2: stop the tree without the lock, by recorded identity only.
function Get-UsTicks($Time) {
    # Start time truncated to the microsecond, the precision CIM's CreationDate has.
    $k = ([datetime]$Time).ToUniversalTime().Ticks
    $k - ($k % 10)
}
function Test-Target($t) {
    # Alive with the same PID and start time; an unreadable start time counts as alive.
    $p = Get-Process -Id $t.Id -ErrorAction SilentlyContinue
    if (-not $p) { return $false }
    try { (Get-UsTicks $p.StartTime) -eq $t.Created } catch { $true }
}
function Stop-Target($t) {
    # Open the process, check its start time through that handle, kill through the same
    # handle: a PID reused after the check is never the one killed.
    try {
        $p = Get-Process -Id $t.Id -ErrorAction Stop
        $null = $p.Handle
        if ((Get-UsTicks $p.StartTime) -eq $t.Created) { $p.Kill() }
    } catch { }  # gone already, or not ours to open: the wait below reports what is left
}
$targets = @(); $left = @(); $phase2Error = $null
try {
    $all = @(Get-CimInstance Win32_Process)
    # The root must be in this snapshot with its recorded start time, so a PID reused before
    # the snapshot is never taken for the runner, and neither are its children.
    $runnerUs = Get-UsTicks $runnerStart
    $root = @($all | Where-Object { [int]$_.ProcessId -eq $runnerPid -and $_.CreationDate -and
        (Get-UsTicks $_.CreationDate) -eq $runnerUs })
    if ($root.Count -gt 0) {
        $tree = @(); $frontier = @([pscustomobject]@{ Id = $runnerPid; Created = $runnerUs })
        while ($frontier.Count -gt 0) {
            $next = @()
            foreach ($f in $frontier) {
                foreach ($c in $all) {
                    # A real child starts after its parent, so a stale parent PID adopts no older process.
                    if ([int]$c.ParentProcessId -eq $f.Id -and [int]$c.ProcessId -ne $runnerPid -and $c.CreationDate -and
                        (Get-UsTicks $c.CreationDate) -ge $f.Created) {
                        $next += [pscustomobject]@{ Id = [int]$c.ProcessId; Name = $c.Name; Created = (Get-UsTicks $c.CreationDate) }
                    }
                }
            }
            $tree += $next
            $frontier = $next
        }
        # Deepest first, so no child outlives its parent and gets reparented.
        [array]::Reverse($tree)
        $targets = @($tree) + @([pscustomobject]@{ Id = $runnerPid; Name = 'runner'; Created = $runnerUs })
        foreach ($t in $targets) { Stop-Target $t }
    }
    $until = (Get-Date).AddSeconds(15)
    # @() keeps Count real: a single PSCustomObject has no Count in Windows PowerShell.
    $left = @($targets | Where-Object { Test-Target $_ })
    while ($left.Count -gt 0 -and (Get-Date) -lt $until) {
        Start-Sleep -Milliseconds 250
        $left = @($targets | Where-Object { Test-Target $_ })
    }
} catch {
    # Never leave the run stopping behind a live shell: an error ends this stop as unconfirmed.
    $phase2Error = $_.Exception.Message
    Write-Warning "Run '$Name': process cleanup failed: $phase2Error"
}

# Phase 3: record the stop for the same start only.
$lock = Enter-RunLock $runFile
try {
    $run = Read-RunRecord $runFile
    if ($run -and $run.start_id -eq $startId) {
        $cleanup = if ($phase2Error) { 'unconfirmed' }
        elseif ($targets.Count -eq 0) {
            # The runner ended on its own before phase 2: clean only if it recorded its result.
            if ($null -ne $run.exit_code) { 'confirmed' } else { 'unconfirmed' }
        } elseif ($left.Count -eq 0) { 'confirmed' } else { 'unconfirmed' }
        Close-Run $run $cleanup
    } else {
        $cleanup = 'unknown'
        Write-Warning "Run '$Name' now belongs to another start; its record is left unchanged."
    }
} finally { $lock.Dispose() }

$stopped = if ($targets.Count) { ($targets | ForEach-Object { "$($_.Id) $($_.Name)" }) -join ', ' }
    elseif ($phase2Error) { 'nothing (cleanup failed)' } else { 'nothing (runner already gone)' }
"Run '$Name' stopped: $stopped; cleanup $cleanup."
if ($left.Count -gt 0) { "Still alive after 15 s: " + (($left | ForEach-Object { "$($_.Id) $($_.Name)" }) -join ', ') }
