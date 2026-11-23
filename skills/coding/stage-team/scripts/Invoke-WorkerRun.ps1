<#
.SYNOPSIS
Runs the codex command of one run record; started by Start-Worker.ps1.

.DESCRIPTION
Runs `codex exec` through cmd.exe with stdin from NUL, so Codex never waits
for input. Output goes to the window and to the log. It owns the record after
the launch: before codex starts it records its own PID, the PID's start time
and running; at exit it writes the exit code, the session id and the final
state (done, invalid or failed). A record that is no longer starting
(stopped) or is past start_deadline_utc (already a launch failure) is left alone.
#>
param([Parameter(Mandatory)] [string] $RunFile)

$run = Get-Content $RunFile -Raw | ConvertFrom-Json
$host.UI.RawUI.WindowTitle = "stage-team: $($run.name)"
if ($run.state -ne 'starting' -or ($run.start_deadline_utc -and
        [datetime]::Parse($run.start_deadline_utc).ToUniversalTime() -lt (Get-Date).ToUniversalTime())) {
    exit 1
}
# PID plus process start time identify the runner, so a reused PID is never taken for it.
$run.pid = $PID
$run.pid_started_utc = (Get-Process -Id $PID).StartTime.ToUniversalTime().ToString('o')
$run.state = 'running'
$run | ConvertTo-Json | Set-Content $RunFile -Encoding UTF8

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
if ($run.state -eq 'stopped') {
    # Stop-Worker.ps1 already closed this run; keep its state.
} elseif ($code -ne 0 -or -not $hasOut) {
    $run.state = 'failed'
} elseif ($run.require_pattern -and -not (Select-String -Path $run.out -Pattern $run.require_pattern -Quiet)) {
    # Exit 0 with an answer that lacks the required report shape is not a result.
    $run.state = 'invalid'
} else {
    $run.state = 'done'
}
$run.finished_utc = (Get-Date).ToUniversalTime().ToString('o')
$run | ConvertTo-Json | Set-Content $RunFile -Encoding UTF8
