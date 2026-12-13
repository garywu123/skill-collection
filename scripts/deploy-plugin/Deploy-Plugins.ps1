<#
.SYNOPSIS
    Build this repository's plugins and install them machine-wide on the hosts
    listed in deploy-plugins.json.

.DESCRIPTION
    Plugin deployment is separate from Skill deployment (Deploy-Skills.ps1):
    a plugin is installed through its host's plugin manager, never copied into
    a Skill directory. deploy-plugins.json beside this script lists each plugin
    and its `targets`:

      claude   Build plugins/<name>/dist/claude/ with Build-Plugin.ps1, then
               copy it as a release snapshot to
               ~/.claude/plugin-releases/<marketplace>/ (the previous release
               moves to <marketplace>.previous/). The user-scope local
               marketplace points at that snapshot, never at dist/: Claude
               Code reads a local marketplace in place, so only a deployment
               reaches sessions (after a restart or /reload-plugins), not a
               rebuild. A marketplace still pointing at dist/ is moved to the
               snapshot; the plugin is installed in user scope when missing,
               else updated so the host records the new version.

    Codex uses the local marketplace commands and Antigravity is installed
    per project (plugins/stage-team/README.md).
    Build-Plugin.ps1 builds only stage-team today.

.PARAMETER ConfigPath
    Defaults to deploy-plugins.json beside this script.

.PARAMETER ListOnly
    Report each plugin's targets and its current install state without
    building or changing anything.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts/deploy-plugin/Deploy-Plugins.ps1 -ListOnly
#>
param(
    [string]$ConfigPath = "",
    [switch]$ListOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $ConfigPath) { $ConfigPath = Join-Path $PSScriptRoot 'deploy-plugins.json' }
$config = Get-Content -LiteralPath $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
$buildScript = Join-Path $repoRoot 'scripts\build-plugin\Build-Plugin.ps1'

function Invoke-Claude([string[]] $Arguments) {
    $out = & claude @Arguments 2>&1
    if ($LASTEXITCODE) { throw "claude $($Arguments -join ' ') failed: $out" }
    return ($out | Out-String)
}

foreach ($plugin in @($config.plugins)) {
    $name = [string]$plugin.name
    if ($name -ne 'stage-team') { throw "Build-Plugin.ps1 builds only stage-team; extend it before deploying '$name'." }
    foreach ($target in @($plugin.targets)) {
        Write-Host "== $name -> $target" -ForegroundColor Cyan
        if ($target -ne 'claude') { throw "Plugin target '$target' is not supported (claude only)." }

        $marketDir = Join-Path $repoRoot "plugins\$name\dist\claude"
        $marketFile = Join-Path $marketDir '.claude-plugin\marketplace.json'
        $marketName = if (Test-Path $marketFile) {
            (Get-Content -LiteralPath $marketFile -Raw -Encoding UTF8 | ConvertFrom-Json).name
        } else {
            (Get-Content -LiteralPath (Join-Path $repoRoot "plugins\$name\marketplace\claude\.claude-plugin\marketplace.json") -Raw -Encoding UTF8 | ConvertFrom-Json).name
        }
        $id = "$name@$marketName"
        $releaseRoot = Join-Path $env:USERPROFILE '.claude\plugin-releases'
        $releaseDir = Join-Path $releaseRoot $marketName
        $previousDir = "$releaseDir.previous"

        # Windows PowerShell passes a parsed JSON array as one object; a variable enumerates it.
        $markets = Invoke-Claude @('plugin', 'marketplace', 'list', '--json') | ConvertFrom-Json
        $market = $markets | Where-Object { $_.name -eq $marketName } | Select-Object -First 1
        $marketPath = if ($market -and $market.PSObject.Properties['path']) { [IO.Path]::GetFullPath($market.path).TrimEnd('\') } else { $null }
        $moveMarket = $marketPath -and $marketPath -eq [IO.Path]::GetFullPath($marketDir).TrimEnd('\')
        if ($marketPath -and -not $moveMarket -and $marketPath -ne [IO.Path]::GetFullPath($releaseDir).TrimEnd('\')) {
            throw "Marketplace '$marketName' points to $($market.path), not $releaseDir. Remove it first: claude plugin marketplace remove $marketName"
        }
        $plugins = Invoke-Claude @('plugin', 'list', '--json') | ConvertFrom-Json
        $installed = $plugins | Where-Object { $_.id -eq $id -and $_.scope -eq 'user' } | Select-Object -First 1

        if ($ListOnly) {
            Write-Host "    snapshot : $releaseDir ($(if (Test-Path $releaseDir) { 'replaced; the current one moves to .previous' } else { 'created' }))"
            Write-Host "    marketplace $marketName : $(if ($moveMarket) { "moves from $marketPath to the snapshot (remove, add, reinstall)" } elseif ($market) { 'known, points to the snapshot' } else { 'will be added (user scope)' })"
            Write-Host "    plugin $id : $(if ($installed -and -not $moveMarket) { "installed, enabled=$($installed.enabled); will be updated" } else { 'will be installed (user scope)' })"
            continue
        }

        & powershell -NoProfile -ExecutionPolicy Bypass -File $buildScript -Platform claude
        if ($LASTEXITCODE) { throw "Build-Plugin.ps1 -Platform claude failed." }

        # Snapshot: copy beside the release, then swap, so a failed copy leaves the current release intact.
        $newDir = "$releaseDir.new"
        if (Test-Path $newDir) { Remove-Item -LiteralPath $newDir -Recurse -Force }
        New-Item -ItemType Directory -Force -Path $releaseRoot | Out-Null
        Copy-Item -LiteralPath $marketDir -Destination $newDir -Recurse
        if (Test-Path $releaseDir) {
            if (Test-Path $previousDir) { Remove-Item -LiteralPath $previousDir -Recurse -Force }
            Rename-Item -LiteralPath $releaseDir -NewName (Split-Path -Leaf $previousDir)
        }
        Rename-Item -LiteralPath $newDir -NewName (Split-Path -Leaf $releaseDir)
        Write-Host "    + snapshot $releaseDir" -ForegroundColor Green

        if ($moveMarket) {
            Invoke-Claude @('plugin', 'marketplace', 'remove', $marketName) | Out-Null
            Write-Host "    - marketplace $marketName at $marketPath"
            $market = $null
            $installed = $null
        }
        if (-not $market) {
            Invoke-Claude @('plugin', 'marketplace', 'add', '--scope', 'user', $releaseDir) | Out-Null
            Write-Host "    + marketplace $marketName -> $releaseDir (user scope)" -ForegroundColor Green
        } else {
            Invoke-Claude @('plugin', 'marketplace', 'update', $marketName) | Out-Null
        }
        $plugins = Invoke-Claude @('plugin', 'list', '--json') | ConvertFrom-Json
        $installed = $plugins | Where-Object { $_.id -eq $id -and $_.scope -eq 'user' } | Select-Object -First 1
        if ($installed) {
            Invoke-Claude @('plugin', 'update', '--scope', 'user', $id) | Out-Null
            Write-Host "    = $id updated (restart sessions or /reload-plugins)"
        } else {
            Invoke-Claude @('plugin', 'install', '--scope', 'user', $id) | Out-Null
            Write-Host "    + $id (user scope)" -ForegroundColor Green
        }
    }
}
