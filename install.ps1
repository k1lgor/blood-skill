# Run Get-Help ./install.ps1 for parameters. Default: global, all agents.
param(
    [switch]$Global,
    [string]$Project,
    [switch]$Both,
    [Alias("a")][string[]]$Agent,
    [switch]$ListAgents,
    [switch]$Detect,
    [switch]$DryRun,
    [switch]$Uninstall,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
$catalog = Import-Csv -LiteralPath (Join-Path $PSScriptRoot 'agents.csv')
if ($ListAgents) {
    $catalog | Select-Object name, aliases
    return
}
$src = Join-Path $PSScriptRoot 'skills/blood-skill'
if (!(Test-Path -LiteralPath "$src/SKILL.md" -PathType Leaf)) { throw "Missing source: $src" }
$homeDir = if ($env:HOME) { $env:HOME } else { $env:USERPROFILE }
$config = if ($env:XDG_CONFIG_HOME) { $env:XDG_CONFIG_HOME } else { Join-Path $homeDir '.config' }
function Get-UserPath($relative) {
    if ($relative.StartsWith('xdg/')) { return Join-Path $config $relative.Substring(4) }
    return Join-Path $homeDir $relative
}

$useProject = $Both -or $PSBoundParameters.ContainsKey('Project')
if ($Both -or !$useProject) { $Global = $true }
if ($useProject) {
    if (!$PSBoundParameters.ContainsKey('Project')) { $Project = '.' }
    if (!(Test-Path -LiteralPath $Project -PathType Container)) { throw "Invalid project: $Project" }
    $Project = (Get-Item -LiteralPath $Project -Force).FullName
}

$selected = $catalog
if ($PSBoundParameters.ContainsKey('Agent')) {
    if ($Detect -or !$Agent) { throw 'Supply agent names or use -Detect alone' }
    $selected = foreach ($group in $Agent) {
        foreach ($value in ($group -split ',')) {
            $key = $value.Trim()
            $entry = $catalog | Where-Object { $_.name -eq $key -or ($_.aliases -split '\|') -contains $key }
            if (!$key -or !$entry) { throw "Unknown agent: $key (see -ListAgents)" }
            $entry
        }
    }
} elseif ($Detect) {
    $selected = foreach ($entry in $catalog) {
        if (!$entry.command) { continue }
        if ((Get-Command $entry.command -CommandType Application -ErrorAction SilentlyContinue) -or
            (Test-Path -LiteralPath (Get-UserPath $entry.config) -PathType Container)) {
            Write-Host "detected: $($entry.name)"
            $entry
        }
    }
    if (!$selected) { throw 'No agents detected' }
}

function Get-SkillManifest($path) {
    # Expand Windows short names before slicing relative paths from FullName.
    $path = (Get-Item -LiteralPath $path -Force).FullName
    foreach ($item in (Get-ChildItem -LiteralPath $path -Recurse -Force)) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Link in $path" }
        $hash = if (!$item.PSIsContainer) { (Get-FileHash -LiteralPath $item.FullName).Hash }
        "$($item.FullName.Substring($path.Length)) $hash"
    }
}

$sourceFiles = Get-SkillManifest $src
$seen = @{}
function Install-Skill($base) {
    $parent = Join-Path $base 'skills'
    $target = Join-Path $parent 'blood-skill'
    if ($seen.ContainsKey($target)) { return }
    $seen[$target] = $true
    foreach ($path in @($base, $parent)) {
        $item = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Link: $path" }
    }
    $existing = Get-Item -LiteralPath $target -Force -ErrorAction SilentlyContinue
    if ($existing) {
        if (!$existing.PSIsContainer -or ($existing.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            $existing.FullName -eq $src) { throw "Unsafe destination: $target" }
        $different = Compare-Object $sourceFiles @(Get-SkillManifest $target) -CaseSensitive
        if ($different -and !$Force) { throw "Different contents: $target (inspect before -Force)" }
        if (!$different -and !$Uninstall) { Write-Host "unchanged: $target"; return }
    } elseif ($Uninstall) {
        Write-Host "absent: $target"
        return
    }
    if ($Uninstall) {
        if (!(Select-String -LiteralPath "$target/SKILL.md" -Pattern '^name: blood-skill$' -Quiet)) {
            throw "Unrecognized skill: $target"
        }
        Write-Host "uninstall: $target"
        if (!$DryRun) { Remove-Item -LiteralPath $target -Recurse -Force }
        return
    }
    Write-Host "install: $target"
    if ($DryRun) { return }
    $tmp = Join-Path $parent ('.blood-skill.' + [guid]::NewGuid())
    $backup = Join-Path $tmp 'old'
    $stage = Join-Path $tmp 'new'
    [IO.Directory]::CreateDirectory($tmp) | Out-Null
    try {
        Copy-Item -LiteralPath $src -Destination $stage -Recurse -Force
        if (Compare-Object $sourceFiles @(Get-SkillManifest $stage) -CaseSensitive) {
            throw "Incomplete copy: $stage"
        }
        if ($existing) { [IO.Directory]::Move($target, $backup) }
        try { [IO.Directory]::Move($stage, $target) }
        catch {
            if ($existing) { [IO.Directory]::Move($backup, $target) }
            throw
        }
        if ($existing) { Remove-Item -LiteralPath $backup -Force -Recurse }
    } finally {
        if (!(Test-Path -LiteralPath $backup)) { Remove-Item -LiteralPath $tmp -Recurse -Force }
    }
}

foreach ($entry in $selected) {
    if ($Global) {
        if ($entry.global -eq '.gemini/config') {
            $gemini = Get-Item -LiteralPath (Get-UserPath '.gemini') -Force -ErrorAction SilentlyContinue
            if ($gemini.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Link: $gemini" }
        }
        Install-Skill (Get-UserPath $entry.global)
    }
    if ($useProject) { Install-Skill (Join-Path $Project $entry.project) }
}
