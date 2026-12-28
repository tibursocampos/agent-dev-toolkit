#Requires -Version 5.1
<#
.SYNOPSIS
  Helpers for Codex Publish-Skills (plugin.json + copy core/skills + placeholders).
#>

$script:CodexAdapterModuleDirectory = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($script:CodexAdapterModuleDirectory)) {
    $script:CodexAdapterModuleDirectory = Split-Path -Parent $MyInvocation.MyCommand.Path
}

# Load shared managed-tree helpers at script scope (dotsource inside a function
# would define commands only in that function's local scope).
$_codexToolkitLibDirectory = Join-Path (
    Split-Path -Parent (Split-Path -Parent $script:CodexAdapterModuleDirectory)
) (Join-Path 'scripts' '_lib')
. (Join-Path $_codexToolkitLibDirectory 'Copy-ToolkitManagedTree.ps1')
. (Join-Path $_codexToolkitLibDirectory 'ToolkitVersion.ps1')
Remove-Variable -Name _codexToolkitLibDirectory -ErrorAction SilentlyContinue
. (Join-Path $script:CodexAdapterModuleDirectory '../_shared/MdcReferenceRewrite.ps1')

function Get-CodexPublishAdapterRepoRoot {
    [CmdletBinding()]
    param()

    return (Split-Path -Parent (Split-Path -Parent $script:CodexAdapterModuleDirectory))
}

function Get-CodexNormalizedForwardSlashPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $Path
    )

    $full = [System.IO.Path]::GetFullPath($Path)
    return ($full -replace '\\', $script:CodexPathConstant.PathSeparatorForwardSlash)
}

function Test-CodexIsLiveOfficialInstallRoot {
    <#
    .SYNOPSIS
      True when ResolvedInstallRoot is the live official ~/.codex home and -AllowUserHome is set.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $ResolvedInstallRoot,

        [Parameter()]
        [switch] $AllowUserHome
    )

    if (-not $AllowUserHome.IsPresent) {
        return $false
    }

    $userHome = [Environment]::GetFolderPath('UserProfile')
    if ([string]::IsNullOrWhiteSpace($userHome)) {
        return $false
    }

    $officialCodexHome = Join-Path $userHome $script:CodexPathConstant.OfficialCodexHomeRelativePath
    $installFull = Get-CodexNormalizedForwardSlashPath -Path $ResolvedInstallRoot
    $officialFull = Get-CodexNormalizedForwardSlashPath -Path $officialCodexHome
    return [string]::Equals($installFull, $officialFull, [System.StringComparison]::OrdinalIgnoreCase)
}

function Resolve-CodexUserSkillsRoot {
    <#
    .SYNOPSIS
      Resolve USER-scope skills destination (fixture vs live ~/.agents/skills).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $ResolvedInstallRoot,

        [Parameter()]
        [switch] $AllowUserHome
    )

    $relative = $script:CodexPathConstant.UserSkillsRelativePath -replace '/', [System.IO.Path]::DirectorySeparatorChar
    if (Test-CodexIsLiveOfficialInstallRoot -ResolvedInstallRoot $ResolvedInstallRoot -AllowUserHome:$AllowUserHome) {
        $userHome = [Environment]::GetFolderPath('UserProfile')
        if ([string]::IsNullOrWhiteSpace($userHome)) {
            throw $script:CodexPublishMessage.LiveUserScopeRequiresAllowUserHome
        }

        return [System.IO.Path]::GetFullPath((Join-Path $userHome $relative))
    }

    return [System.IO.Path]::GetFullPath((Join-Path $ResolvedInstallRoot $relative))
}

function Resolve-CodexUserSkillsContainmentRoot {
    <#
    .SYNOPSIS
      Containment root for managed publish/delete of USER-scope skills.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $ResolvedInstallRoot,

        [Parameter()]
        [switch] $AllowUserHome
    )

    if (Test-CodexIsLiveOfficialInstallRoot -ResolvedInstallRoot $ResolvedInstallRoot -AllowUserHome:$AllowUserHome) {
        $userHome = [Environment]::GetFolderPath('UserProfile')
        if ([string]::IsNullOrWhiteSpace($userHome)) {
            throw $script:CodexPublishMessage.LiveUserScopeRequiresAllowUserHome
        }

        return [System.IO.Path]::GetFullPath($userHome)
    }

    return [System.IO.Path]::GetFullPath($ResolvedInstallRoot)
}

function Get-CodexPlaceholderMap {
    <#
    .SYNOPSIS
      Build placeholder map for a skills publish destination.

    .DESCRIPTION
      TOOLKIT_ROOT is the parent of PublishedSkillsRoot (plugin root, InstallRoot for
      home skills, or .agents for USER-scope), so {{TOOLKIT_ROOT}}/skills/_shared
      resolves beside the published skills tree.
      SDD_ROOT and GUARDRAILS_PATH stay under product InstallRoot (sdd/, rules/).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $InstallRoot,

        [Parameter(Mandatory = $true)]
        [string] $PublishedSkillsRoot
    )

    $toolkitRootPath = Split-Path -Parent $PublishedSkillsRoot
    if ([string]::IsNullOrWhiteSpace($toolkitRootPath)) {
        $toolkitRootPath = $PublishedSkillsRoot
    }

    $toolkitRoot = Get-CodexNormalizedForwardSlashPath -Path $toolkitRootPath
    $sddRoot = Get-CodexNormalizedForwardSlashPath -Path (Join-Path $InstallRoot $script:CodexPathConstant.SddDirectoryName)
    $rulesRoot = Get-CodexNormalizedForwardSlashPath -Path (Join-Path $InstallRoot $script:CodexPathConstant.RulesDirectoryName)
    $guardrailsPath = "$rulesRoot/$($script:CodexPathConstant.GuardrailsFileName)"
    $rulesPrefix = $script:CodexPathConstant.PlaceholderToolkitRoot + '/rules/'

    # Resolve the longer rule prefix before resolving the skills root token.
    return [ordered]@{
        ($rulesPrefix)                                       = "$rulesRoot/"
        ($script:CodexPathConstant.PlaceholderToolkitRoot)    = $toolkitRoot
        ($script:CodexPathConstant.PlaceholderSddRoot)        = $sddRoot
        ($script:CodexPathConstant.PlaceholderGuardrailsPath) = $guardrailsPath
    }
}

function Get-CodexSkillDistributionStatePath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $InstallRoot
    )

    $relativePath = $script:CodexPathConstant.SkillDistributionStateRelativePath -replace '/', [System.IO.Path]::DirectorySeparatorChar
    return [System.IO.Path]::GetFullPath((Join-Path $InstallRoot $relativePath))
}

function Resolve-CodexSkillDistribution {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $InstallRoot,

        [Parameter()]
        [ValidateSet('Both', 'Local', 'Plugin')]
        [string] $Distribution
    )

    if (-not [string]::IsNullOrWhiteSpace($Distribution)) {
        return $Distribution
    }

    $statePath = Get-CodexSkillDistributionStatePath -InstallRoot $InstallRoot
    if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) {
        return $script:CodexPathConstant.CodexSkillDistributionDefault
    }

    try {
        $state = [System.IO.File]::ReadAllText($statePath) | ConvertFrom-Json
    }
    catch {
        throw "Codex skill distribution state is not valid JSON: $statePath"
    }

    if ($null -eq $state -or [int]$state.schemaVersion -ne [int]$script:CodexPathConstant.SkillDistributionStateSchemaVersion) {
        throw "Codex skill distribution state has an unsupported schema version: $statePath"
    }

    $persistedDistribution = [string]$state.distribution
    switch ($persistedDistribution) {
        'both' { return 'Both' }
        'local' { return 'Local' }
        'plugin' { return 'Plugin' }
        default { throw "Codex skill distribution state has an unsupported distribution '$persistedDistribution': $statePath" }
    }
}

function Write-CodexSkillDistributionState {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $InstallRoot,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Both', 'Local', 'Plugin')]
        [string] $Distribution
    )

    $statePath = Get-CodexSkillDistributionStatePath -InstallRoot $InstallRoot
    $relativePath = $script:CodexPathConstant.SkillDistributionStateRelativePath -replace '\\', '/'
    $persistedDistribution = $Distribution.ToLowerInvariant()
    $state = [ordered]@{
        schemaVersion = [int]$script:CodexPathConstant.SkillDistributionStateSchemaVersion
        distribution  = $persistedDistribution
    }
    $json = $state | ConvertTo-Json -Depth $script:CodexPathConstant.JsonConvertDepthShallow
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    $null = Write-ToolkitFileIfAbsent `
        -Path $statePath `
        -Content $json `
        -Encoding $utf8NoBom `
        -InstallRoot $InstallRoot `
        -RelativePath $relativePath
    return $statePath
}

function Initialize-CodexToolkitManagedTreeLib {
    <#
    .SYNOPSIS
      No-op guard: Copy-ToolkitManagedTree.ps1 is loaded at script scope above.
    #>
    [CmdletBinding()]
    param()

    if (-not (Get-Command -Name Invoke-ToolkitManagedSkillsPublish -ErrorAction SilentlyContinue)) {
        $libPath = Join-Path (Join-Path (Get-CodexPublishAdapterRepoRoot) (Join-Path 'scripts' '_lib')) 'Copy-ToolkitManagedTree.ps1'
        throw ("Codex Publish-Skills: managed tree lib missing after script-scope load: {0}" -f $libPath)
    }
}

function Get-CodexUnresolvedPlaceholderTokens {
    [CmdletBinding()]
    param()

    return @(
        $script:CodexPathConstant.PlaceholderToolkitRoot,
        $script:CodexPathConstant.PlaceholderSddRoot,
        $script:CodexPathConstant.PlaceholderGuardrailsPath
    )
}

function Copy-CodexCoreSkillsTree {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $SourceSkillsRoot,

        [Parameter(Mandatory = $true)]
        [string] $DestinationSkillsRoot
    )

    Initialize-CodexToolkitManagedTreeLib
    return (Copy-ToolkitManagedTree -SourceRoot $SourceSkillsRoot -DestinationRoot $DestinationSkillsRoot)
}

function Invoke-CodexManagedMdcReferenceRewrite {
    <#
    .SYNOPSIS
      Rewrite Cursor rule references (.mdc) to Codex Markdown rule references (.md) in the files
      copied by the last managed skills publish, and refresh their inventory hashes.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $InstallRoot
    )

    if ($null -eq $script:ToolkitLastManagedCopyPaths -or $script:ToolkitLastManagedCopyPaths.Count -eq 0) {
        return
    }

    Enter-ToolkitFilesystemGate -RootPath $InstallRoot -LockFileName '.toolkit-managed-publish.lock'
    try {
        $changedPaths = @(Convert-MdcReferencesInFiles `
                -Files @($script:ToolkitLastManagedCopyPaths.ToArray()) `
                -SourceExtension $script:CodexPathConstant.CursorRuleExtension `
                -TargetExtension $script:CodexPathConstant.MarkdownExtension)
        if ($changedPaths.Count -gt 0) {
            Update-ToolkitManagedCopyInventory -InstallRoot $InstallRoot -Paths $changedPaths
        }
    }
    finally {
        Exit-ToolkitFilesystemGate -RootPath $InstallRoot -LockFileName '.toolkit-managed-publish.lock'
    }
}

function Resolve-CodexPlaceholdersInTree {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $RootPath,

        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary] $PlaceholderMap
    )

    Initialize-CodexToolkitManagedTreeLib
    Resolve-ToolkitPlaceholdersInTree `
        -RootPath $RootPath `
        -PlaceholderMap $PlaceholderMap `
        -TextFileExtensionPattern $script:CodexPathConstant.TextFileExtensionPattern `
        -UnresolvedTokens (Get-CodexUnresolvedPlaceholderTokens) `
        -UnresolvedMessageFormat $script:CodexPublishMessage.PlaceholderUnresolved
}

function Assert-CodexPlaceholdersResolved {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $RootPath
    )

    Initialize-CodexToolkitManagedTreeLib
    $identityMap = [ordered]@{}
    foreach ($token in (Get-CodexUnresolvedPlaceholderTokens)) {
        $identityMap[$token] = $token
    }

    Resolve-ToolkitPlaceholdersInTree `
        -RootPath $RootPath `
        -PlaceholderMap $identityMap `
        -TextFileExtensionPattern $script:CodexPathConstant.TextFileExtensionPattern `
        -UnresolvedTokens (Get-CodexUnresolvedPlaceholderTokens) `
        -UnresolvedMessageFormat $script:CodexPublishMessage.PlaceholderUnresolved
}

function Get-CodexPluginVersion {
    [CmdletBinding()]
    param()

    $identity = Get-ToolkitVersionIdentity -RepoRoot (Get-CodexPublishAdapterRepoRoot)
    if (-not [string]::IsNullOrWhiteSpace([string]$identity.version)) {
        return ([string]$identity.version).TrimStart('v')
    }
    # Release identities are immutable. Development and unknown sources need a
    # content-sensitive identifier because a commit alone omits local edits.
    $root = Get-CodexPublishAdapterRepoRoot
    $entries = New-Object System.Collections.Generic.List[string]
    foreach ($relative in @('core', 'scripts', 'adapters/codex', 'adapters/_shared')) {
        $directory = Join-Path $root $relative
        if (-not (Test-Path -LiteralPath $directory -PathType Container)) { throw "Codex plugin source directory is missing: $directory" }
        foreach ($file in @(Get-ChildItem -LiteralPath $directory -Recurse -File)) {
            $name = $file.FullName.Substring($root.Length).TrimStart('\','/') -replace '\\','/'
            $digest = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
            $entries.Add("$name`0$digest")
        }
    }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $orderedEntries = $entries.ToArray()
        [Array]::Sort($orderedEntries, [StringComparer]::Ordinal)
        $bytes = [System.Text.Encoding]::UTF8.GetBytes(($orderedEntries -join "`n"))
        $contentId = ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').Substring(0, 16).ToLowerInvariant()
    } finally { $sha.Dispose() }
    if (-not [string]::IsNullOrWhiteSpace([string]$identity.commit)) {
        $shortCommit = ([string]$identity.commit).Substring(0, [Math]::Min(12, ([string]$identity.commit).Length)).ToLowerInvariant()
        $suffix = if ($identity.dirty) { '.dirty' } else { '' }
        return "0.0.0-dev.$shortCommit$suffix.$contentId"
    }
    return "0.0.0-unknown.$contentId"
}

function New-CodexPluginManifestObject {
    [CmdletBinding()]
    param(
        [Parameter()]
        [bool] $IncludeSkills = $true
    )

    $manifest = [ordered]@{
        name        = $script:CodexPathConstant.PluginName
        version     = Get-CodexPluginVersion
        description = $script:CodexPathConstant.PluginDescription
        interface   = [ordered]@{
            displayName = $script:CodexPathConstant.PluginDisplayName
        }
    }

    if ($IncludeSkills) {
        $manifest['skills'] = $script:CodexPathConstant.PluginSkillsManifestRelative
    }

    return $manifest
}

function Write-CodexPluginManifest {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $PluginRoot,

        [Parameter(Mandatory = $true)]
        [string] $InstallRoot,

        [Parameter()]
        [bool] $IncludeSkills = $true
    )

    $manifestDir = Join-Path $PluginRoot $script:CodexPathConstant.PluginManifestDirectoryName
    Assert-ToolkitManagedDestinationUnderInstallRoot -DestinationPath $manifestDir -InstallRoot $InstallRoot
    if (-not (Test-Path -LiteralPath $manifestDir)) {
        New-Item -ItemType Directory -Path $manifestDir -Force | Out-Null
    }
    Assert-ToolkitManagedDestinationUnderInstallRoot -DestinationPath $manifestDir -InstallRoot $InstallRoot

    $existing = @(Get-ChildItem -LiteralPath $manifestDir -Force -ErrorAction SilentlyContinue | Where-Object {
        -not $_.PSIsContainer -and $_.Name -ne $script:CodexPathConstant.PluginManifestFileName
    })
    if ($existing.Count -gt 0) {
        Write-Warning ('Preserved unowned plugin manifest file(s): {0}' -f (($existing | ForEach-Object { $_.Name }) -join ', '))
    }

    $manifestPath = Join-Path $manifestDir $script:CodexPathConstant.PluginManifestFileName
    Assert-ToolkitManagedPathContained `
        -CandidatePath $manifestPath `
        -RootPath $InstallRoot `
        -EscapeMessageFormat $script:ToolkitMessage.ManagedCopyPathEscapesRoot `
        -RequireStrictChild
    $manifest = New-CodexPluginManifestObject -IncludeSkills:$IncludeSkills
    $json = ($manifest | ConvertTo-Json -Depth $script:CodexPathConstant.JsonConvertDepthShallow)
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    $null = Write-ToolkitFileIfAbsent -Path $manifestPath -Content $json -Encoding $utf8NoBom
    $remainingExtras = @(Get-ChildItem -LiteralPath $manifestDir -Force -File | Where-Object {
        $_.Name -ne $script:CodexPathConstant.PluginManifestFileName
    })
    if ($remainingExtras.Count -gt 0) {
        $names = ($remainingExtras | ForEach-Object { $_.Name }) -join ', '
        Write-Warning ('Preserved unowned plugin manifest file(s): {0}' -f $names)
    }

    return $manifestPath
}

function Get-CodexMarketplaceCatalogPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $InstallRoot
    )

    $agentsDir = Join-Path $InstallRoot $script:CodexPathConstant.AgentsDirectoryName
    $pluginsDir = Join-Path $agentsDir $script:CodexPathConstant.PluginsDirectoryName
    return Join-Path $pluginsDir $script:CodexPathConstant.MarketplaceFileName
}

function New-CodexMarketplaceCatalogObject {
    [CmdletBinding()]
    param()

    return [ordered]@{
        name      = $script:CodexPathConstant.MarketplaceName
        interface = [ordered]@{
            displayName = $script:CodexPathConstant.MarketplaceDisplayName
        }
        plugins   = @(
            [ordered]@{
                name     = $script:CodexPathConstant.PluginName
                source   = [ordered]@{
                    source = $script:CodexPathConstant.PluginMarketplaceSourceKind
                    path   = $script:CodexPathConstant.PluginMarketplaceSourcePath
                }
                policy   = [ordered]@{
                    installation    = $script:CodexPathConstant.MarketplacePolicyInstallation
                    authentication  = $script:CodexPathConstant.MarketplacePolicyAuthentication
                }
                category = $script:CodexPathConstant.MarketplacePluginCategory
            }
        )
    }
}

function Resolve-CodexMarketplacePluginPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $InstallRoot,

        [Parameter(Mandatory = $true)]
        [string] $SourcePath
    )

    $trimmed = $SourcePath.Trim()
    if (-not $trimmed.StartsWith('./')) {
        throw ($script:CodexPublishMessage.MarketplaceSourceInvalid -f $SourcePath)
    }

    $relative = $trimmed.Substring(2).TrimStart('/').Replace('/', [System.IO.Path]::DirectorySeparatorChar)
    if ([string]::IsNullOrWhiteSpace($relative)) {
        throw ($script:CodexPublishMessage.MarketplaceSourceInvalid -f $SourcePath)
    }

    return [System.IO.Path]::GetFullPath((Join-Path $InstallRoot $relative))
}

function Write-CodexMarketplaceCatalog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $InstallRoot,

        [Parameter(Mandatory = $true)]
        [string] $PluginRoot
    )

    $marketplacePath = Get-CodexMarketplaceCatalogPath -InstallRoot $InstallRoot
    $marketplaceDir = Split-Path -Parent $marketplacePath
    if (-not (Test-Path -LiteralPath $marketplaceDir)) {
        New-Item -ItemType Directory -Path $marketplaceDir -Force | Out-Null
    }

    $resolvedPluginFromEntry = Resolve-CodexMarketplacePluginPath -InstallRoot $InstallRoot -SourcePath $script:CodexPathConstant.PluginMarketplaceSourcePath
    $expectedPluginRoot = [System.IO.Path]::GetFullPath($PluginRoot)
    if (-not [string]::Equals($resolvedPluginFromEntry, $expectedPluginRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw ($script:CodexPublishMessage.MarketplacePluginMissing -f $resolvedPluginFromEntry)
    }
    if (-not (Test-Path -LiteralPath $resolvedPluginFromEntry)) {
        throw ($script:CodexPublishMessage.MarketplacePluginMissing -f $resolvedPluginFromEntry)
    }

    $catalog = New-CodexMarketplaceCatalogObject
    $json = ($catalog | ConvertTo-Json -Depth $script:CodexPathConstant.JsonConvertDepthDeep)
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    $null = Write-ToolkitFileIfAbsent -Path $marketplacePath -Content $json -Encoding $utf8NoBom
    return $marketplacePath
}

function Invoke-CodexPublishSkills {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string] $InstallRoot,

        [Parameter()]
        [switch] $AllowUserHome,

        [Parameter()]
        [switch] $UserScope,

        [Parameter()]
        [ValidateSet('Both', 'Local', 'Plugin')]
        [string] $CodexSkillDistribution = 'Both',

        [Parameter()]
        [switch] $WhatIf
    )

    if ([string]::IsNullOrWhiteSpace($InstallRoot)) {
        throw $script:CodexPublishMessage.InstallRootRequired
    }

    $repoRoot = Get-CodexPublishAdapterRepoRoot
    $libDir = Join-Path (Join-Path $repoRoot 'scripts') '_lib'
    . (Join-Path $libDir 'Resolve-InstallRoot.ps1')

    $resolvedInstallRoot = Resolve-InstallRoot -InstallRoot $InstallRoot -AllowUserHome:$AllowUserHome -RepoRoot $repoRoot
    $distribution = Resolve-CodexSkillDistribution -InstallRoot $resolvedInstallRoot -Distribution $CodexSkillDistribution
    $sourceSkillsRoot = Join-Path (Join-Path $repoRoot $script:CodexPathConstant.CoreDirectoryName) $script:CodexPathConstant.SkillsDirectoryName
    $pluginRoot = Join-Path $resolvedInstallRoot $script:CodexPathConstant.PluginRootDirectoryName
    $destinationSkillsRoot = Join-Path $pluginRoot $script:CodexPathConstant.SkillsDirectoryName
    $homeSkillsRoot = Join-Path $resolvedInstallRoot $script:CodexPathConstant.HomeSkillsRelativePath
    $userSkillsRoot = Resolve-CodexUserSkillsRoot -ResolvedInstallRoot $resolvedInstallRoot -AllowUserHome:$AllowUserHome
    $userSkillsContainmentRoot = Resolve-CodexUserSkillsContainmentRoot -ResolvedInstallRoot $resolvedInstallRoot -AllowUserHome:$AllowUserHome
    $manifestPath = Join-Path (Join-Path $pluginRoot $script:CodexPathConstant.PluginManifestDirectoryName) $script:CodexPathConstant.PluginManifestFileName
    $marketplacePath = Get-CodexMarketplaceCatalogPath -InstallRoot $resolvedInstallRoot
    $userScopeEnabled = $UserScope.IsPresent
    $liveUserScope = Test-CodexIsLiveOfficialInstallRoot -ResolvedInstallRoot $resolvedInstallRoot -AllowUserHome:$AllowUserHome
    $pluginSkillsEnabled = $distribution -in @('Both', 'Plugin')
    $homeSkillsEnabled = $distribution -in @('Both', 'Local')
    $distributionStatePath = Get-CodexSkillDistributionStatePath -InstallRoot $resolvedInstallRoot

    if (-not (Test-Path -LiteralPath $sourceSkillsRoot)) {
        throw ($script:CodexPublishMessage.CoreSkillsMissing -f $sourceSkillsRoot)
    }

    if ($WhatIf.IsPresent) {
        $whatIfMessage = 'Codex Publish-Skills: WhatIf - would publish distribution {0} (plugin skills: {1}; local skills: {2}) under {3}' -f `
            $distribution, $pluginSkillsEnabled, $homeSkillsEnabled, $resolvedInstallRoot
        if ($userScopeEnabled) {
            $whatIfMessage += ' plus USER-scope mirror under ' + $userSkillsRoot
        }

        return [PSCustomObject]@{
            Success                = $true
            Implemented            = $true
            CommandName            = 'Publish-Skills'
            WhatIf                 = $true
            UserScope              = $userScopeEnabled
            LiveUserScope          = $(if ($userScopeEnabled) { $liveUserScope } else { $false })
            CodexSkillDistribution = $distribution
            InstallRoot            = $resolvedInstallRoot
            PluginRoot             = $pluginRoot
            ManifestPath           = $manifestPath
            MarketplacePath        = $marketplacePath
            DistributionStatePath  = $distributionStatePath
            SkillsRoot             = $destinationSkillsRoot
            HomeSkillsRoot         = $homeSkillsRoot
            UserSkillsRoot         = $(if ($userScopeEnabled) { $userSkillsRoot } else { $null })
            SourceRoot             = $sourceSkillsRoot
            FilesCopied            = 0
            HomeSkillsFilesCopied  = 0
            UserSkillsFilesCopied  = 0
            Message                = $whatIfMessage
            ExitCode               = 0
        }
    }

    $resolvedInstallRoot = Initialize-InstallRootForWrite -InstallRoot $resolvedInstallRoot -AllowUserHome:$AllowUserHome -RepoRoot $repoRoot
    $pluginRoot = Join-Path $resolvedInstallRoot $script:CodexPathConstant.PluginRootDirectoryName
    $destinationSkillsRoot = Join-Path $pluginRoot $script:CodexPathConstant.SkillsDirectoryName
    $homeSkillsRoot = Join-Path $resolvedInstallRoot $script:CodexPathConstant.HomeSkillsRelativePath
    $userSkillsRoot = Resolve-CodexUserSkillsRoot -ResolvedInstallRoot $resolvedInstallRoot -AllowUserHome:$AllowUserHome
    $userSkillsContainmentRoot = Resolve-CodexUserSkillsContainmentRoot -ResolvedInstallRoot $resolvedInstallRoot -AllowUserHome:$AllowUserHome
    $liveUserScope = Test-CodexIsLiveOfficialInstallRoot -ResolvedInstallRoot $resolvedInstallRoot -AllowUserHome:$AllowUserHome
    $manifestPath = Join-Path (Join-Path $pluginRoot $script:CodexPathConstant.PluginManifestDirectoryName) $script:CodexPathConstant.PluginManifestFileName
    $marketplacePath = Get-CodexMarketplaceCatalogPath -InstallRoot $resolvedInstallRoot

    if (-not (Test-Path -LiteralPath $pluginRoot)) {
        New-Item -ItemType Directory -Path $pluginRoot -Force | Out-Null
    }

    $writtenManifest = Write-CodexPluginManifest `
        -PluginRoot $pluginRoot `
        -InstallRoot $resolvedInstallRoot `
        -IncludeSkills:$pluginSkillsEnabled
    Initialize-CodexToolkitManagedTreeLib
    $filesCopied = 0
    if ($pluginSkillsEnabled) {
        $pluginPlaceholderMap = Get-CodexPlaceholderMap -InstallRoot $resolvedInstallRoot -PublishedSkillsRoot $destinationSkillsRoot
        $publishResult = Invoke-ToolkitManagedSkillsPublish `
            -SourceSkillsRoot $sourceSkillsRoot `
            -DestinationSkillsRoot $destinationSkillsRoot `
            -InstallRoot $resolvedInstallRoot `
            -PlaceholderMap $pluginPlaceholderMap `
            -TextFileExtensionPattern $script:CodexPathConstant.TextFileExtensionPattern `
            -UnresolvedTokens (Get-CodexUnresolvedPlaceholderTokens) `
            -UnresolvedMessageFormat $script:CodexPublishMessage.PlaceholderUnresolved
        $filesCopied = $publishResult.FilesCopied
        Invoke-CodexManagedMdcReferenceRewrite -InstallRoot $resolvedInstallRoot
    }
    $writtenMarketplace = Write-CodexMarketplaceCatalog -InstallRoot $resolvedInstallRoot -PluginRoot $pluginRoot

    $homeSkillsFilesCopied = 0
    if ($homeSkillsEnabled) {
        $homePlaceholderMap = Get-CodexPlaceholderMap -InstallRoot $resolvedInstallRoot -PublishedSkillsRoot $homeSkillsRoot
        $homePublishResult = Invoke-ToolkitManagedSkillsPublish `
            -SourceSkillsRoot $sourceSkillsRoot `
            -DestinationSkillsRoot $homeSkillsRoot `
            -InstallRoot $resolvedInstallRoot `
            -PlaceholderMap $homePlaceholderMap `
            -TextFileExtensionPattern $script:CodexPathConstant.TextFileExtensionPattern `
            -UnresolvedTokens (Get-CodexUnresolvedPlaceholderTokens) `
            -UnresolvedMessageFormat $script:CodexPublishMessage.PlaceholderUnresolved
        $homeSkillsFilesCopied = $homePublishResult.FilesCopied
        Invoke-CodexManagedMdcReferenceRewrite -InstallRoot $resolvedInstallRoot
    }

    $userSkillsFilesCopied = 0
    $publishedUserSkillsRoot = $null
    $userSkillsPruned = 0
    if ($userScopeEnabled) {
        if ($liveUserScope) {
            $null = Initialize-InstallRootForWrite -InstallRoot $userSkillsContainmentRoot -AllowUserHome:$AllowUserHome -RepoRoot $repoRoot
        }

        $userPlaceholderMap = Get-CodexPlaceholderMap -InstallRoot $resolvedInstallRoot -PublishedSkillsRoot $userSkillsRoot
        $userPublishResult = Invoke-ToolkitManagedSkillsPublish `
            -SourceSkillsRoot $sourceSkillsRoot `
            -DestinationSkillsRoot $userSkillsRoot `
            -InstallRoot $userSkillsContainmentRoot `
            -PlaceholderMap $userPlaceholderMap `
            -TextFileExtensionPattern $script:CodexPathConstant.TextFileExtensionPattern `
            -UnresolvedTokens (Get-CodexUnresolvedPlaceholderTokens) `
            -UnresolvedMessageFormat $script:CodexPublishMessage.PlaceholderUnresolved
        $userSkillsFilesCopied = $userPublishResult.FilesCopied
        Invoke-CodexManagedMdcReferenceRewrite -InstallRoot $userSkillsContainmentRoot
        $publishedUserSkillsRoot = $userSkillsRoot
    }
    else {
        # Without -UserScope, prune a leftover USER mirror so Codex $ does not list
        # the same skill twice (InstallRoot/skills + ~/.agents/skills).
        $userManagedManifest = Join-Path $userSkillsRoot $script:ToolkitConstant.ManagedSkillsManifestFileName
        if (Test-Path -LiteralPath $userManagedManifest) {
            if ($liveUserScope) {
                $null = Initialize-InstallRootForWrite -InstallRoot $userSkillsContainmentRoot -AllowUserHome:$AllowUserHome -RepoRoot $repoRoot
            }

            $prunedUserSkillNames = @(
                Sync-ToolkitManagedSkillFolders `
                    -DestinationSkillsRoot $userSkillsRoot `
                    -CurrentSkillNames @() `
                    -InstallRoot $userSkillsContainmentRoot
            )
            $userSkillsPruned = $prunedUserSkillNames.Count
        }
    }

    $distributionStatePath = Write-CodexSkillDistributionState `
        -InstallRoot $resolvedInstallRoot `
        -Distribution $distribution

    $message = if ($userScopeEnabled) {
        ($script:CodexPublishMessage.PublishedOkWithUserScope -f $distribution, $filesCopied, $homeSkillsFilesCopied, $homeSkillsRoot, $userSkillsFilesCopied, $userSkillsRoot)
    }
    else {
        ($script:CodexPublishMessage.PublishedOk -f $distribution, $filesCopied, $homeSkillsFilesCopied, $homeSkillsRoot)
    }

    return [PSCustomObject]@{
        Success               = $true
        Implemented           = $true
        CommandName           = 'Publish-Skills'
        WhatIf                = $false
        UserScope             = $userScopeEnabled
        LiveUserScope         = $(if ($userScopeEnabled) { $liveUserScope } else { $false })
        CodexSkillDistribution = $distribution
        InstallRoot           = $resolvedInstallRoot
        PluginRoot            = $pluginRoot
        ManifestPath          = $writtenManifest
        MarketplacePath       = $writtenMarketplace
        DistributionStatePath = $distributionStatePath
        SkillsRoot            = $destinationSkillsRoot
        HomeSkillsRoot        = $homeSkillsRoot
        UserSkillsRoot        = $publishedUserSkillsRoot
        SourceRoot            = $sourceSkillsRoot
        FilesCopied           = $filesCopied
        HomeSkillsFilesCopied = $homeSkillsFilesCopied
        UserSkillsFilesCopied = $userSkillsFilesCopied
        UserSkillsPruned      = $userSkillsPruned
        Message               = $message
        ExitCode              = 0
    }
}
