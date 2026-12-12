<#
.SYNOPSIS
    Build this repository's plugins and install them machine-wide on the hosts
    listed in deploy-plugins.json.

.DESCRIPTION
    Plugin deployment is separate from Skill deployment (Deploy-Skills.ps1):
    a plugin is installed through its host's plugin manager, never copied into
    a Skill directory. deploy-plugins.json beside this script lists each plugin
    and its `targets`:

      claude   Build plugins/<name>/dist/claude/ with Build-Plugin.ps1, add
               that folder as a local marketplace in user scope when it is not
               known, and install the plugin in user scope when it is not
               installed. The marketplace is read in place, so a later build
               reaches Claude Code after a restart or /reload-plugins.

    Other hosts are not supported yet: Codex has no build, and Antigravity
    plugins are installed per project (plugins/stage-team/README.md).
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

        # Windows PowerShell passes a parsed JSON array as one object; a variable enumerates it.
        $markets = Invoke-Claude @('plugin', 'marketplace', 'list', '--json') | ConvertFrom-Json
        $market = $markets | Where-Object { $_.name -eq $marketName } | Select-Object -First 1
        if ($market -and $market.PSObject.Properties['path'] -and
            [IO.Path]::GetFullPath($market.path).TrimEnd('\') -ne [IO.Path]::GetFullPath($marketDir).TrimEnd('\')) {
            throw "Marketplace '$marketName' already points to $($market.path), not $marketDir. Remove it first: claude plugin marketplace remove $marketName"
        }
        $plugins = Invoke-Claude @('plugin', 'list', '--json') | ConvertFrom-Json
        $installed = $plugins | Where-Object { $_.id -eq $id -and $_.scope -eq 'user' } | Select-Object -First 1

        if ($ListOnly) {
            Write-Host "    marketplace $marketName : $(if ($market) { 'known' } else { 'will be added (user scope)' })"
            Write-Host "    plugin $id : $(if ($installed) { "installed, enabled=$($installed.enabled)" } else { 'will be installed (user scope)' })"
            continue
        }

        & powershell -NoProfile -ExecutionPolicy Bypass -File $buildScript -Platform claude
        if ($LASTEXITCODE) { throw "Build-Plugin.ps1 -Platform claude failed." }
        if (-not $market) {
            Invoke-Claude @('plugin', 'marketplace', 'add', '--scope', 'user', $marketDir) | Out-Null
            Write-Host "    + marketplace $marketName (user scope)" -ForegroundColor Green
        }
        if ($installed) {
            Write-Host "    = $id already installed; the rebuilt folder is read in place (restart sessions or /reload-plugins)"
        } else {
            Invoke-Claude @('plugin', 'install', '--scope', 'user', $id) | Out-Null
            Write-Host "    + $id (user scope)" -ForegroundColor Green
        }
    }
}
