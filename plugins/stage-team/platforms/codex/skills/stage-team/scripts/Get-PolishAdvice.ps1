param([Parameter(Mandatory)] [string] $RequestPath)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object Text.UTF8Encoding($false)
$request = Get-Content -LiteralPath $RequestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$scripts = Join-Path $PSScriptRoot '..\..\cli-worker\scripts'
$params = @{
    Name = $request.name
    WorkDir = (Get-Location -PSProvider FileSystem).Path
    PromptFile = $request.brief
    AddDir = @(Split-Path $request.brief -Parent)
    Provider = 'agy'
    Model = $request.advisor.model
    Sandbox = 'read-only'
    Visibility = 'log'
    LogDir = $request.logDir
    TimeoutMinutes = $request.timeoutMinutes
    StartCheckSeconds = 0
}
if ($request.advisor.effort) { $params.Effort = $request.advisor.effort }

$startFailure = $null
try { & (Join-Path $scripts 'Start-Worker.ps1') @params | Out-Null }
catch { $startFailure = $_.Exception.Message }

$status = Join-Path $scripts 'Get-WorkerStatus.ps1'
$row = & $status -Name $request.name | Select-Object -First 1
if ($row.State -in 'starting', 'running', 'busy', 'stopping') {
    $row = & (Join-Path $scripts 'Wait-Worker.ps1') -Name $request.name -PollSeconds 2 | Select-Object -First 1
}
if ($row.State -in 'stalled', 'overdue' -or ($row.State -eq 'failed' -and $row.Reason -ne 'runner gone')) {
    & (Join-Path $scripts 'Stop-Worker.ps1') -Name $request.name | Out-Null
    $row = & $status -Name $request.name | Select-Object -First 1
}

$state = if ($row) { $row.State } else { 'failed' }
$pending = $null
if (-not $row -and -not $startFailure) { $pending = "$($request.name): worker record is missing" }
if ($row -and ($row.State -in 'starting', 'running', 'busy', 'stopping', 'unreadable', 'stalled', 'overdue' -or
        $row.Reason -eq 'runner gone' -or ($row.State -eq 'stopped' -and $row.Cleanup -ne 'confirmed'))) {
    $pending = "$($request.name): $($row.State) $($row.Reason) $($row.Cleanup)".Trim()
}
if ($row.State -eq 'stopped' -and $row.Cleanup -eq 'confirmed' -and $row.Result -eq 'done') { $state = 'done' }
@{
    name = $request.name
    state = $state
    cleanup_pending = $pending
    reason = $startFailure
    answer = Join-Path $request.logDir "$($request.name).out.md"
} | ConvertTo-Json -Compress
