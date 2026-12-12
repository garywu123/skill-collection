<#
.SYNOPSIS
    Deploy all skills in this repository to the Claude Code and Codex / Agents
    skill directories.

.DESCRIPTION
    Reads explicit local mappings from deploy-skills.json and public Git
    mappings from ../external-skills/external-skills.json. Before a real
    deployment it clones or fast-forwards each external repository, then copies
    local and external Skills to the configured target directories. Each target
    is exclusively managed by this collection: immediately before copying, the
    script removes every existing entry in that target directory. This includes
    skills not previously deployed by this collection. The only exceptions are
    entries listed in `preservedEntryNames`, such as third-party Skills and the
    Claude desktop app's `synced` folder, which are never removed.

    A local mapping may list `targets` (`claude`, `agents`); it is then copied
    only to those targets and cleared from the others. Without `targets` it
    goes to every target. Example: a Skill that Claude Code gets from a plugin
    uses "targets": ["agents"].

    The deployed folder name comes from the SKILL.md frontmatter `name` field,
    so repository ordering prefixes are not copied
    (`10.product-brief` -> `product-brief`).

    Path resolution order (first non-empty value wins):
      1. Command-line parameter
      2. scripts/deploy-paths.json  (machine-local, gitignored)
      3. $env:USERPROFILE defaults  (~\.claude\skills, ~\.agents\skills)

    Copy deploy-paths.example.json to deploy-paths.json and edit it to override
    any path for this machine. Skill source mappings are explicit, versioned
    configuration beside this script and in ../external-skills/.

.PARAMETER SkillConfigPath
    Path to the explicit skill deployment mapping. Defaults to
    deploy-skills.json beside this script.

.PARAMETER ExternalSkillConfigPath
    Path to public Git Skill mappings. Defaults to
    ../external-skills/external-skills.json.

.PARAMETER ClaudeSkillsPath
    Target directory for Claude Code skills. Overrides config file and default.

.PARAMETER AgentsSkillsPath
    Target directory for Codex / OpenAI Agents skills. Overrides config file and default.

.PARAMETER Target
    Restrict deployment to a single tool: claude | agents | all (default).

.PARAMETER ListOnly
    List active Skill folders and cached external revisions without cloning,
    pulling, or writing to any deployment target.

.EXAMPLE
    # Use config file / defaults — deploy to all tools
    .\Deploy-Skills.ps1

.EXAMPLE
    # Deploy to Codex / Agents only
    .\Deploy-Skills.ps1 -Target agents

.EXAMPLE
    # Override a single path on the command line
    .\Deploy-Skills.ps1 -AgentsSkillsPath "D:\my-skills\agents"
#>

param(
    [string]$ClaudeSkillsPath  = "",
    [string]$AgentsSkillsPath  = "",
    [string]$SkillConfigPath = "",
    [string]$ExternalSkillConfigPath = "",
    [ValidateSet("all", "claude", "agents")]
    [string]$Target = "all",
    [switch]$ListOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# ---------------------------------------------------------------------------
# Resolve repository root (two levels above scripts/deploy-skill/)
# ---------------------------------------------------------------------------
$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

# ---------------------------------------------------------------------------
# Load the explicit source-to-deployment-name mapping.
# ---------------------------------------------------------------------------
if (-not $SkillConfigPath) {
    $SkillConfigPath = Join-Path $PSScriptRoot 'deploy-skills.json'
}
if (-not (Test-Path -LiteralPath $SkillConfigPath -PathType Leaf)) {
    throw "Skill deployment config is missing: $SkillConfigPath. Copy deploy-skills.example.json to deploy-skills.json."
}

$skillConfig = Get-Content -LiteralPath $SkillConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
if (-not $skillConfig.PSObject.Properties['skills'] -or @($skillConfig.skills).Count -eq 0) {
    throw "Skill deployment config must contain a non-empty 'skills' array: $SkillConfigPath"
}

$configuredExternalSkillConfigPath = $null
if ($skillConfig.PSObject.Properties['externalSkillConfigPath'] -and
    -not [string]::IsNullOrWhiteSpace($skillConfig.externalSkillConfigPath)) {
    $configuredExternalSkillConfigPath = [string]$skillConfig.externalSkillConfigPath
    if ([System.IO.Path]::IsPathRooted($configuredExternalSkillConfigPath) -or
        $configuredExternalSkillConfigPath -match '(^|[\\/])\.\.([\\/]|$)') {
        throw "externalSkillConfigPath must be a repository-relative path without '..': $configuredExternalSkillConfigPath"
    }
}

$retiredSkillNames = @()
if ($skillConfig.PSObject.Properties['retiredSkillNames']) {
    foreach ($name in @($skillConfig.retiredSkillNames)) {
        if ($name -notmatch '^[a-z0-9]+(?:-[a-z0-9]+)*$') {
            throw "Every retired skill name must be lowercase kebab-case: $name"
        }
        $retiredSkillNames += $name
    }
}

$preservedEntryNames = @()
if ($skillConfig.PSObject.Properties['preservedEntryNames']) {
    foreach ($name in @($skillConfig.preservedEntryNames)) {
        if ([string]::IsNullOrWhiteSpace($name) -or $name -match '[\\/]' -or $name -in @('.', '..')) {
            throw "Every preserved entry name must be a single directory entry name: $name"
        }
        $preservedEntryNames += $name
    }
}

# ---------------------------------------------------------------------------
# Load machine-local path overrides from deploy-paths.json (gitignored).
# Command-line parameters take precedence over the config file.
# ---------------------------------------------------------------------------
$configFile = Join-Path $PSScriptRoot "deploy-paths.json"
if (Test-Path $configFile) {
    Write-Host "Loading paths from $(Split-Path $configFile -Leaf)" -ForegroundColor DarkGray
    $cfg = Get-Content $configFile -Raw | ConvertFrom-Json
    if (-not $ClaudeSkillsPath  -and $cfg.PSObject.Properties["ClaudeSkillsPath"])  { $ClaudeSkillsPath  = $cfg.ClaudeSkillsPath  }
    if (-not $AgentsSkillsPath  -and $cfg.PSObject.Properties["AgentsSkillsPath"])  { $AgentsSkillsPath  = $cfg.AgentsSkillsPath  }
}

# Fall back to standard $env:USERPROFILE locations
$userProfile = $env:USERPROFILE
if (-not $userProfile) {
    $userProfile = [Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)
}
if (-not $userProfile) {
    throw "Unable to resolve the current user's profile directory."
}

if (-not $ClaudeSkillsPath)  { $ClaudeSkillsPath  = Join-Path $userProfile '.claude\skills'  }
if (-not $AgentsSkillsPath)  { $AgentsSkillsPath  = Join-Path $userProfile '.agents\skills'  }

# ---------------------------------------------------------------------------
# Apply -Target filter (blank out paths not in scope)
# ---------------------------------------------------------------------------
if ($Target -ne "all") {
    if ($Target -ne "claude")  { $ClaudeSkillsPath  = "" }
    if ($Target -ne "agents")  { $AgentsSkillsPath  = "" }
}

# ---------------------------------------------------------------------------
# Resolve and validate explicitly configured skill mappings.
# ---------------------------------------------------------------------------
$skillFolders = @()
foreach ($mapping in @($skillConfig.skills)) {
    if (-not $mapping.PSObject.Properties['source'] -or [string]::IsNullOrWhiteSpace($mapping.source)) {
        throw "Every skill mapping must contain a non-empty 'source'."
    }
    if (-not $mapping.PSObject.Properties['name'] -or $mapping.name -notmatch '^[a-z0-9]+(?:-[a-z0-9]+)*$') {
        throw "Every skill mapping must contain a lowercase kebab-case 'name'. Invalid source: $($mapping.source)"
    }
    if ([System.IO.Path]::IsPathRooted($mapping.source) -or $mapping.source -match '(^|[\\/])\.\.([\\/]|$)') {
        throw "Skill source must be a repository-relative path without '..': $($mapping.source)"
    }

    $source = Join-Path $repoRoot $mapping.source
    if (-not (Test-Path -LiteralPath $source -PathType Container)) {
        throw "Configured skill folder not found: $($mapping.source)"
    }

    $skillFile = Join-Path $source 'SKILL.md'
    if (-not (Test-Path -LiteralPath $skillFile -PathType Leaf)) {
        throw "Configured skill folder has no SKILL.md: $($mapping.source)"
    }

    $frontmatter = Get-Content -LiteralPath $skillFile -Raw -Encoding UTF8
    $nameMatch = [regex]::Match($frontmatter, '(?m)^name:\s*([a-z0-9]+(?:-[a-z0-9]+)*)\s*$')
    if (-not $nameMatch.Success) {
        throw "SKILL.md has no valid lowercase kebab-case frontmatter name: $skillFile"
    }
    if ($mapping.name -ne $nameMatch.Groups[1].Value) {
        throw "Configured name '$($mapping.name)' does not match SKILL.md name '$($nameMatch.Groups[1].Value)': $($mapping.source)"
    }

    $skillTargets = @('claude', 'agents')
    if ($mapping.PSObject.Properties['targets']) {
        $skillTargets = @($mapping.targets)
        if ($skillTargets.Count -eq 0 -or @($skillTargets | Where-Object { $_ -notin @('claude', 'agents') }).Count -gt 0) {
            throw "Skill mapping '$($mapping.name)' has invalid targets (use claude and/or agents): $($skillTargets -join ', ')"
        }
    }

    $skillFolders += [pscustomobject]@{
        Source        = $source
        SourceName    = Split-Path $source -Leaf
        DeployName    = $mapping.name
        Targets       = $skillTargets
        SourceType    = 'local'
        Available     = $true
        Repository    = $null
        Branch        = $null
        Commit        = $null
        LicenseSource = $null
    }
}

# ---------------------------------------------------------------------------
# Synchronize and resolve explicitly configured public Git Skills.
# -ListOnly validates only the current cache and never performs network writes.
# ---------------------------------------------------------------------------
$externalSyncScript = Join-Path (Split-Path -Parent $PSScriptRoot) 'external-skills\Sync-ExternalSkills.ps1'
if (-not $ExternalSkillConfigPath) {
    if ($configuredExternalSkillConfigPath) {
        $ExternalSkillConfigPath = Join-Path $repoRoot $configuredExternalSkillConfigPath
    }
    else {
        $ExternalSkillConfigPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'external-skills\external-skills.json'
    }
}
if (-not (Test-Path -LiteralPath $externalSyncScript -PathType Leaf)) {
    throw "External Skill sync script is missing: $externalSyncScript"
}
if (-not (Test-Path -LiteralPath $ExternalSkillConfigPath -PathType Leaf)) {
    throw "External Skill config is missing: $ExternalSkillConfigPath"
}

$externalSyncParameters = @{
    ConfigPath = $ExternalSkillConfigPath
    PassThru = $true
}
if ($ListOnly) {
    $externalSyncParameters['ListOnly'] = $true
}
$externalSkillFolders = @(& $externalSyncScript @externalSyncParameters)
foreach ($externalSkill in $externalSkillFolders) {
    $externalSkill | Add-Member -NotePropertyName Targets -NotePropertyValue @('claude', 'agents') -Force
}
$skillFolders += $externalSkillFolders

$duplicateSources = @($skillFolders | Group-Object Source | Where-Object Count -gt 1)
if ($duplicateSources.Count -gt 0) {
    $sources = ($duplicateSources.Name | Sort-Object) -join ', '
    throw "Skill deployment config contains duplicate sources: $sources"
}

$duplicateNames = @($skillFolders | Group-Object DeployName | Where-Object Count -gt 1)
if ($duplicateNames.Count -gt 0) {
    $names = ($duplicateNames.Name | Sort-Object) -join ', '
    throw "Multiple source folders resolve to the same deployed skill name: $names"
}

$retiredSkillNames = @($retiredSkillNames | Sort-Object -Unique)
$activeSkillNames = @($skillFolders.DeployName)
$overlappingRetiredNames = @($retiredSkillNames | Where-Object { $_ -in $activeSkillNames })
if ($overlappingRetiredNames.Count -gt 0) {
    throw "A retired skill cannot also be active: $($overlappingRetiredNames -join ', ')"
}

$overlappingPreservedNames = @($preservedEntryNames | Where-Object { $_ -in ($activeSkillNames + $retiredSkillNames) })
if ($overlappingPreservedNames.Count -gt 0) {
    throw "A preserved entry cannot also be an active or retired skill: $($overlappingPreservedNames -join ', ')"
}

Write-Host ""
Write-Host "Configured skills:" -ForegroundColor Cyan
foreach ($skill in $skillFolders) {
    $targetNote = if (@($skill.Targets).Count -lt 2) { " [only $($skill.Targets -join ', ')]" } else { '' }
    if ($skill.SourceType -eq 'external') {
        $externalState = "external $($skill.SourceName)"
        if (-not $skill.Available) {
            $externalState += ', cache missing'
        }
        elseif ($skill.Commit) {
            $externalState += " at $($skill.Commit)"
        }
        Write-Host "  - $($skill.DeployName) <- $externalState$targetNote"
    }
    else {
        Write-Host "  - $($skill.DeployName) <- $($skill.SourceName)$targetNote"
    }
}

# ---------------------------------------------------------------------------
# Build target map (skip empty paths)
# ---------------------------------------------------------------------------
$targets = [ordered]@{
    "Claude Code"    = $ClaudeSkillsPath
    "Codex / Agents" = $AgentsSkillsPath
}
$targetKeys = @{ "Claude Code" = 'claude'; "Codex / Agents" = 'agents' }

$activeTargets = $targets.GetEnumerator() | Where-Object { $_.Value -ne "" }

if (-not $activeTargets) {
    Write-Host ""
    Write-Host "No target paths provided. Nothing to deploy." -ForegroundColor Yellow
    exit 0
}

Write-Host ""
Write-Host "Targets:" -ForegroundColor Cyan
foreach ($entry in $activeTargets) {
    Write-Host "  - $($entry.Key) -> $($entry.Value)"
}

function Remove-DeployedEntry {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        return $false
    }

    $item = Get-Item -LiteralPath $Path -Force
    $isReparsePoint = ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq [System.IO.FileAttributes]::ReparsePoint
    if ($isReparsePoint) {
        [System.IO.Directory]::Delete($Path, $false)
    }
    else {
        Remove-Item -LiteralPath $Path -Recurse -Force
    }
    return $true
}

function Clear-SkillTarget {
    param(
        [string]$Path,
        [string[]]$Preserved = @()
    )

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    $rootPath = [System.IO.Path]::GetPathRoot($fullPath)
    if ($fullPath.TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar) -eq $rootPath.TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)) {
        throw "Refusing to clear filesystem root as a skill target: $Path"
    }

    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
        return @()
    }

    $entries = @(Get-ChildItem -LiteralPath $Path -Force | Where-Object { $_.Name -notin $Preserved })
    foreach ($entry in $entries) {
        Remove-DeployedEntry -Path $entry.FullName | Out-Null
    }
    return @($entries.Name)
}

function Get-ManagedSkillNames {
    param([string]$ManifestPath)

    if (-not (Test-Path -LiteralPath $ManifestPath -PathType Leaf)) {
        return @()
    }

    try {
        $manifest = Get-Content -LiteralPath $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    catch {
        throw "Managed deployment manifest is invalid JSON: $ManifestPath"
    }

    if (-not $manifest.PSObject.Properties['managedSkillNames']) {
        throw "Managed deployment manifest is missing managedSkillNames: $ManifestPath"
    }

    $names = @()
    foreach ($name in @($manifest.managedSkillNames)) {
        if ($name -notmatch '^[a-z0-9]+(?:-[a-z0-9]+)*$') {
            throw "Managed deployment manifest has an invalid skill name: $ManifestPath"
        }
        $names += $name
    }
    return @($names | Sort-Object -Unique)
}

function Write-ManagedSkillManifest {
    param(
        [string]$ManifestPath,
        [string[]]$ManagedSkillNames
    )

    $manifest = [ordered]@{
        schemaVersion = 1
        managedSkillNames = @($ManagedSkillNames | Sort-Object -Unique)
    }
    $manifest | ConvertTo-Json | Set-Content -LiteralPath $ManifestPath -Encoding UTF8
}

# ---------------------------------------------------------------------------
# Deploy
# ---------------------------------------------------------------------------
$deployedCount = 0

foreach ($entry in $activeTargets) {
    $toolName   = $entry.Key
    $targetRoot = $entry.Value
    $targetSkills = @($skillFolders | Where-Object { $targetKeys[$toolName] -in $_.Targets })
    $targetSkillNames = @($targetSkills | ForEach-Object { $_.DeployName })

    Write-Host ""
    Write-Host "=== $toolName ===" -ForegroundColor Cyan
    Write-Host "    $targetRoot"

    $manifestPath = Join-Path $targetRoot '.skill-collection-deployment.json'
    $previousManagedSkillNames = Get-ManagedSkillNames -ManifestPath $manifestPath
    $staleSkillNames = @($previousManagedSkillNames + $retiredSkillNames | Sort-Object -Unique | Where-Object { $_ -notin $targetSkillNames })

    if ($ListOnly) {
        if (Test-Path -LiteralPath $targetRoot -PathType Container) {
            foreach ($existingEntry in @(Get-ChildItem -LiteralPath $targetRoot -Force)) {
                if ($existingEntry.Name -in $preservedEntryNames) {
                    Write-Host "    = $($existingEntry.Name) (preserved)" -ForegroundColor DarkGray
                }
                else {
                    Write-Host "    - $($existingEntry.Name) (will be cleared)" -ForegroundColor DarkYellow
                }
            }
        }
        foreach ($skill in $targetSkills) {
            if ($skill.Available) {
                Write-Host "    + $($skill.DeployName)" -ForegroundColor Green
            }
            else {
                Write-Host "    + $($skill.DeployName) (external cache missing)" -ForegroundColor DarkYellow
            }
        }
        continue
    }

    $clearedEntries = @(Clear-SkillTarget -Path $targetRoot -Preserved $preservedEntryNames)
    foreach ($name in $clearedEntries) {
        Write-Host "    - $name (cleared)" -ForegroundColor DarkYellow
    }

    foreach ($skill in $targetSkills) {
        if (-not $skill.Available) {
            throw "Skill source is unavailable after synchronization: $($skill.DeployName)"
        }

        $dest = Join-Path $targetRoot $skill.DeployName
        Remove-DeployedEntry -Path $dest | Out-Null

        if ($skill.SourceName -ne $skill.DeployName -and $skill.SourceName -match '^\d+[._-]') {
            $legacyDest = Join-Path $targetRoot $skill.SourceName
            if (Remove-DeployedEntry -Path $legacyDest) {
                Write-Host "    - $($skill.SourceName) (legacy name)" -ForegroundColor DarkYellow
            }
        }

        # An external Skill may live at its repository root; never copy the clone's .git.
        New-Item -ItemType Directory -Path $dest -Force | Out-Null
        Get-ChildItem -LiteralPath $skill.Source -Force |
            Where-Object { $_.Name -ne '.git' } |
            Copy-Item -Destination $dest -Recurse -Force
        if ($skill.LicenseSource) {
            Copy-Item -LiteralPath $skill.LicenseSource -Destination (Join-Path $dest 'UPSTREAM-LICENSE') -Force
        }
        Write-Host "    + $($skill.DeployName)" -ForegroundColor Green
        $deployedCount++
    }

    Write-ManagedSkillManifest -ManifestPath $manifestPath -ManagedSkillNames $targetSkillNames
}

Write-Host ""
Write-Host "Done. $deployedCount skill deployment(s) to $(@($activeTargets).Count) target(s)." -ForegroundColor Yellow
