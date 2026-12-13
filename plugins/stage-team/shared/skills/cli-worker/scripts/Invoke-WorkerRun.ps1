<#
.SYNOPSIS
Runs the CLI command of one run record; started by Start-Worker.ps1.

.DESCRIPTION
Runs the record's CLI (its command, else its tool, and args) through cmd.exe
with stdin from NUL, so the CLI never waits for input. Output goes to the window
and to the log. A record with answer_from agy-stream-json or claude-stream-json gets its answer from
the log's final result event: a successful result's text is written to the -o
file; any error or other status leaves -o empty (failed). It writes the record only
while the record carries its -StartId. Under the record's lock it re-reads the
record and, only if it is still starting, carries -StartId and is not past
start_deadline_utc, records its own PID, the PID's start time and running.
Otherwise (stopped, replaced by a newer start, already a launch failure) or if
that write fails, it exits 1 without launching the CLI. At exit, under the lock
again and only if the record still carries -StartId, it writes the exit code,
the session id, its token usage (Get-RunUsage; nulls where the log has none,
never a reason to change the result) and its result (done, invalid or failed); the result becomes
the state unless Stop-Worker.ps1 has marked the run stopping or stopped, whose
state it keeps. It waits up to 5 minutes for that lock, since holders keep it
only for one read-change-write.
#>
param(
    [Parameter(Mandatory)] [string] $RunFile,
    [Parameter(Mandatory)] [string] $StartId
)

. (Join-Path $PSScriptRoot 'RunRecord.ps1')

$runName = [IO.Path]::GetFileNameWithoutExtension($RunFile)
$host.UI.RawUI.WindowTitle = "cli-worker: $runName"

$registered = $false
try {
    $lock = Enter-RunLock $RunFile
    try {
        $run = Read-RunRecord $RunFile
        $deadline = if ($run) { ConvertTo-UtcTime $run.start_deadline_utc }
        $expired = $deadline -and $deadline -lt (Get-Date).ToUniversalTime()
        if ($run -and $run.state -eq 'starting' -and $run.start_id -eq $StartId -and -not $expired) {
            $run.pid = $PID
            $run.pid_started_utc = (Get-Process -Id $PID).StartTime.ToUniversalTime().ToString('o')
            $run.state = 'running'
            Write-RunRecord $run $RunFile
            $registered = $true
        }
    } finally { $lock.Dispose() }
} catch {
    Write-Warning "Run '$runName' not registered: $($_.Exception.Message)"
}
# An unregistered runner never launches the CLI: no untracked worker.
if (-not $registered) { exit 1 }

function ConvertTo-CmdArg([string] $a) {
    if ($a -match '[\s"&|<>^]') { '"' + ($a -replace '"', '\"') + '"' } else { $a }
}
$exe = if ($run.command) { $run.command } else { $run.tool }
$line = "$(ConvertTo-CmdArg $exe) " + (($run.args | ForEach-Object { ConvertTo-CmdArg $_ }) -join ' ') + ' < NUL 2>&1'
# A .cmd file keeps the quoting exact; passing the line to cmd.exe directly re-quotes it.
$cmdFile = [IO.Path]::ChangeExtension($run.log, '.cmd')
# cd /d puts a resumed run (which takes no -C) in its working folder.
# A failed cd stops the run (exit 2, no answer: failed), so a resumed CLI never runs elsewhere.
$cd = if ($run.workdir) { "cd /d `"$($run.workdir)`" || exit /b 2`r`n" } else { '' }
Set-Content -Path $cmdFile -Value "@echo off`r`n$cd$line" -Encoding Default

# agy and claude write UTF-8 JSON; read it as such so non-ASCII answers survive.
if ($run.answer_from -in 'agy-stream-json', 'claude-stream-json') { [Console]::OutputEncoding = [Text.Encoding]::UTF8 }
cmd.exe /d /c "`"$cmdFile`"" | ForEach-Object {
    $_
    Add-Content -Path $run.log -Value $_ -Encoding UTF8
}
$code = $LASTEXITCODE

if ($run.answer_from -eq 'agy-stream-json') {
    $final = Get-Content -LiteralPath $run.log -Encoding UTF8 -ErrorAction SilentlyContinue |
        Where-Object { $_ -like '{"event":"result"*' } | Select-Object -Last 1
    $res = if ($final) { try { ($final | ConvertFrom-Json).result } catch { $null } }
    if ($res -and $res.status -eq 'SUCCESS' -and $res.response) {
        [IO.File]::WriteAllText($run.out, $res.response, (New-Object Text.UTF8Encoding $false))
    }
}
if ($run.answer_from -eq 'claude-stream-json') {
    $res = $null
    Get-Content -LiteralPath $run.log -Encoding UTF8 -ErrorAction SilentlyContinue | ForEach-Object {
        if ($_ -like '*"type":"result"*') {
            $obj = try { $_ | ConvertFrom-Json } catch { $null }
            if ($obj -and $obj.type -eq 'result') { $res = $obj }
        }
    }
    if ($res -and (-not $res.is_error) -and $res.subtype -eq 'success' -and $res.result) {
        [IO.File]::WriteAllText($run.out, $res.result, (New-Object Text.UTF8Encoding $false))
    }
}

# Judge the result before taking the lock, so the lock is held for the write only.
$sid = if ($run.session_pattern) {
    Select-String -LiteralPath $run.log -Pattern $run.session_pattern -ErrorAction SilentlyContinue | Select-Object -First 1
}
$hasOut = (Test-Path -LiteralPath $run.out) -and ((Get-Item -LiteralPath $run.out).Length -gt 0)
$result = if ($code -ne 0 -or -not $hasOut) { 'failed' }
    elseif ($run.require_pattern -and -not (Select-String -LiteralPath $run.out -Pattern $run.require_pattern -Quiet)) {
        'invalid'  # exit 0 with an answer that lacks the required report shape is not a result
    } else { 'done' }
$usage = Get-RunUsage $run

$ours = $false
$lock = Enter-RunLock $RunFile 300
try {
    $now = Read-RunRecord $RunFile
    $ours = $now -and $now.start_id -eq $StartId
    if ($ours) {
        if ($sid) {
            Set-RunField $now 'session_id' $sid.Matches[0].Groups[1].Value
            if (-not $now.conversation) { Set-RunField $now 'conversation' $sid.Matches[0].Groups[1].Value }
        }
        Set-RunField $now 'exit_code' $code
        Set-RunField $now 'usage' $usage
        Set-RunField $now 'result' $result
        if ($now.state -notin 'stopping', 'stopped') {
            $now.state = $result
            Set-RunField $now 'finished_utc' (Get-Date).ToUniversalTime().ToString('o')
        }
        Write-RunRecord $now $RunFile
    }
} finally { $lock.Dispose() }
if (-not $ours) {
    # The name now belongs to another start (or the record was removed): not ours to write.
    Write-Warning "Run '$runName' no longer carries this start; its record is left unchanged."
    exit 1
}
