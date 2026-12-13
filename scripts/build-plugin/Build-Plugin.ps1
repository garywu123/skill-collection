<#
.SYNOPSIS
Assembles the stage-team plugin for one host into plugins/stage-team/dist/<platform>/stage-team/.

.DESCRIPTION
Copies, in order: plugins/stage-team/shared/ (the stage-team and cli-worker
skills), then plugins/stage-team/platforms/<platform>/ as an overlay. A file that exists in two sources is an error, so every file has one
source. When plugins/stage-team/marketplace/<platform>/ exists, it is copied to
dist/<platform>/, so that folder is a local marketplace for the built plugin.
Codex also packages the Claude stage runner with its own agent transport.
Deletes only its own dist/<platform>/ before writing. Python caches are
skipped. -Platform all builds every folder under platforms/.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File scripts/build-plugin/Build-Plugin.ps1 -Platform antigravity
#>
[CmdletBinding()]
param([Parameter(Mandatory)] [string] $Platform)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$plugin = Join-Path $repo 'plugins\stage-team'
$platformsDir = Join-Path $plugin 'platforms'
$names = if ($Platform -eq 'all') { (Get-ChildItem $platformsDir -Directory).Name } else { @($Platform) }

function Copy-Source([string] $From, [string] $To, [hashtable] $Seen, [string] $Label) {
    $fromFull = (Resolve-Path $From).Path
    foreach ($f in Get-ChildItem $fromFull -Recurse -File) {
        if ($f.FullName -match '\\__pycache__\\|\.pyc$') { continue }
        $rel = $f.FullName.Substring($fromFull.Length).TrimStart('\')
        $key = $rel.ToLowerInvariant()
        if ($Seen.ContainsKey($key)) { throw "$rel comes from both $($Seen[$key]) and $Label." }
        $Seen[$key] = $Label
        $dest = Join-Path $To $rel
        New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
        Copy-Item -LiteralPath $f.FullName -Destination $dest
    }
}

foreach ($name in $names) {
    $source = Join-Path $platformsDir $name
    if (-not (Test-Path $source -PathType Container)) { throw "No platform folder: $source" }
    $distPlatform = Join-Path $plugin "dist\$name"
    if (Test-Path $distPlatform) { Remove-Item -Recurse -Force $distPlatform }
    $out = Join-Path $distPlatform 'stage-team'
    $seen = @{}
    Copy-Source (Join-Path $plugin 'shared') $out $seen 'shared'
    Copy-Source $source $out $seen "platforms/$name"
    if ($name -eq 'codex') {
        # Codex supplies the transport. Keep the stage state machine identical to Claude's.
        $runner = Join-Path $plugin 'platforms\claude\workflows\stage-run.js'
        $runnerPath = 'skills\stage-team\scripts\stage-run.js'
        if ($seen.ContainsKey($runnerPath)) { throw "$runnerPath already has a source." }
        Copy-Item -LiteralPath $runner -Destination (Join-Path $out $runnerPath)
        $seen[$runnerPath] = 'platforms/claude'
    }
    $market = Join-Path $plugin "marketplace\$name"
    if (Test-Path $market -PathType Container) { Copy-Source $market $distPlatform @{} "marketplace/$name" }
    "built $name -> $out ($($seen.Count) files)"
}
