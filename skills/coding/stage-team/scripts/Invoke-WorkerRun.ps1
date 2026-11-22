<#
.SYNOPSIS
Runs the codex command of one run record; started by Start-Worker.ps1.

.DESCRIPTION
Runs `codex exec` through cmd.exe with stdin from NUL, so Codex never waits
for input. Output goes to the window and to the log. At exit it writes the
exit code, the session id and the final state (done or failed) into the record.
#>
param([Parameter(Mandatory)] [string] $RunFile)

$run = Get-Content $RunFile -Raw | ConvertFrom-Json
$host.UI.RawUI.WindowTitle = "stage-team: $($run.name)"

function ConvertTo-CmdArg([string] $a) {
    if ($a -match '[\s"&|<>^]') { '"' + ($a -replace '"', '\"') + '"' } else { $a }
}
$line = 'codex ' + (($run.args | ForEach-Object { ConvertTo-CmdArg $_ }) -join ' ') + ' < NUL 2>&1'
# A .cmd file keeps the quoting exact; passing the line to cmd.exe directly re-quotes it.
$cmdFile = [IO.Path]::ChangeExtension($run.log, '.cmd')
Set-Content -Path $cmdFile -Value "@echo off`r`n$line" -Encoding Default

cmd.exe /d /c "`"$cmdFile`"" | ForEach-Object {
    $_
    Add-Content -Path $run.log -Value $_ -Encoding UTF8
}
$code = $LASTEXITCODE

$run = Get-Content $RunFile -Raw | ConvertFrom-Json
$sid = Select-String -Path $run.log -Pattern 'session id:\s*(\S+)' -ErrorAction SilentlyContinue | Select-Object -First 1
if ($sid) { $run.session_id = $sid.Matches[0].Groups[1].Value }
$hasOut = (Test-Path $run.out) -and ((Get-Item $run.out).Length -gt 0)
$run.exit_code = $code
$run.state = if ($code -eq 0 -and $hasOut) { 'done' } else { 'failed' }
$run.finished_utc = (Get-Date).ToUniversalTime().ToString('o')
$run | ConvertTo-Json | Set-Content $RunFile -Encoding UTF8
