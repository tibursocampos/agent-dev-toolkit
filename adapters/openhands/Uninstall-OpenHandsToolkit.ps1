#Requires -Version 5.1
<#
.SYNOPSIS
  Keyed uninstall for OpenHands adapter toolkit artifacts.

.DESCRIPTION
  Removes only known toolkit-managed paths under InstallRoot (core skill ids
  under .agents/skills, toolkit .openhands hooks JSON/script, .plugin/plugin.json,
  core/agents roster markdown). AGENTS.md is removed only when provenance confirms
  toolkit ownership. Operator-edited AGENTS.md is preserved. Preserves alien
  skills/hooks/plugin/agents files. Does not wipe InstallRoot or sdd/.
#>

$script:OpenHandsUninstallModuleDirectory = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($script:OpenHandsUninstallModuleDirectory)) {
    $script:OpenHandsUninstallModuleDirectory = Split-Path -Parent $MyInvocation.MyCommand.Path
}

$_openHandsUninstallLibDir = Join-Path (
    Split-Path -Parent (Split-Path -Parent $script:OpenHandsUninstallModuleDirectory)
) (Join-Path 'scripts' '_lib')
if (-not (Get-Command -Name Assert-PathUnderInstallRootForDelete -ErrorAction SilentlyContinue)) {
    . (Join-Path $_openHandsUninstallLibDir 'Resolve-InstallRoot.ps1')
}
Remove-Variable -Name _openHandsUninstallLibDir -ErrorAction SilentlyContinue

function Get-OpenHandsKnownToolkitArtifactPaths {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $RepoRoot,

        [Parameter(Mandatory = $true)]
        [PSCustomObject] $MappedPaths
    )

    $paths = New-Object System.Collections.Generic.List[string]

    $sourceSkillsRoot = Join-Path (Join-Path $RepoRoot $script:OpenHandsAdapterConstant.CoreDirectoryName) $script:OpenHandsAdapterConstant.SkillsDirectoryName
    if (Test-Path -LiteralPath $sourceSkillsRoot) {
        Get-ChildItem -LiteralPath $sourceSkillsRoot -Directory | ForEach-Object {
            try {
                $safeName = Assert-ToolkitManagedSkillName -SkillName $_.Name
            }
            catch {
                return
            }
            $candidate = Join-Path $MappedPaths.FixtureSkillsPath $safeName
            # Names-only manifests cannot authorize recursive deletion of skill contents.
        }
    }

    $sourceAgentsRoot = Get-ToolkitCoreAgentsRoot -RepoRoot $RepoRoot
    if (Test-Path -LiteralPath $sourceAgentsRoot) {
        Get-ChildItem -LiteralPath $sourceAgentsRoot -File | ForEach-Object {
            $candidate = Join-Path $MappedPaths.FixtureCustomAgentsPath $_.Name
            if (Test-Path -LiteralPath $candidate) {
                $paths.Add([System.IO.Path]::GetFullPath($candidate))
            }
        }
    }

    # .openhands/hooks.json is shared host configuration. Remove toolkit hook
    # commands while retaining operator properties and unrelated hook entries.

    $hooksScript = Join-Path $MappedPaths.FixtureHooksScriptsPath $script:OpenHandsAdapterConstant.HooksSessionStartScriptName
    if (Test-Path -LiteralPath $hooksScript) {
        $paths.Add([System.IO.Path]::GetFullPath($hooksScript))
    }

    foreach ($extraHook in @(
            $script:OpenHandsAdapterConstant.HooksGuardPreToolScriptName,
            $script:OpenHandsAdapterConstant.HooksGuardPreToolPs1Name,
            $script:OpenHandsAdapterConstant.SharedGuardCommonFileName,
            $script:OpenHandsAdapterConstant.SharedAuthorizationContractFileName
        )) {
        $extraPath = Join-Path $MappedPaths.FixtureHooksScriptsPath $extraHook
        if (Test-Path -LiteralPath $extraPath) {
            $paths.Add([System.IO.Path]::GetFullPath($extraPath))
        }
    }

    $pluginManifest = $MappedPaths.FixturePluginManifestPath
    if (Test-Path -LiteralPath $pluginManifest) {
        $paths.Add([System.IO.Path]::GetFullPath($pluginManifest))
    }

    return @($paths.ToArray())
}

function Remove-OpenHandsToolkitHooksFromConfig {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string] $Path,
        [Parameter(Mandatory = $true)][string] $InstallRoot,
        [switch] $WhatIf
    )

    # The shared config is retained, but its path must stay inside InstallRoot.
    # Validate before checking or reading it so a leaf/parent reparse point cannot
    # redirect either operation outside the adapter's resolved install boundary.
    $null = Assert-PathUnderInstallRootForDelete -CandidatePath $Path -InstallRoot $InstallRoot
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $true }
    $null = Assert-PathUnderInstallRootForDelete -CandidatePath $Path -InstallRoot $InstallRoot
    try { $payload = [System.IO.File]::ReadAllText($Path) | ConvertFrom-Json }
    catch { throw "OpenHands hooks configuration is invalid; refusing to alter it: $Path. $($_.Exception.Message)" }
    $managedCommands = @(
        [string]$script:OpenHandsAdapterConstant.HooksSessionStartCommandRelative,
        [string]$script:OpenHandsAdapterConstant.HooksGuardPreToolCommandRelative
    )
    $changed = $false
    foreach ($eventName in @($payload.PSObject.Properties.Name | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })) {
        $keptBlocks = New-Object System.Collections.Generic.List[object]
        foreach ($block in @($payload.$eventName)) {
            if ($null -eq $block -or $block.PSObject.Properties.Name -notcontains 'hooks') { $keptBlocks.Add($block); continue }
            $entries = @($block.hooks)
            $keptEntries = @($entries | Where-Object {
                $command = [string]$_.command
                -not ($managedCommands -contains $command)
            })
            if ($keptEntries.Count -lt $entries.Count) { $changed = $true }
            if ($keptEntries.Count -gt 0) { $block.hooks = $keptEntries; $keptBlocks.Add($block) }
        }
        if ($keptBlocks.Count -eq 0) { $payload.PSObject.Properties.Remove($eventName) }
        else { $payload.$eventName = @($keptBlocks.ToArray()) }
    }
    if ($changed -and -not $WhatIf.IsPresent) {
        # Recheck immediately before writing; a shared config can be replaced after
        # the initial read by a file symlink or a junction in one of its ancestors.
        $null = Assert-PathUnderInstallRootForDelete -CandidatePath $Path -InstallRoot $InstallRoot
        $utf8 = New-Object System.Text.UTF8Encoding $false
        [System.IO.File]::WriteAllText($Path, ($payload | ConvertTo-Json -Depth $script:OpenHandsAdapterConstant.JsonConvertDepthDeep), $utf8)
    }
    return $true
}

function Invoke-OpenHandsUninstallToolkit {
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
        throw $script:OpenHandsAdapterMessage.InstallRootRequired
    }

    $repoRoot = Get-OpenHandsAdapterRepoRoot
    Initialize-OpenHandsInstallRootResolver
    . (Join-Path (Join-Path (Join-Path $repoRoot 'scripts') '_lib') 'Copy-ToolkitManagedTree.ps1')
    . (Join-Path (Join-Path (Join-Path $repoRoot 'scripts') '_lib') 'ToolkitManagedPublishInventory.ps1')
    $resolvedInstallRoot = Resolve-InstallRoot -InstallRoot $InstallRoot -AllowUserHome:$AllowUserHome -RepoRoot $repoRoot
$artifactHelper = Join-Path (Join-Path (Join-Path $repoRoot 'scripts') '_lib') 'ToolkitUninstallArtifacts.ps1'
    . $artifactHelper
    Start-ToolkitUninstallRecord -InstallRoot $resolvedInstallRoot -Adapter 'openhands' -WhatIf:$WhatIf
    $mapped = Get-OpenHandsMappedInstallPaths -ResolvedInstallRoot $resolvedInstallRoot
    $hooksConfigPath = Join-Path $mapped.FixtureHooksPath $script:OpenHandsAdapterConstant.HooksJsonFileName
    $null = Remove-OpenHandsToolkitHooksFromConfig -Path $hooksConfigPath -InstallRoot $resolvedInstallRoot -WhatIf:$WhatIf
    $knownPaths = @(Get-OpenHandsKnownToolkitArtifactPaths -RepoRoot $repoRoot -MappedPaths $mapped)
    $skillAudit = Get-ToolkitManagedSkillsUninstallAudit -DestinationSkillsRoots @($mapped.FixtureSkillsPath)
    $managedSkillResult = Remove-ToolkitManagedSkillsByInventory `
        -InstallRoot $resolvedInstallRoot `
        -DestinationSkillsRoots @($mapped.FixtureSkillsPath) `
        -SkillIds @($skillAudit.SkillIds) `
        -WhatIf:$WhatIf
    $preservedSkillPaths = @($managedSkillResult.PreservedPaths)
    $routerNotes = New-Object System.Collections.Generic.List[string]

    $agentsPath = $mapped.FixtureProjectAgentsPath
    $routerRemoveResult = Remove-ToolkitManagedWholeFileRouterIfOwned `
        -InstallRoot $resolvedInstallRoot `
        -RelativePath $script:OpenHandsAdapterConstant.OfficialAgentsFileName `
        -CurrentFilePath $agentsPath `
        -ResolveExpectedPublishContent { Get-OpenHandsAgentsMdPublishContent -InstallRoot $resolvedInstallRoot -AllowUserHome:$AllowUserHome } `
        -WhatIf:$WhatIf
    if ($routerRemoveResult.Removed) {
        $knownPaths = @($knownPaths | Where-Object { -not [string]::Equals($_, [System.IO.Path]::GetFullPath($agentsPath), [System.StringComparison]::OrdinalIgnoreCase) })
    }
    elseif ($routerRemoveResult.Preserved -and -not [string]::IsNullOrWhiteSpace($routerRemoveResult.Message)) {
        $routerNotes.Add([string]$routerRemoveResult.Message) | Out-Null
    }

    foreach ($path in $knownPaths) {
        if (Test-Path -LiteralPath $path) {
            $null = Assert-PathUnderInstallRootForDelete -CandidatePath $path -InstallRoot $resolvedInstallRoot
        }
    }

    if ($WhatIf.IsPresent) {
        $artifactCleanup = Invoke-ToolkitUninstallArtifacts -Adapter 'openhands' -InstallRoot $resolvedInstallRoot -RepoRoot $repoRoot -WhatIf:$WhatIf
        $wouldRemoveCount = $knownPaths.Count + $managedSkillResult.RemovedPaths.Count + $artifactCleanup.RemovedPaths.Count

        if ($routerRemoveResult.WouldRemove) {
            $wouldRemoveCount += 1
        }
        $message = if ($wouldRemoveCount -eq 0 -and $routerNotes.Count -eq 0) {
            ($script:OpenHandsAdapterMessage.UninstallNothingFound -f $resolvedInstallRoot)
        }
        else {
            ($script:OpenHandsAdapterMessage.UninstallWhatIfOk -f $wouldRemoveCount, $resolvedInstallRoot)
        }
        if ($routerNotes.Count -gt 0) {
            $message = '{0}; {1}' -f $message, ($routerNotes -join '; ')
        }
        if ($preservedSkillPaths.Count -gt 0) { $message = '{0}; skill paths preserved: {1}' -f $message, ($preservedSkillPaths -join ', ') }
        if ($skillAudit.Notes.Count -gt 0) { $message = '{0}; {1}' -f $message, ($skillAudit.Notes -join '; ') }

        $whatIfPaths = @($knownPaths) + @($managedSkillResult.RemovedPaths)
        $whatIfPaths += @($artifactCleanup.RemovedPaths)
        if ($routerRemoveResult.WouldRemove) {
            $whatIfPaths += @([System.IO.Path]::GetFullPath($agentsPath))
        }

        return [PSCustomObject]@{
            Success         = ($artifactCleanup.Status -eq 'Complete')
            Implemented  = $true
            CommandName  = 'Uninstall-Toolkit'
        Status          = $artifactCleanup.Status
        IncompletePaths  = @($artifactCleanup.IncompletePaths)
            WhatIf       = $true
            InstallRoot  = $resolvedInstallRoot
            RemovedPaths = @($whatIfPaths)
            PreservedPaths = @($preservedSkillPaths)
            RemovedCount = $wouldRemoveCount
            Message      = $message
            ExitCode        = $(if ($artifactCleanup.Status -eq 'Complete') { 0 } else { 1 })
        }
    }

    $removed = New-Object System.Collections.Generic.List[string]
    foreach ($path in $knownPaths) {
        if (-not (Test-Path -LiteralPath $path)) {
            continue
        }

        $null = Assert-PathUnderInstallRootForDelete -CandidatePath $path -InstallRoot $resolvedInstallRoot
        Remove-Item -LiteralPath $path -Recurse -Force
        $removed.Add($path)
    }

    $artifactCleanup = Invoke-ToolkitUninstallArtifacts -Adapter 'openhands' -InstallRoot $resolvedInstallRoot -RepoRoot $repoRoot

    $removedArray = @($removed.ToArray()) + @($managedSkillResult.RemovedPaths) + @($artifactCleanup.RemovedPaths)
    if ($routerRemoveResult.Removed) {
        $removedArray += @([System.IO.Path]::GetFullPath($agentsPath))
    }
    $message = if ($removedArray.Count -eq 0 -and $routerNotes.Count -eq 0) {
        ($script:OpenHandsAdapterMessage.UninstallNothingFound -f $resolvedInstallRoot)
    }
    else {
        ($script:OpenHandsAdapterMessage.UninstallOk -f $removedArray.Count, $resolvedInstallRoot)
    }
    if ($routerNotes.Count -gt 0) {
        $message = '{0}; {1}' -f $message, ($routerNotes -join '; ')
    }
    if ($preservedSkillPaths.Count -gt 0) { $message = '{0}; skill paths preserved: {1}' -f $message, ($preservedSkillPaths -join ', ') }
    if ($skillAudit.Notes.Count -gt 0) { $message = '{0}; {1}' -f $message, ($skillAudit.Notes -join '; ') }

    return [PSCustomObject]@{
        Success         = ($artifactCleanup.Status -eq 'Complete')
        Implemented  = $true
        CommandName  = 'Uninstall-Toolkit'
        Status          = $artifactCleanup.Status
        IncompletePaths  = @($artifactCleanup.IncompletePaths)
        WhatIf       = $false
        InstallRoot  = $resolvedInstallRoot
        RemovedPaths = $removedArray
        PreservedPaths = @($preservedSkillPaths)
        RemovedCount = $removedArray.Count
        Message      = $message
        ExitCode        = $(if ($artifactCleanup.Status -eq 'Complete') { 0 } else { 1 })
    }
}
