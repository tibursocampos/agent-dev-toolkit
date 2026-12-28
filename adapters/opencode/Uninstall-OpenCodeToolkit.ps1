#Requires -Version 5.1
<#
.SYNOPSIS
  Keyed uninstall for OpenCode adapter toolkit artifacts.

.DESCRIPTION
  Removes only known toolkit-managed paths under InstallRoot:
  - skills/<id> folders that match core/skills (including _shared)
  - AGENTS.md at InstallRoot root (Publish-Router target) when provenance confirms toolkit ownership
    (.toolkit-managed-publish.json sha256, or legacy hash match to core/router publish)
  - plugins/agent-dev-toolkit-marker.js; preserve shared plugins/authorization-contract.json (Decision A Publish-Hooks)

  Operator-edited or drifted AGENTS.md is preserved.

  Does not wipe InstallRoot, skills/, plugins/, or alien files (RN07 / CU03).
  Uses Resolve-InstallRoot (USERPROFILE guard; -AllowUserHome opt-in).
#>

$script:OpenCodeUninstallModuleDirectory = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($script:OpenCodeUninstallModuleDirectory)) {
    $script:OpenCodeUninstallModuleDirectory = Split-Path -Parent $MyInvocation.MyCommand.Path
}

$_opencodeUninstallLibDir = Join-Path (
    Split-Path -Parent (Split-Path -Parent $script:OpenCodeUninstallModuleDirectory)
) (Join-Path 'scripts' '_lib')
if (-not (Get-Command -Name Assert-PathUnderInstallRootForDelete -ErrorAction SilentlyContinue)) {
    . (Join-Path $_opencodeUninstallLibDir 'Resolve-InstallRoot.ps1')
}
Remove-Variable -Name _opencodeUninstallLibDir -ErrorAction SilentlyContinue

function Get-OpenCodeUninstallRepoRoot {
    [CmdletBinding()]
    param()

    if (Get-Command -Name Get-OpenCodeAdapterRepoRoot -ErrorAction SilentlyContinue) {
        return Get-OpenCodeAdapterRepoRoot
    }

    return (Split-Path -Parent (Split-Path -Parent $script:OpenCodeUninstallModuleDirectory))
}

function Get-OpenCodeManagedSkillIds {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $RepoRoot
    )

    $coreSkillsRoot = Join-Path (
        Join-Path $RepoRoot $script:OpenCodePathConstant.CoreDirectoryName
    ) $script:OpenCodePathConstant.SkillsDirectoryName

    if (-not (Test-Path -LiteralPath $coreSkillsRoot)) {
        return @()
    }

    return @(
        Get-ChildItem -LiteralPath $coreSkillsRoot -Directory -Force |
            Select-Object -ExpandProperty Name
    )
}

function Remove-OpenCodePathIfPresent {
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

function Invoke-OpenCodeUninstallToolkit {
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
        throw $script:OpenCodeUninstallMessage.InstallRootRequired
    }

    $repoRoot = Get-OpenCodeUninstallRepoRoot
    $libDir = Join-Path (Join-Path $repoRoot 'scripts') '_lib'
    . (Join-Path $libDir 'Resolve-InstallRoot.ps1')
    . (Join-Path $libDir 'Copy-ToolkitManagedTree.ps1')
    . (Join-Path $libDir 'ToolkitManagedPublishInventory.ps1')

    $resolvedInstallRoot = Resolve-InstallRoot -InstallRoot $InstallRoot -AllowUserHome:$AllowUserHome -RepoRoot $repoRoot
$artifactHelper = Join-Path (Join-Path (Join-Path $repoRoot 'scripts') '_lib') 'ToolkitUninstallArtifacts.ps1'
    . $artifactHelper
    Start-ToolkitUninstallRecord -InstallRoot $resolvedInstallRoot -Adapter 'opencode' -WhatIf:$WhatIf
    $removedPaths = New-Object System.Collections.Generic.List[string]
    $wouldRemovePaths = New-Object System.Collections.Generic.List[string]
    $routerNotes = New-Object System.Collections.Generic.List[string]

    $skillsRoot = Join-Path $resolvedInstallRoot $script:OpenCodePathConstant.SkillsDirectoryName
    $skillAudit = Get-ToolkitManagedSkillsUninstallAudit -DestinationSkillsRoots @($skillsRoot)
    $managedSkillIds = @($skillAudit.SkillIds)
    $managedSkillResult = Remove-ToolkitManagedSkillsByInventory `
        -InstallRoot $resolvedInstallRoot `
        -DestinationSkillsRoots @($skillsRoot) `
        -SkillIds $managedSkillIds `
        -WhatIf:$WhatIf
    $preservedSkillPaths = @($managedSkillResult.PreservedPaths)

    $agentsPath = Join-Path $resolvedInstallRoot $script:OpenCodePathConstant.AgentsFileName
    $routerRemoveResult = Remove-ToolkitManagedWholeFileRouterIfOwned `
        -InstallRoot $resolvedInstallRoot `
        -RelativePath $script:OpenCodePathConstant.AgentsFileName `
        -CurrentFilePath $agentsPath `
        -ResolveExpectedPublishContent { Get-OpenCodeRouterPublishContent -InstallRoot $resolvedInstallRoot -AllowUserHome:$AllowUserHome } `
        -WhatIf:$WhatIf
    if ($routerRemoveResult.Removed -or $routerRemoveResult.WouldRemove) {
        $wouldRemovePaths.Add($agentsPath) | Out-Null
        if ($routerRemoveResult.Removed) {
            $removedPaths.Add($agentsPath) | Out-Null
        }
    }
    elseif ($routerRemoveResult.Preserved -and -not [string]::IsNullOrWhiteSpace($routerRemoveResult.Message)) {
        $routerNotes.Add([string]$routerRemoveResult.Message) | Out-Null
    }

    $pluginMarkerPath = Join-Path (
        Join-Path $resolvedInstallRoot $script:OpenCodePathConstant.PluginsDirectoryName
    ) $script:OpenCodePathConstant.PluginMarkerFileName
    $wouldRemovePlugin = Remove-OpenCodePathIfPresent -Path $pluginMarkerPath -InstallRoot $resolvedInstallRoot -WhatIf:$WhatIf
    if ($wouldRemovePlugin) {
        $wouldRemovePaths.Add($pluginMarkerPath) | Out-Null
        if (-not $WhatIf.IsPresent) {
            $removedPaths.Add($pluginMarkerPath) | Out-Null
        }
    }

    $pluginContractPath = Join-Path (
        Join-Path $resolvedInstallRoot $script:OpenCodePathConstant.PluginsDirectoryName
    ) $script:OpenCodePathConstant.SharedAuthorizationContractFileName
    # The authorization contract is shared plugin configuration and remains
    # useful to the adapter after uninstall. Preserve operator-added keys too.
    if (-not $WhatIf.IsPresent -and (Get-Command -Name Remove-ToolkitManagedPublishInventoryEntries -ErrorAction SilentlyContinue)) {
        $contractRelativePath = $script:OpenCodePathConstant.PluginsDirectoryName + '/' + $script:OpenCodePathConstant.SharedAuthorizationContractFileName
        $null = Remove-ToolkitManagedPublishInventoryEntries -InstallRoot $resolvedInstallRoot -RelativePaths @($contractRelativePath)
    }

    $sourceAgentsRoot = Get-ToolkitCoreAgentsRoot -RepoRoot $repoRoot
    $customAgentsRoot = Join-Path $resolvedInstallRoot $script:OpenCodePathConstant.CustomAgentsDirectoryName
    if (Test-Path -LiteralPath $sourceAgentsRoot) {
        Get-ChildItem -LiteralPath $sourceAgentsRoot -File | ForEach-Object {
            $candidate = Join-Path $customAgentsRoot $_.Name
            $wouldRemoveAgent = Remove-OpenCodePathIfPresent -Path $candidate -InstallRoot $resolvedInstallRoot -WhatIf:$WhatIf
            if ($wouldRemoveAgent) {
                $wouldRemovePaths.Add($candidate) | Out-Null
                if (-not $WhatIf.IsPresent) {
                    $removedPaths.Add($candidate) | Out-Null
                }
            }
        }
    }


    $artifactCleanup = Invoke-ToolkitUninstallArtifacts -Adapter 'opencode' -InstallRoot $resolvedInstallRoot -RepoRoot $repoRoot -WhatIf:$WhatIf
    $pathCount = if ($WhatIf.IsPresent) {
        $wouldRemovePaths.Count + $managedSkillResult.RemovedPaths.Count
    }
    else {
        $removedPaths.Count + $managedSkillResult.RemovedPaths.Count
    }
    $pathCount += $artifactCleanup.RemovedPaths.Count
    $message = if ($WhatIf.IsPresent) {
        $script:OpenCodeUninstallMessage.WhatIfOk -f $pathCount, $resolvedInstallRoot
    }
    else {
        $script:OpenCodeUninstallMessage.RemovedOk -f $pathCount, $resolvedInstallRoot
    }
    if ($routerNotes.Count -gt 0) {
        $message = '{0}; {1}' -f $message, ($routerNotes -join '; ')
    }
    if ($preservedSkillPaths.Count -gt 0) {
        $message = '{0}; skill paths preserved: {1}' -f $message, ($preservedSkillPaths -join ', ')
    }
    if ($skillAudit.Notes.Count -gt 0) { $message = '{0}; {1}' -f $message, ($skillAudit.Notes -join '; ') }

    return [PSCustomObject]@{
        Success         = ($artifactCleanup.Status -eq 'Complete')
        Implemented         = $true
        CommandName         = 'Uninstall-Toolkit'
        Status          = $artifactCleanup.Status
        IncompletePaths  = @($artifactCleanup.IncompletePaths)
        WhatIf              = [bool]$WhatIf.IsPresent
        InstallRoot         = $resolvedInstallRoot
        RemovedCount        = $pathCount
        RemovedPaths        = $(if ($WhatIf.IsPresent) { @($wouldRemovePaths.ToArray()) + @($managedSkillResult.RemovedPaths) + @($artifactCleanup.RemovedPaths) } else { @($removedPaths.ToArray()) + @($managedSkillResult.RemovedPaths) + @($artifactCleanup.RemovedPaths) })
        PreservedPaths      = @($preservedSkillPaths)
        ManagedSkillIds     = @($managedSkillIds)
        KeyedOnly           = $true
        WholesaleWipe       = $false
        Message             = $message
        ExitCode        = $(if ($artifactCleanup.Status -eq 'Complete') { 0 } else { 1 })
    }
}
