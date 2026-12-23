#Requires -Version 5.1
# Tests:
#   Should_RejectInstructionFileNames_When_CoreSkillsChanged
# Hosts that load AGENTS.md, agent.md or CLAUDE.md as instruction files match those names case-insensitively
# on case-insensitive filesystems. A core skill file with one of these names would be read as a router file,
# so the check rejects any such name under core/skills, whatever its case.
$ErrorActionPreference = 'Stop'

$scriptDir = $PSScriptRoot
$scriptsRoot = Split-Path -Parent $scriptDir
. (Join-Path $scriptsRoot '_lib\Get-ToolkitRepoRoot.ps1')
$repoRoot = Get-ToolkitRepoRoot -FromPath $scriptDir

function Write-Pass { param([string] $TestName) Write-Host ("{0}: PASS" -f $TestName) }
function Write-Fail { param([string] $TestName, [string] $Reason) Write-Error ("{0}: FAIL - {1}" -f $TestName, $Reason); exit 1 }

$reservedFileNames = @('agents.md', 'agent.md', 'claude.md')

$n = 'Should_RejectInstructionFileNames_When_CoreSkillsChanged'
$coreSkillsRoot = Join-Path $repoRoot 'core\skills'
$files = @(Get-ChildItem -LiteralPath $coreSkillsRoot -Recurse -File)
if ($files.Count -eq 0) { Write-Fail $n 'no core skill files found' }
foreach ($file in $files) {
    if ($reservedFileNames -contains $file.Name.ToLowerInvariant()) {
        $relative = $file.FullName.Substring($repoRoot.Length).TrimStart('\', '/')
        Write-Fail $n ("{0} matches a host instruction file name case-insensitively; rename it" -f $relative)
    }
}
Write-Pass $n

Write-Host 'Assert-SkillInstructionFileNames: ALL PASS'
exit 0
