<#
.SYNOPSIS
Deletes the logs of finished runs whose names match a pattern; keeps answers and records.

.DESCRIPTION
For each run record whose name matches -Name (a wildcard, for example 'F34b-*')
and whose log is in -LogDir (the run registry is shared by every project, so
another project's runs of a similar name are skipped), under the record's lock
(a record that stays locked is listed as kept, busy): when the run is final and no runner is alive, it deletes
the run's log and the .cmd (and an agy run's settings file) beside it. A done run qualifies; a failed, invalid or
stopped run only with -IncludeFailed (its log is the evidence of what went wrong),
and a stopped run only with cleanup confirmed. The answer (.out.md) and the run
record stay, so the answer can still be read and the run resumed (-ResumeFrom
reads the record, not the log). Every other matching run is left and listed.
Prints one line per matching run: cleared, kept (with the reason) or absent.

.EXAMPLE
Clear-WorkerLogs.ps1 -Name 'F34b-*' -LogDir .stage-team\logs
Clear-WorkerLogs.ps1 -Name 'F34b-*' -LogDir .stage-team\logs -IncludeFailed -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)] [ValidateNotNullOrEmpty()] [string] $Name,
    # Only runs whose log is in this folder: the registry is shared by every project.
    [Parameter(Mandatory)] [string] $LogDir,
    [switch] $IncludeFailed
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'RunRecord.ps1')

if ($Name.Trim('*?') -eq '') { throw "-Name '$Name' matches every run; name the item, for example 'F34b-*'." }
$dir = (Resolve-Path -LiteralPath $LogDir).Path.TrimEnd('\')

$files = @(Get-ChildItem $RunRegistry -Filter *.json -ErrorAction SilentlyContinue |
    Where-Object { $_.BaseName -like $Name })
if (-not $files.Count) { "No run matches '$Name'."; return }

$cleared = 0; $kept = 0
foreach ($f in $files) {
    try { $lock = Enter-RunLock $f.FullName } catch { "kept     $($f.BaseName): busy ($($_.Exception.Message))"; $kept++; continue }
    try {
        $run = $null
        try { $run = Read-RunRecord $f.FullName } catch { "kept     $($f.BaseName): record unreadable ($($_.Exception.Message))"; $kept++; continue }
        if (-not $run) { continue }
        # A relative log path (older records) has no known folder: never guess its owner.
        if (-not $run.log -or -not [IO.Path]::IsPathRooted($run.log)) { "kept     $($run.name): log path '$($run.log)' is not absolute"; $kept++; continue }
        # Another project's run of the same name pattern: not listed, not touched.
        if ([IO.Path]::GetDirectoryName($run.log).TrimEnd('\') -ne $dir) { continue }
        $reason = if (Test-RunnerAlive $run) { 'runner alive' }
            elseif ($run.state -eq 'done') { $null }
            elseif ($run.state -in 'invalid', 'failed') { if ($IncludeFailed) { $null } else { "$($run.state); pass -IncludeFailed once it is no longer needed" } }
            elseif ($run.state -eq 'stopped') {
                if ($run.cleanup -ne 'confirmed') { "stopped, cleanup $($run.cleanup)" }
                elseif ($IncludeFailed) { $null } else { 'stopped; pass -IncludeFailed once it is no longer needed' }
            }
            else { "state $($run.state)" }
        if ($reason) { "kept     $($run.name): $reason"; $kept++; continue }

        $targets = @($run.log, [IO.Path]::ChangeExtension($run.log, '.cmd'), [IO.Path]::ChangeExtension($run.log, '.agy-settings.json')) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }
        if (-not $targets) { "absent   $($run.name)"; continue }
        if ($PSCmdlet.ShouldProcess(($targets -join ', '), 'Delete')) {
            $targets | ForEach-Object { Remove-Item -LiteralPath $_ -Force }
            "cleared  $($run.name)"; $cleared++
        }
    } finally { $lock.Dispose() }
}
"Cleared $cleared, kept $kept."
