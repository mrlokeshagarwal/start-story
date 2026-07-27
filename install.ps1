<#
.SYNOPSIS
    Installs the start-story skill into a Cursor (or compatible) skills folder.

.DESCRIPTION
    Copies the skill definition, scripts, and profiles into the target skills
    directory and registers the /start-story slash command. Existing files are
    overwritten, but nothing is deleted - your config.json and any private
    profiles stay untouched.

.EXAMPLE
    ./install.ps1

.EXAMPLE
    ./install.ps1 -SkillsRoot "$HOME/.claude/skills" -CommandsRoot "$HOME/.claude/commands"
#>
param(
    [string]$SkillsRoot = "$env:USERPROFILE\.cursor\skills",
    [string]$CommandsRoot = "$env:USERPROFILE\.cursor\commands",
    [switch]$WhatIf
)

$ErrorActionPreference = "Stop"

$source = $PSScriptRoot
$target = Join-Path $SkillsRoot "start-story"

$items = @(
    "SKILL.md",
    "setup.md",
    "reference.md",
    "config.example.json",
    "scripts",
    "profiles"
)

Write-Host "Installing start-story"
Write-Host "  from: $source"
Write-Host "  to:   $target"

if ($WhatIf) {
    Write-Host "  (dry run - nothing written)"
}
else {
    New-Item -ItemType Directory -Path $target -Force | Out-Null
    foreach ($item in $items) {
        Copy-Item -Path (Join-Path $source $item) -Destination $target -Recurse -Force
    }

    New-Item -ItemType Directory -Path $CommandsRoot -Force | Out-Null
    Copy-Item -Path (Join-Path $source "commands\start-story.md") -Destination $CommandsRoot -Force
}

$config = Join-Path $target "config.json"
Write-Host ""
if (Test-Path $config) {
    Write-Host "Existing config.json kept at $config"
}
else {
    Write-Host "Next step: copy config.example.json to config.json and fill in your"
    Write-Host "organization, project, and repos. See setup.md."
}
Write-Host "Then run /start-story <work-item-id> in Cursor."
