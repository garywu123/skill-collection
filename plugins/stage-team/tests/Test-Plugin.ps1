<#
.SYNOPSIS
Static checks and tests for the stage-team plugin; run after Build-Plugin.ps1.

.DESCRIPTION
Checks every built platform under plugins/stage-team/dist/: relative Markdown
links resolve, skill frontmatter has only name and description (name matches
the folder, description at most 1,024 characters), word budgets hold, JSON
parses, the Antigravity and Claude manifests use only known keys, and Python
compiles (top-level await allowed for the runner). Checks that shared/ names
no host mechanism. Then runs the runner cases (Python and, with node, the
Claude workflow), the Claude hook tests and the cli-worker name guard check.
Exits with the number of failures.
#>
$ErrorActionPreference = 'Stop'
$plugin = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$dist = Join-Path $plugin 'dist'
$failures = 0
function Fail([string] $m) { "FAIL $m"; $script:failures++ }
function Words([string] $text) { ($text -replace '(?s)^---.*?---', '' -split '\s+' | Where-Object { $_ }).Count }

$budgets = @{
    'skills/stage-team/SKILL.md' = 1500; 'skills/stage-team/references/host.md' = 700
    'skills/stage-team/references/subagent-mode.md' = 500; 'skills/stage-team/references/session-mode.md' = 2000
    'skills/stage-team/references/stage-work.md' = 1800; 'skills/stage-team/references/workflow-mode.md' = 1300
    'skills/stage-team/references/workers.md' = 600; 'skills/stage-team/references/init.md' = 500
}
$manifestKeys = '$schema', 'name', 'displayName', 'description', 'version', 'logo', 'suggestedPrompts', 'skills',
    'disabled', 'author', 'homepage', 'repository', 'license', 'keywords', 'extensions'
$claudeKeys = 'name', 'displayName', 'version', 'description', 'author', 'homepage', 'repository', 'license',
    'keywords', 'engines'

$builds = @(Get-ChildItem $dist -Directory -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.FullName 'stage-team' })
if (-not $builds) { Fail 'no build under dist/; run scripts/build-plugin/Build-Plugin.ps1 first' }
foreach ($root in $builds) {
    $platform = Split-Path (Split-Path $root) -Leaf
    "== $platform"
    foreach ($md in Get-ChildItem $root -Recurse -Filter *.md) {
        $text = [IO.File]::ReadAllText($md.FullName)
        $rel = $md.FullName.Substring($root.Length + 1) -replace '\\', '/'
        $noCode = [regex]::Replace($text, '(?s)```.*?```', '')
        # Templates hold placeholder links for the filled copy.
        if ($md.Name -like '*.template.md') { $noCode = '' }
        foreach ($m in [regex]::Matches($noCode, '\]\(([^)#\s]+)(#[^)]*)?\)')) {
            $target = $m.Groups[1].Value
            if ($target -match '^[a-z]+:' -or $target -match '^<') { continue }
            if (-not (Test-Path (Join-Path $md.DirectoryName $target))) { Fail "$rel links to missing $target" }
        }
        if ($budgets.ContainsKey($rel)) {
            $w = Words $text
            if ($w -gt $budgets[$rel]) { Fail "$rel has $w words (budget $($budgets[$rel]))" } else { "ok   $rel $w/$($budgets[$rel]) words" }
        }
        if ($md.Name -eq 'SKILL.md') {
            $fm = [regex]::Match($text, '(?s)^---\r?\n(.*?)\r?\n---')
            $keys = @([regex]::Matches($fm.Groups[1].Value, '(?m)^([A-Za-z_-]+):') | ForEach-Object { $_.Groups[1].Value })
            if (($keys | Sort-Object) -join ',' -ne 'description,name') { Fail "$rel frontmatter keys: $($keys -join ',')" }
            $name = [regex]::Match($fm.Groups[1].Value, '(?m)^name:\s*(\S+)').Groups[1].Value
            if ($name -ne $md.Directory.Name) { Fail "$rel name '$name' differs from folder" }
            $desc = [regex]::Match($fm.Groups[1].Value, '(?m)^description:\s*"?(.*?)"?\s*$').Groups[1].Value
            if ($desc.Length -gt 1024) { Fail "$rel description has $($desc.Length) characters" }
        }
    }
    foreach ($j in Get-ChildItem $root -Recurse -Filter *.json) {
        try { $obj = Get-Content -Raw -Encoding UTF8 $j.FullName | ConvertFrom-Json } catch { Fail "$($j.Name) does not parse"; continue }
        if ($platform -eq 'antigravity' -and $j.FullName -eq (Join-Path $root 'plugin.json')) {
            $extra = @($obj.PSObject.Properties.Name | Where-Object { $_ -notin $manifestKeys })
            if ($extra) { Fail "plugin.json has keys outside the schema: $($extra -join ', ')" }
        }
        if ($platform -eq 'claude' -and $j.FullName -eq (Join-Path $root '.claude-plugin\plugin.json')) {
            $extra = @($obj.PSObject.Properties.Name | Where-Object { $_ -notin $claudeKeys })
            if ($extra) { Fail ".claude-plugin/plugin.json has unexpected keys: $($extra -join ', ')" }
            if ($obj.name -ne 'stage-team') { Fail ".claude-plugin/plugin.json name is not stage-team" }
        }
    }
    foreach ($py in Get-ChildItem $root -Recurse -Filter *.py) {
        & python -c "import ast,sys; compile(open(sys.argv[1],encoding='utf-8').read(), sys.argv[1], 'exec', flags=ast.PyCF_ALLOW_TOP_LEVEL_AWAIT)" $py.FullName
        if ($LASTEXITCODE) { Fail "$($py.Name) does not compile" } else { "ok   $($py.Name) compiles" }
    }
}

"== shared playbook names no host mechanism"
$hostTerms = 'Agent tool', 'Workflow tool', 'Claude Desktop', 'start_session', 'CLAUDE_', 'run_workflow',
    'invoke_subagent', 'resumeFromRunId', 'Antigravity', 'Orchestrator', 'ultracode', 'SendMessage'
# cli-worker names its providers (Antigravity among them); only the playbook must stay host-neutral.
foreach ($f in Get-ChildItem (Join-Path $plugin 'shared\skills\stage-team') -Recurse -File) {
    $text = [IO.File]::ReadAllText($f.FullName)
    foreach ($t in $hostTerms) { if ($text.Contains($t)) { Fail "shared/$($f.Name) names '$t'" } }
}

"== runner cases"
& python (Join-Path $PSScriptRoot 'run_py_cases.py')
if ($LASTEXITCODE) { Fail 'runner cases' }
if (Get-Command node -ErrorAction SilentlyContinue) {
    "== Claude and built Codex runner cases"
    & node (Join-Path $PSScriptRoot 'run_js_cases.mjs')
    if ($LASTEXITCODE) { Fail 'Claude runner cases' }
} else { Fail 'node not found: Claude runner cases not run' }
"== Claude hooks"
& python (Join-Path $PSScriptRoot 'test_hooks.py')
if ($LASTEXITCODE) { Fail 'Claude hooks' }
"== cli-worker name guard"
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'Test-WorkerNameGuard.ps1')
if ($LASTEXITCODE) { Fail 'cli-worker name guard' }

if ($failures) { "$failures failure(s)" } else { 'all checks passed' }
exit $failures
