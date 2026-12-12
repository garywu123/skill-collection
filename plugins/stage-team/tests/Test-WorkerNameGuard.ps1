<#
.SYNOPSIS
Checks that cli-worker's Start-Worker.ps1 refuses a run name whose final record names another folder.

.DESCRIPTION
Runs against a temporary run registry (LOCALAPPDATA is redirected for this
process only), so no real record is touched and no worker is launched.
Exits 0 when every check passes.
#>
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$start = Join-Path $repo 'skills\coding\cli-worker\scripts\Start-Worker.ps1'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("worker-name-guard-" + [guid]::NewGuid().ToString('N'))
$a = New-Item -ItemType Directory (Join-Path $tmp 'checkout-a')
$b = New-Item -ItemType Directory (Join-Path $tmp 'checkout-b')
$runs = New-Item -ItemType Directory (Join-Path $tmp 'local\cli-worker\runs')
$prompt = Join-Path $tmp 'brief.md'
Set-Content -LiteralPath $prompt -Value 'probe' -Encoding UTF8
$saved = $env:LOCALAPPDATA
$failures = 0
try {
    $env:LOCALAPPDATA = Join-Path $tmp 'local'
    $record = [ordered]@{ name = 't-1'; tool = 'codex'; state = 'done'; workdir = $a.FullName; start_id = 'x' }
    $recordFile = Join-Path $runs.FullName 't-1.json'
    [IO.File]::WriteAllText($recordFile, ($record | ConvertTo-Json))
    $before = (Get-FileHash $recordFile).Hash
    $message = $null
    try {
        & $start -Name t-1 -WorkDir $b.FullName -PromptFile $prompt -LogDir (Join-Path $tmp 'logs') -StartCheckSeconds 0 | Out-Null
    } catch { $message = $_.Exception.Message }
    $checks = @(
        @('refuses the start', [bool]$message),
        @('names the recorded folder', ($message -and $message.Contains($a.FullName))),
        @('names the requested folder', ($message -and $message.Contains($b.FullName))),
        @('keeps the record', ((Get-FileHash $recordFile).Hash -eq $before)),
        @('launches nothing', -not (Test-Path (Join-Path $tmp 'logs\t-1.log')))
    )
    foreach ($c in $checks) {
        if ($c[1]) { "ok   $($c[0])" } else { "FAIL $($c[0])"; $failures++ }
    }
    if ($message) { "     message: $message" }
} finally {
    $env:LOCALAPPDATA = $saved
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
exit $failures
