<#
.SYNOPSIS
Run-record helpers, dot-sourced by the worker scripts.

.DESCRIPTION
A run record is $env:LOCALAPPDATA\cli-worker\runs\<name>.json. Every read and
every read-change-write of a record holds its lock: an exclusive handle on
<name>.lock beside it. The lock therefore has the file system's identity (any
casing of the name is one lock), holds across Windows logon sessions of the
user, and is released by Windows when its holder dies. A lock that stays busy
past the timeout throws a TimeoutException, never a damaged-record error.
Writers write a temporary file and swap it in, so a record is always whole: a
writer that dies leaves the previous record. Holders keep the lock for one
read-change-write, never across process cleanup or a worker run. A record
in a live state (running, stopping) without a runner PID and its start time is
unreadable, never taken as proof that no worker started.
#>

$RunRegistry = Join-Path $env:LOCALAPPDATA 'cli-worker\runs'

function Enter-RunLock([string] $RunFile, [int] $TimeoutSeconds = 30) {
    $lockFile = [IO.Path]::ChangeExtension($RunFile, '.lock')
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ($true) {
        try { return [IO.File]::Open($lockFile, 'OpenOrCreate', 'ReadWrite', 'None') }
        catch {
            $e = $_.Exception
            while ($e.InnerException) { $e = $e.InnerException }
            # 32 sharing violation, 33 lock violation: another holder; anything else is a real error.
            if (-not ($e -is [IO.IOException]) -or (($e.HResult -band 0xFFFF) -notin 32, 33)) { throw }
            if ((Get-Date) -gt $deadline) {
                throw [TimeoutException]::new("The record '$RunFile' stayed locked for $TimeoutSeconds s.")
            }
            Start-Sleep -Milliseconds 100
        }
    }
}

function ConvertTo-UtcTime($Value) {
    # Windows PowerShell keeps ISO strings from JSON; PowerShell 7 turns them into DateTime.
    if ($null -eq $Value -or "$Value" -eq '') { return $null }
    if ($Value -is [datetime]) { return $Value.ToUniversalTime() }
    [datetime]::Parse([string]$Value, [Globalization.CultureInfo]::InvariantCulture,
        [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
}

function Read-RunRecord([string] $RunFile) {
    # $null: no record. Throws when a record exists but cannot be read as one, so a caller
    # never takes a damaged record (and its lost PID) for a missing one.
    if (-not [IO.File]::Exists($RunFile)) { return $null }
    $text = [IO.File]::ReadAllText($RunFile)
    $run = $null
    try { $run = $text | ConvertFrom-Json } catch { }
    $problem = $null
    if (-not $run -or -not $run.name) { $problem = 'not a run record' }
    elseif ($run.state -notin 'starting', 'running', 'stopping', 'stopped', 'done', 'failed', 'invalid') {
        $problem = "unknown state '$($run.state)'"
    } elseif ($run.state -in 'running', 'stopping') {
        $started = $null
        try { $started = ConvertTo-UtcTime $run.pid_started_utc } catch { }
        if (-not $run.pid -or -not $started) { $problem = "state $($run.state) without a runner PID and its start time" }
    }
    if ($problem) { throw "The run record '$RunFile' is unreadable: $problem." }
    $run
}

function Write-RunRecord($Run, [string] $RunFile) {
    $tmp = "$RunFile.$([guid]::NewGuid().ToString('N')).tmp"
    [IO.File]::WriteAllText($tmp, ($Run | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding($false)))
    try {
        if ([IO.File]::Exists($RunFile)) { [IO.File]::Replace($tmp, $RunFile, [NullString]::Value) }
        else { [IO.File]::Move($tmp, $RunFile) }
    } finally {
        if ([IO.File]::Exists($tmp)) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
    }
}

function Set-RunField($Run, [string] $Field, $Value) {
    # Records written by an older script may lack a field.
    $Run | Add-Member -NotePropertyName $Field -NotePropertyValue $Value -Force
}

function Test-ProcessIdentity($Id, $StartedUtc) {
    # PID plus process start time identify a process, so a reused PID is never taken for it.
    if (-not $Id -or -not $StartedUtc) { return $false }
    $p = Get-Process -Id $Id -ErrorAction SilentlyContinue
    [bool]($p -and $p.StartTime.ToUniversalTime().Ticks -eq (ConvertTo-UtcTime $StartedUtc).Ticks)
}

function Get-RunUsage($Run) {
    # Token usage from the provider log: total (the provider's own count without cached
    # reads), context_last (the last model call's input including cached input: whether a
    # resume fits), context_peak (the largest such call of the run: diagnosis only), and
    # context, the same as context_last for older readers. A value the log does not give
    # stays $null (Codex gives no context); this never throws.
    $usage = [ordered]@{ total = $null; context = $null; context_last = $null; context_peak = $null }
    try {
        if (-not $Run.log -or -not [IO.File]::Exists($Run.log)) { return $usage }
        $fs = [IO.File]::Open($Run.log, 'Open', 'Read', 'ReadWrite')
        try { $text = (New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8, $true)).ReadToEnd() } finally { $fs.Dispose() }
        $lines = $text -split "`r?`n"
        switch ($Run.tool) {
            'agy' {
                $result = $lines | Where-Object { $_ -like '{"event":"result"*' } | Select-Object -Last 1
                $u = if ($result) { ($result | ConvertFrom-Json).result.usage }
                if ($null -ne $u.total_tokens) { $usage.total = [long]$u.total_tokens }
                foreach ($step in @($lines | Where-Object { $_ -like '{"event":"step_update"*"usage":*' })) {
                    $u = try { ($step | ConvertFrom-Json).step_update.usage } catch { $null }
                    if ($null -eq $u.input_tokens) { continue }
                    $usage.context = [long]$u.input_tokens + [long]$u.cache_read_tokens
                    if ($null -eq $usage.context_peak -or $usage.context -gt $usage.context_peak) { $usage.context_peak = $usage.context }
                }
            }
            'claude' {
                $result = $null; $calls = @()
                foreach ($l in $lines) {
                    if ($l -like '*"type":"result"*') {
                        $o = try { $l | ConvertFrom-Json } catch { $null }
                        if ($o.type -eq 'result') { $result = $o }
                    } elseif ($l -like '{"type":"assistant"*"usage":*') {
                        $o = try { $l | ConvertFrom-Json } catch { $null }
                        # A subagent's call is not the worker's own context.
                        if ($o.message.usage -and -not $o.parent_tool_use_id) { $calls += $o.message.usage }
                    }
                }
                $u = $result.usage
                if ($null -ne $u.output_tokens) {
                    $usage.total = [long]$u.input_tokens + [long]$u.cache_creation_input_tokens + [long]$u.output_tokens
                }
                if (-not $calls -and $u.iterations) { $calls = @($u.iterations) }
                foreach ($call in $calls) {
                    $usage.context = [long]$call.input_tokens + [long]$call.cache_creation_input_tokens + [long]$call.cache_read_input_tokens
                    if ($null -eq $usage.context_peak -or $usage.context -gt $usage.context_peak) { $usage.context_peak = $usage.context }
                }
            }
            'codex' {
                # Codex prints `tokens used` with the number on the same or the next line.
                for ($i = $lines.Count - 1; $i -ge 0; $i--) {
                    if ($lines[$i] -match '^\s*tokens used:?\s*([\d,]*)\s*$') {
                        $n = if ($Matches[1]) { $Matches[1] } elseif ($i + 1 -lt $lines.Count) { $lines[$i + 1].Trim() }
                        if ($n -match '^[\d,]+$') { $usage.total = [long]($n -replace ',', '') }
                        break
                    }
                }
            }
        }
    } catch { }
    $usage.context_last = $usage.context
    $usage
}

function Test-RunnerAlive($Run) { Test-ProcessIdentity $Run.pid $Run.pid_started_utc }

function Test-StopperAlive($Run) { Test-ProcessIdentity $Run.stop_pid $Run.stop_pid_started_utc }
