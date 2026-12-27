# Install the blood skill for coding agents: Claude Code, Codex CLI, OpenCode,
# Gemini CLI, Pi, and agy. Installs as 'blood-skill' so it does not shadow the
# 'blood' binary in skill listings.
# Usage: powershell -ExecutionPolicy Bypass -File install.ps1
#   [-Global] [-Project <dir>] [-Both] [-Agent claude,codex,...]
#   -Global            user scope (home skill directories)
#   -Project <dir>     project scope (defaults to the current directory)
#   -Both              global + project in one run
#   -Agent/-a NAMES    install only for the named agents (comma-separated,
#                      e.g. -Agent claude,codex); default: all agents.
#                      With no scope flag, -Global is the default.
# Agents: claude, codex, opencode, gemini, pi, agy
param(
    [switch]$Global,
    [string]$Project,
    [switch]$Both,
    [Alias("a")]
    [string[]]$Agent
)

$ErrorActionPreference = "Stop"
$skillSrc = Join-Path $PSScriptRoot "skills\blood-skill"
$name = "blood-skill"
$allAgents = @("claude", "codex", "opencode", "gemini", "pi", "agy")

if ($Both) { $Global = $true; $useProject = $true }
elseif ($Project -ne "") { $useProject = $true }
else { $Global = $true; $useProject = $false }

$selected = @()
foreach ($group in $Agent) {
    foreach ($one in ($group -split ",")) {
        $one = $one.Trim()
        if ($one -eq "") { continue }
        if ($allAgents -notcontains $one) {
            Write-Error "unknown agent: $one (valid: $($allAgents -join ', '))"
        }
        if ($selected -notcontains $one) { $selected += $one }
    }
}
if ($selected.Count -eq 0) { $selected = $allAgents }

# Skill directories per agent, from each harness's current discovery rules.
# claude: ~/.claude/skills | .claude/skills
# codex:  ~/.claude/skills + ~/.agents/skills | .agents/skills (repo root or parent)
# opencode: $XDG_CONFIG_HOME/opencode/skills | .opencode/skills (compat also reads ~/.claude, ~/.agents)
# gemini: ~/.gemini/skills | .gemini/skills
# pi:     ~/.agents/skills | .agents/skills
# agy:    reads .claude/skills, .agents/skills, .gemini/skills (workspace + home)
function Get-GlobalDirs([string]$agent) {
    $homeDir = if (Test-Path env:HOME) { $env:HOME } else { $env:USERPROFILE }
    $configHome = if (Test-Path env:XDG_CONFIG_HOME) { $env:XDG_CONFIG_HOME } else { Join-Path $homeDir ".config" }
    switch ($agent) {
        "claude"   { @((Join-Path $homeDir ".claude\skills")) }
        "codex"    { @((Join-Path $homeDir ".claude\skills"), (Join-Path $homeDir ".agents\skills")) }
        "opencode" { @((Join-Path $configHome "opencode\skills")) }
        "gemini"   { @((Join-Path $homeDir ".gemini\skills")) }
        "pi"       { @((Join-Path $homeDir ".agents\skills")) }
        "agy"      { @((Join-Path $homeDir ".claude\skills"), (Join-Path $homeDir ".agents\skills"), (Join-Path $homeDir ".gemini\skills")) }
    }
}
function Get-ProjectDirs([string]$agent) {
    switch ($agent) {
        "claude"   { @(".claude\skills") }
        "codex"    { @(".agents\skills") }
        "opencode" { @(".opencode\skills") }
        "gemini"   { @(".gemini\skills") }
        "pi"       { @(".agents\skills") }
        "agy"      { @(".claude\skills", ".agents\skills", ".gemini\skills") }
    }
}

$script:installed = @()
function Install-To([string]$dest) {
    if ($script:installed -contains $dest) { return }
    $script:installed += $dest
    $target = Join-Path $dest $name
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    if (Test-Path $target) { Remove-Item -Recurse -Force $target }
    Copy-Item -Recurse $skillSrc $target
    if (-not (Test-Path (Join-Path $target "SKILL.md"))) {
        throw "error: $target\SKILL.md missing after copy"
    }
    Write-Host "installed: $target"
}

if ($Global) {
    Write-Host "== global (user scope) =="
    foreach ($agent in $selected) {
        foreach ($dest in (Get-GlobalDirs $agent)) { Install-To $dest }
    }
}

if ($useProject) {
    if ($Project -eq "") { $Project = (Get-Location).Path }
    if (-not (Test-Path $Project)) {
        throw "error: project directory not found: $Project"
    }
    Write-Host "== project: $Project =="
    foreach ($agent in $selected) {
        foreach ($rel in (Get-ProjectDirs $agent)) { Install-To (Join-Path $Project $rel) }
    }
}

Write-Host "done ($($selected -join ', ')). restart your agent to pick up the '$name' skill."
