#Requires -Version 5.1
<#
.SYNOPSIS
  Keyed uninstall for Antigravity adapter toolkit artifacts.

.DESCRIPTION
  Removes only known toolkit-managed paths under InstallRoot (models ~/.gemini):
  - config/skills/<id> folders matching core/skills
  - config/skills/dev_persona
  - config/plugins/agent-dev-toolkit (GUARDRAILS)
  - managed entry id in config/skills.json
  - managed begin/end blocks in config/AGENTS.md and config/GEMINI.md
  - toolkit-managed files under config/hooks (hooks.json, guard scripts, GuardCommon.ps1, authorization-contract.json)

  Does not wipe InstallRoot, alien skills, or the legacy
  antigravity-ide/plugins bridge. Uses Resolve-InstallRoot (USERPROFILE guard).
#>

$script:AntigravityUninstallModuleDirectory = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($script:AntigravityUninstallModuleDirectory)) {
    $script:AntigravityUninstallModuleDirectory = Split-Path -Parent $MyInvocation.MyCommand.Path
}

$_antigravityUninstallLibDir = Join-Path (
    Split-Path -Parent (Split-Path -Parent $script:AntigravityUninstallModuleDirectory)
) (Join-Path 'scripts' '_lib')
if (-not (Get-Command -Name Assert-PathUnderInstallRootForDelete -ErrorAction SilentlyContinue)) {
    . (Join-Path $_antigravityUninstallLibDir 'Resolve-InstallRoot.ps1')
}
Remove-Variable -Name _antigravityUninstallLibDir -ErrorAction SilentlyContinue

$script:AntigravityUninstallMessage = @{
    InstallRootRequired = 'InstallRoot is required.'
    WhatIfOk            = 'Antigravity Uninstall-Toolkit: WhatIf - would remove {0} managed path(s) under {1}'
    RemovedOk           = 'Antigravity Uninstall-Toolkit: removed {0} managed path(s) under {1}'
    SkillsJsonUpdated   = 'Antigravity Uninstall-Toolkit: removed managed skills.json entry id={0}'
    ManagedBlockRemoved = 'Antigravity Uninstall-Toolkit: stripped managed block from {0}'
}

function Get-AntigravityUninstallRepoRoot {
    [CmdletBinding()]
    param()

    if (Get-Command -Name Get-AntigravityAdapterRepoRoot -ErrorAction SilentlyContinue) {
        return Get-AntigravityAdapterRepoRoot
    }

    return (Split-Path -Parent (Split-Path -Parent $script:AntigravityUninstallModuleDirectory))
}

function Get-AntigravityManagedSkillIds {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $RepoRoot
    )

    $coreSkillsRoot = Join-Path (
        Join-Path $RepoRoot $script:AntigravityPathConstant.CoreDirectoryName
    ) $script:AntigravityPathConstant.SkillsDirectoryName

    if (-not (Test-Path -LiteralPath $coreSkillsRoot)) {
        return @()
    }

    return @(
        Get-ChildItem -LiteralPath $coreSkillsRoot -Directory -Force |
            Select-Object -ExpandProperty Name
    )
}

function Remove-AntigravityPathIfPresent {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $Path,

        [Parameter(Mandatory = $true)]
        [string] $InstallRoot,

        [Parameter()]
        [switch] $WhatIf,

        [Parameter()]
        [switch] $Recurse
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return $false
    }

    $null = Assert-PathUnderInstallRootForDelete -CandidatePath $Path -InstallRoot $InstallRoot

    if ($WhatIf.IsPresent) {
        return $true
    }

    if ($Recurse.IsPresent) {
        Remove-Item -LiteralPath $Path -Recurse -Force
    }
    else {
        Remove-Item -LiteralPath $Path -Force
    }

    return $true
}

function Remove-AntigravityManagedSkillsJsonEntry {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $SkillsJsonPath,

        [Parameter(Mandatory = $true)]
        [string] $ManagedEntryId,

        [Parameter()]
        [switch] $WhatIf
    )

    if (-not (Test-Path -LiteralPath $SkillsJsonPath)) {
        return $false
    }

    $entriesProperty = $script:AntigravityAdapterConstant.SkillsJsonEntriesPropertyName
    $idProperty = $script:AntigravityAdapterConstant.SkillsJsonIdPropertyName

    try {
        $raw = Get-Content -LiteralPath $SkillsJsonPath -Raw -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace($raw)) {
            return $false
        }
        $skillsJson = $raw | ConvertFrom-Json -ErrorAction Stop
    }
    catch {
        return $false
    }

    if ($null -eq $skillsJson -or $null -eq $skillsJson.$entriesProperty) {
        return $false
    }

    $entries = @($skillsJson.$entriesProperty)
    $kept = @($entries | Where-Object {
            $null -eq $_ -or
            -not ($_.PSObject.Properties.Name -contains $idProperty) -or
            -not [string]::Equals([string]$_.$idProperty, $ManagedEntryId, [System.StringComparison]::OrdinalIgnoreCase)
        })

    if ($kept.Count -eq $entries.Count) {
        return $false
    }

    if ($WhatIf.IsPresent) {
        return $true
    }

    $skillsJson.$entriesProperty = @($kept)
    $json = $skillsJson | ConvertTo-Json -Depth 8
    $utf8 = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($SkillsJsonPath, $json + [Environment]::NewLine, $utf8)
    return $true
}

function Remove-AntigravityManagedMarkdownBlock {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $TargetPath,

        [Parameter()]
        [switch] $WhatIf
    )

    if (-not (Test-Path -LiteralPath $TargetPath)) {
        return $false
    }

    $existing = [System.IO.File]::ReadAllText($TargetPath)
    $begin = $script:AntigravityPathConstant.ManagedBlockBeginMarker
    $end = $script:AntigravityPathConstant.ManagedBlockEndMarker
    $pattern = '(?s)' + [regex]::Escape($begin) + '.*?' + [regex]::Escape($end) + '\r?\n?'

    if ($existing -notmatch $pattern) {
        return $false
    }

    if ($WhatIf.IsPresent) {
        return $true
    }

    $newContent = [regex]::Replace($existing, $pattern, '')
    $utf8 = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($TargetPath, $newContent, $utf8)
    return $true
}

function Invoke-AntigravityUninstallToolkit {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $InstallRoot,

        [Parameter()]
        [switch] $AllowUserHome,

        [Parameter()]
        [switch] $WhatIf
    )

    if ([string]::IsNullOrWhiteSpace($InstallRoot)) {
        throw $script:AntigravityUninstallMessage.InstallRootRequired
    }

    $repoRoot = Get-AntigravityUninstallRepoRoot
    $libDir = Join-Path (Join-Path $repoRoot 'scripts') '_lib'
    . (Join-Path $libDir 'Copy-ToolkitManagedTree.ps1')
    $resolvedInstallRoot = Resolve-AntigravityInstallRootPath -InstallRoot $InstallRoot -AllowUserHome:$AllowUserHome
$artifactHelper = Join-Path (Join-Path (Join-Path $repoRoot 'scripts') '_lib') 'ToolkitUninstallArtifacts.ps1'
    . $artifactHelper
    Start-ToolkitUninstallRecord -InstallRoot $resolvedInstallRoot -Adapter 'antigravity' -WhatIf:$WhatIf
    $mapped = Get-AntigravityMappedInstallPaths -ResolvedInstallRoot $resolvedInstallRoot
    $removedPaths = New-Object System.Collections.Generic.List[string]
    $wouldRemovePaths = New-Object System.Collections.Generic.List[string]
    $sep = [System.IO.Path]::DirectorySeparatorChar

    $managedId = $script:AntigravityAdapterConstant.ManagedSkillsJsonEntryId
    $skillsJsonTouched = Remove-AntigravityManagedSkillsJsonEntry -SkillsJsonPath $mapped.FixtureSkillsJsonPath -ManagedEntryId $managedId -WhatIf:$WhatIf
    if ($skillsJsonTouched) {
        $wouldRemovePaths.Add($mapped.FixtureSkillsJsonPath) | Out-Null
        if (-not $WhatIf.IsPresent) {
            $removedPaths.Add(($script:AntigravityUninstallMessage.SkillsJsonUpdated -f $managedId)) | Out-Null
        }
    }

    foreach ($mdPath in @($mapped.FixtureAgentsMdPath, $mapped.FixtureGeminiMdPath)) {
        $blockRemoved = Remove-AntigravityManagedMarkdownBlock -TargetPath $mdPath -WhatIf:$WhatIf
        if ($blockRemoved) {
            $wouldRemovePaths.Add($mdPath) | Out-Null
            if (-not $WhatIf.IsPresent) {
                $removedPaths.Add(($script:AntigravityUninstallMessage.ManagedBlockRemoved -f $mdPath)) | Out-Null
            }
        }
    }

    $skillAudit = Get-ToolkitManagedSkillsUninstallAudit -DestinationSkillsRoots @($mapped.FixtureSkillsPath)
    $managedSkillIds = @($skillAudit.SkillIds)
    $managedSkillResult = Remove-ToolkitManagedSkillsByInventory `
        -InstallRoot $resolvedInstallRoot `
        -DestinationSkillsRoots @($mapped.FixtureSkillsPath) `
        -SkillIds $managedSkillIds `
        -WhatIf:$WhatIf
    $preservedSkillPaths = @($managedSkillResult.PreservedPaths)

    $devPersonaDir = $mapped.FixtureDevPersonaDir
    if (Test-Path -LiteralPath $devPersonaDir -PathType Container) {
        $preservedSkillPaths += @($devPersonaDir)
    }

    $pluginDir = Join-Path $mapped.FixturePluginsPath $script:AntigravityPathConstant.ManagedPluginDirectoryName
    $wouldRemovePlugin = Remove-AntigravityPathIfPresent -Path $pluginDir -InstallRoot $resolvedInstallRoot -WhatIf:$WhatIf -Recurse
    if ($wouldRemovePlugin) {
        $wouldRemovePaths.Add($pluginDir) | Out-Null
        if (-not $WhatIf.IsPresent) {
            $removedPaths.Add($pluginDir) | Out-Null
        }
    }

    foreach ($hookFile in @($script:AntigravityPathConstant.SmokeExpectedHookFileNames)) {
        $hookPath = Join-Path $mapped.FixtureHooksPath $hookFile
        $wouldRemoveHook = Remove-AntigravityPathIfPresent -Path $hookPath -InstallRoot $resolvedInstallRoot -WhatIf:$WhatIf
        if ($wouldRemoveHook) {
            $wouldRemovePaths.Add($hookPath) | Out-Null
            if (-not $WhatIf.IsPresent) {
                $removedPaths.Add($hookPath) | Out-Null
            }
        }
    }

    # Explicitly never touch legacy bridge.
    $legacyBridgePath = Join-Path $resolvedInstallRoot ($script:AntigravityAdapterConstant.LegacyBridgeRelativePath -replace '/', $sep)
    $hooksPath = $mapped.FixtureHooksPath


    $artifactCleanup = Invoke-ToolkitUninstallArtifacts -Adapter 'antigravity' -InstallRoot $resolvedInstallRoot -RepoRoot $repoRoot -WhatIf:$WhatIf
    $pathCount = if ($WhatIf.IsPresent) {
        $wouldRemovePaths.Count + $managedSkillResult.RemovedPaths.Count
    }
    else {
        $removedPaths.Count + $managedSkillResult.RemovedPaths.Count
    }
    $pathCount += $artifactCleanup.RemovedPaths.Count
    $message = if ($WhatIf.IsPresent) {
        $script:AntigravityUninstallMessage.WhatIfOk -f $pathCount, $resolvedInstallRoot
    }
    else {
        $script:AntigravityUninstallMessage.RemovedOk -f $pathCount, $resolvedInstallRoot
    }
    if ($preservedSkillPaths.Count -gt 0) {
        $message = '{0}; skill paths preserved: {1}' -f $message, ($preservedSkillPaths -join ', ')
    }
    if ($skillAudit.Notes.Count -gt 0) { $message = '{0}; {1}' -f $message, ($skillAudit.Notes -join '; ') }

    return [PSCustomObject]@{
        Success         = ($artifactCleanup.Status -eq 'Complete')
        Implemented              = $true
        CommandName              = 'Uninstall-Toolkit'
        Status          = $artifactCleanup.Status
        IncompletePaths  = @($artifactCleanup.IncompletePaths)
        InstallRoot              = $resolvedInstallRoot
        RemovedPathCount         = $pathCount
        RemovedPaths             = $(if ($WhatIf.IsPresent) { @($wouldRemovePaths.ToArray()) + @($managedSkillResult.RemovedPaths) + @($artifactCleanup.RemovedPaths) } else { @($removedPaths.ToArray()) + @($managedSkillResult.RemovedPaths) + @($artifactCleanup.RemovedPaths) })
        PreservedPaths           = @($preservedSkillPaths)
        WhatIf                   = [bool]$WhatIf.IsPresent
        SmokeTargetsLegacyBridge = $false
        LegacyBridgePath         = $legacyBridgePath
        OfficialHooksPath        = $hooksPath
        Message                  = $message
        ExitCode        = $(if ($artifactCleanup.Status -eq 'Complete') { 0 } else { 1 })
    }
}
