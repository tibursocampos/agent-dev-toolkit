#Requires -Version 5.1
<#
.SYNOPSIS
  Memory bank coverage gate. Decides whether a create, refresh or refresh-light run covered its scope.

.DESCRIPTION
  Read-only. Reads <BankPath>/.inventory/run.json, modules.json, coverage.json and gaps.md, plus changes.json
  for refresh-light, and checks the bank against the current repository. The first output line is
  `verdict: complete`, `verdict: partial` or `verdict: blocked`; every failure follows as one `code: detail` line.
  Exit 0 = complete; exit 2 = partial or blocked.

  blocked: run.json, modules.json, coverage.json, gaps.md or (refresh-light) changes.json missing or unreadable,
  template folder not found, or an unchecked human-written BLOCKING line in gaps.md.
  partial: any other failure, including a phase 2 signal line (`- [ ] BLOCKING: <doc> required (signal: <path>)`,
  checked or not) whose document is missing. An unverified document always makes the verdict partial.

  Never writes a file, never reads a reparse point and never prints file content.

.PARAMETER RepoPath
  Repository root that coverage sources are relative to.

.PARAMETER BankPath
  Memory bank root. Coverage state is read from <BankPath>/.inventory/.

.PARAMETER Mode
  create | refresh | refresh-light.

.PARAMETER TemplatePath
  Optional memory-bank template folder. Default: the templates shipped beside the toolkit.

.EXAMPLE
  .\scripts\inventory\Test-MemoryBankCoverage.ps1 -RepoPath . -BankPath .\memory-bank -Mode refresh
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string] $RepoPath,
    [Parameter(Mandatory = $true)][string] $BankPath,
    [Parameter(Mandatory = $true)][ValidateSet('create', 'refresh', 'refresh-light')][string] $Mode,
    [string] $TemplatePath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$scriptDir = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($scriptDir)) {
    $scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
}

$script:RunSchemaVersion = 1
$script:MvpDocuments = @(
    'README.md', 'project-context.md', 'tech-stack.json', 'architecture.md',
    'domain-knowledge.md', 'conventions.md', 'known-risks.md'
)
$script:SourcelessDocuments = @('tech-stack.json', 'README.md')
$script:ValidStates = @('reviewed', 'not-applicable', 'unverified')
$script:ReasonStates = @('not-applicable', 'unverified')
$script:UncheckedBlockingPattern = '(?m)^\s*-\s+\[ \]\s+BLOCKING:(?!\s+(api-contracts|database-schema|component-catalog)\.md required \(signal: .*\)\s*$)'
$script:Phase2SignalPattern = '(?m)^\s*-\s+\[[ xX]\]\s+BLOCKING:\s+(api-contracts|database-schema|component-catalog)\.md\s+required\b'
$script:FontesPattern = '(?<path>[A-Za-z0-9_][A-Za-z0-9_./-]*\.[A-Za-z0-9]+)\s+\((?<tag>[a-f0-9]{12}|verified \d{4}-\d{2}-\d{2}|verificado em \d{4}-\d{2}-\d{2})\)'
$script:PlaceholderPattern = '\{\{|(?<![A-Za-z0-9_])TBD(?![A-Za-z0-9_])'
$script:HeadingPattern = '(?m)^##[ \t]+(?<h>.+?)[ \t\r]*$'

$script:Blocked = [System.Collections.Generic.List[string]]::new()
$script:Failures = [System.Collections.Generic.List[string]]::new()

function Add-Blocked {
    param([Parameter(Mandatory = $true)][string] $Code, [AllowEmptyString()][string] $Detail)
    [void]$script:Blocked.Add(('{0}: {1}' -f $Code, $Detail))
}

function Add-Failure {
    param([Parameter(Mandatory = $true)][string] $Code, [AllowEmptyString()][string] $Detail)
    [void]$script:Failures.Add(('{0}: {1}' -f $Code, $Detail))
}

function Test-GateText {
    param([AllowNull()][object] $Value)
    return (($Value -is [string]) -and ($Value.Trim() -ne ''))
}

function Get-GatePropertyValue {
    param([AllowNull()][object] $Object, [Parameter(Mandatory = $true)][string] $Name)
    if ($null -eq $Object) { return $null }
    $property = $Object.PSObject.Properties[$Name]
    if ($null -eq $property) { return $null }
    return $property.Value
}

function Get-GateArray {
    param([AllowNull()][object] $Object, [Parameter(Mandatory = $true)][string] $Name)
    $value = Get-GatePropertyValue -Object $Object -Name $Name
    $items = [System.Collections.Generic.List[object]]::new()
    if ($null -ne $value) {
        foreach ($item in @($value)) { $items.Add($item) }
    }
    return ,$items.ToArray()
}

function ConvertTo-GateRelativeText {
    param([AllowNull()][object] $Value)
    if ($Value -is [string]) { return $Value.Trim().Replace('\', '/') }
    return ''
}

function Test-GateReparsePoint {
    param([Parameter(Mandatory = $true)][string] $FullPath)
    try {
        $attributes = [System.IO.File]::GetAttributes($FullPath)
        return (($attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)
    }
    catch {
        return $false
    }
}

function Test-GateChainHasReparsePoint {
    param([Parameter(Mandatory = $true)][string] $RootFull, [Parameter(Mandatory = $true)][string] $RelativePath)
    $current = $RootFull
    foreach ($segment in @($RelativePath.Split('/'))) {
        $current = [System.IO.Path]::Combine($current, $segment)
        if (Test-GateReparsePoint -FullPath $current) { return $true }
    }
    return $false
}

function Get-GateFileState {
    param([AllowNull()][object] $Value, [Parameter(Mandatory = $true)][string] $RootFull)

    $relative = ConvertTo-GateRelativeText -Value $Value
    $segments = @($relative.Split('/'))
    if ($relative -eq '' -or $relative.StartsWith('/') -or $relative -match '^[A-Za-z]:' -or ($segments -contains '..') -or ($segments -contains '')) {
        return [pscustomobject]@{ Status = 'escape'; Full = $null }
    }
    $prefix = $RootFull.TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
    $full = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($prefix, ($relative -replace '/', [System.IO.Path]::DirectorySeparatorChar)))
    if (-not $full.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        return [pscustomobject]@{ Status = 'escape'; Full = $null }
    }
    if (Test-GateChainHasReparsePoint -RootFull $RootFull -RelativePath $relative) {
        return [pscustomobject]@{ Status = 'reparse'; Full = $full }
    }
    if (-not [System.IO.File]::Exists($full)) {
        return [pscustomobject]@{ Status = 'missing'; Full = $full }
    }
    return [pscustomobject]@{ Status = 'ok'; Full = $full }
}

function Get-GateHash12 {
    param([Parameter(Mandatory = $true)][string] $FullPath)
    return (Get-FileHash -LiteralPath $FullPath -Algorithm SHA256).Hash.ToLowerInvariant().Substring(0, 12)
}

function Read-GateJson {
    param([Parameter(Mandatory = $true)][string] $Path)
    if (-not [System.IO.File]::Exists($Path)) { return $null }
    if (Test-GateReparsePoint -FullPath $Path) { return $null }
    try {
        return ([System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8) | ConvertFrom-Json)
    }
    catch {
        return $null
    }
}

function Read-GateText {
    param([Parameter(Mandatory = $true)][string] $Path)
    if (-not [System.IO.File]::Exists($Path)) { return $null }
    if (Test-GateReparsePoint -FullPath $Path) { return $null }
    return [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
}

function Get-GateHeadings {
    param([AllowEmptyString()][string] $Text)
    $headings = [System.Collections.Generic.List[string]]::new()
    foreach ($match in [regex]::Matches($Text, $script:HeadingPattern)) {
        $headings.Add($match.Groups['h'].Value)
    }
    return ,$headings.ToArray()
}

function Test-GateLinked {
    param([AllowEmptyString()][string] $Text, [Parameter(Mandatory = $true)][string] $Name)
    $pattern = '(?<![A-Za-z0-9_./-])' + [regex]::Escape($Name) + '(?![A-Za-z0-9_-])'
    return [regex]::IsMatch($Text, $pattern)
}

function Get-GateModulesFingerprint {
    param([AllowEmptyCollection()][object[]] $Modules)
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($module in $Modules) {
        $lines.Add(('{0}:{1}' -f [string](Get-GatePropertyValue -Object $module -Name 'id'), [string](Get-GatePropertyValue -Object $module -Name 'tree_hash')))
    }
    $sorted = $lines.ToArray()
    [Array]::Sort($sorted, [StringComparer]::Ordinal)
    $bytes = [System.Text.Encoding]::UTF8.GetBytes([string]::Join("`n", $sorted))
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha.ComputeHash($bytes)
    }
    finally {
        $sha.Dispose()
    }
    return -join ($hashBytes | ForEach-Object { $_.ToString('x2') })
}

function Resolve-GateTemplateDirectory {
    param([AllowEmptyString()][string] $Override, [Parameter(Mandatory = $true)][string] $ScriptDirectory)
    if (-not [string]::IsNullOrWhiteSpace($Override)) { return $Override }
    foreach ($candidate in @('../../skills/_shared/templates/memory-bank', '../../core/skills/_shared/templates/memory-bank')) {
        $full = Join-Path $ScriptDirectory $candidate
        if (Test-Path -LiteralPath $full -PathType Container) { return [System.IO.Path]::GetFullPath($full) }
    }
    return $null
}

function Get-GateBankFiles {
    param(
        [Parameter(Mandatory = $true)][string] $BankFull,
        [AllowNull()][System.Collections.Generic.List[string]] $ReparseHits
    )
    $files = [System.Collections.Generic.List[string]]::new()
    $pending = [System.Collections.Generic.Stack[string]]::new()
    $pending.Push($BankFull)
    while ($pending.Count -gt 0) {
        $directory = $pending.Pop()
        foreach ($item in @(Get-ChildItem -LiteralPath $directory -Force)) {
            if ($directory -eq $BankFull -and $item.Name -eq '.inventory') { continue }
            $relative = $item.FullName.Substring($BankFull.Length + 1).Replace('\', '/')
            if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                [void]$ReparseHits.Add($relative)
                continue
            }
            if ($item.PSIsContainer) {
                $pending.Push($item.FullName)
                continue
            }
            [void]$files.Add($relative)
        }
    }
    return ,$files.ToArray()
}

function Invoke-CoverageGate {
    if (-not (Test-Path -LiteralPath $RepoPath -PathType Container) -or -not (Test-Path -LiteralPath $BankPath -PathType Container)) {
        Add-Blocked 'invalid_root' 'RepoPath and BankPath must be existing directories'
        return
    }
    $repoFull = [System.IO.Path]::GetFullPath($RepoPath).TrimEnd('\', '/')
    $bankFull = [System.IO.Path]::GetFullPath($BankPath).TrimEnd('\', '/')
    $inventoryFull = Join-Path $bankFull '.inventory'

    $templateDir = Resolve-GateTemplateDirectory -Override $TemplatePath -ScriptDirectory $scriptDir
    $templateHeadings = @{}
    if ($null -ne $templateDir) {
        foreach ($template in @(Get-ChildItem -LiteralPath $templateDir -Filter '*.md' -File)) {
            $templateHeadings[$template.Name] = Get-GateHeadings -Text ([System.IO.File]::ReadAllText($template.FullName, [System.Text.Encoding]::UTF8))
        }
    }
    if ($templateHeadings.Count -eq 0) {
        Add-Blocked 'templates_unreadable' 'memory-bank template folder not found or empty'
    }

    $run = Read-GateJson -Path (Join-Path $inventoryFull 'run.json')
    $modulesDoc = Read-GateJson -Path (Join-Path $inventoryFull 'modules.json')
    $coverage = Read-GateJson -Path (Join-Path $inventoryFull 'coverage.json')
    $gapsText = Read-GateText -Path (Join-Path $inventoryFull 'gaps.md')
    $changes = $null
    if ($Mode -eq 'refresh-light') {
        $changes = Read-GateJson -Path (Join-Path $inventoryFull 'changes.json')
    }

    $inputsReadable = $true
    if (-not ((Get-GatePropertyValue -Object $run -Name 'schema_version') -eq $script:RunSchemaVersion -and
            (Test-GateText (Get-GatePropertyValue -Object $run -Name 'run_id')) -and
            (Test-GateText (Get-GatePropertyValue -Object $run -Name 'mode')) -and
            (Test-GateText (Get-GatePropertyValue -Object $run -Name 'modules_hash')))) {
        Add-Blocked 'run_unreadable' 'run.json missing, unreadable or incomplete'
        $inputsReadable = $false
    }
    if (-not ((Get-GatePropertyValue -Object $modulesDoc -Name 'schema_version') -eq 1 -and $null -ne (Get-GatePropertyValue -Object $modulesDoc -Name 'modules'))) {
        Add-Blocked 'modules_unreadable' 'modules.json missing, unreadable or incomplete'
        $inputsReadable = $false
    }
    if (-not ((Get-GatePropertyValue -Object $coverage -Name 'schema_version') -eq 1 -and $null -ne (Get-GatePropertyValue -Object $coverage -Name 'documents'))) {
        Add-Blocked 'coverage_unreadable' 'coverage.json missing, unreadable or incomplete'
        $inputsReadable = $false
    }
    if ($null -eq $gapsText) {
        Add-Blocked 'gaps_unreadable' 'gaps.md missing or unreadable'
        $inputsReadable = $false
    }
    if ($Mode -eq 'refresh-light' -and $null -eq $changes) {
        Add-Blocked 'changes_unreadable' 'changes.json missing or unreadable; refresh-light scope cannot be computed'
        $inputsReadable = $false
    }
    if ($null -ne $gapsText) {
        $blockingCount = ([regex]::Matches($gapsText, $script:UncheckedBlockingPattern)).Count
        if ($blockingCount -gt 0) {
            Add-Blocked 'blocking_gap' ('{0} unchecked BLOCKING line(s) in gaps.md' -f $blockingCount)
        }
    }
    if (-not $inputsReadable -or $templateHeadings.Count -eq 0) { return }

    $reparseHits = [System.Collections.Generic.List[string]]::new()
    $bankFiles = Get-GateBankFiles -BankFull $bankFull -ReparseHits $reparseHits
    foreach ($hit in $reparseHits) { Add-Failure 'reparse_point' $hit }
    $docPaths = @($bankFiles | Where-Object { $_.EndsWith('.md') -or $_ -ceq 'tech-stack.json' })

    if ((Get-GatePropertyValue -Object $run -Name 'mode') -cne $Mode) {
        Add-Failure 'mode_mismatch' ('run.json mode differs from gate mode {0}' -f $Mode)
    }
    if ([string](Get-GatePropertyValue -Object $coverage -Name 'run_id') -cne [string](Get-GatePropertyValue -Object $run -Name 'run_id')) {
        Add-Failure 'run_id_mismatch' 'coverage.json run_id differs from run.json'
    }
    elseif ([string](Get-GatePropertyValue -Object $coverage -Name 'mode') -cne $Mode) {
        Add-Failure 'mode_mismatch' ('coverage.json mode differs from gate mode {0}' -f $Mode)
    }

    $modules = Get-GateArray -Object $modulesDoc -Name 'modules'
    if ([string](Get-GatePropertyValue -Object $run -Name 'modules_hash') -cne (Get-GateModulesFingerprint -Modules $modules)) {
        Add-Failure 'modules_hash_stale' 'run.json modules_hash differs from a fresh hash of modules.json'
    }

    $moduleIds = [System.Collections.Generic.List[string]]::new()
    $moduleIdSet = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $fileModule = @{}
    foreach ($module in $modules) {
        $moduleId = [string](Get-GatePropertyValue -Object $module -Name 'id')
        [void]$moduleIds.Add($moduleId)
        [void]$moduleIdSet.Add($moduleId)
        foreach ($file in (Get-GateArray -Object $module -Name 'files')) {
            $fileModule[[string](Get-GatePropertyValue -Object $file -Name 'path')] = $moduleId
        }
    }

    if ($Mode -eq 'refresh-light') {
        $baselineDoc = Read-GateJson -Path (Join-Path $inventoryFull 'baseline.json')
        foreach ($module in (Get-GateArray -Object $baselineDoc -Name 'modules')) {
            $moduleId = [string](Get-GatePropertyValue -Object $module -Name 'id')
            foreach ($file in (Get-GateArray -Object $module -Name 'files')) {
                $filePath = [string](Get-GatePropertyValue -Object $file -Name 'path')
                if (-not $fileModule.ContainsKey($filePath)) { $fileModule[$filePath] = $moduleId }
            }
        }
    }

    $entries = Get-GateArray -Object $coverage -Name 'documents'
    $excludedEntries = Get-GateArray -Object $coverage -Name 'excluded_modules'
    $entryByPath = @{}
    foreach ($entry in $entries) {
        $entryPath = ConvertTo-GateRelativeText -Value (Get-GatePropertyValue -Object $entry -Name 'path')
        if (-not $entryByPath.ContainsKey($entryPath)) { $entryByPath[$entryPath] = $entry }
    }

    $scopeDocs = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    if ($Mode -eq 'refresh-light') {
        $changedPaths = [System.Collections.Generic.List[string]]::new()
        foreach ($key in @('added', 'changed', 'removed')) {
            foreach ($changed in (Get-GateArray -Object $changes -Name $key)) {
                [void]$changedPaths.Add((ConvertTo-GateRelativeText -Value $changed))
            }
        }
        if ((Get-GatePropertyValue -Object $changes -Name 'baseline') -eq $false) {
            Add-Failure 'no_baseline' 'changes.json has no baseline; run refresh and close before refresh-light'
        }
        else {
            foreach ($changePath in $changedPaths) {
                $moduleId = $null
                if ($fileModule.ContainsKey($changePath)) { $moduleId = $fileModule[$changePath] }
                $mapped = 0
                foreach ($entry in $entries) {
                    $entryPath = ConvertTo-GateRelativeText -Value (Get-GatePropertyValue -Object $entry -Name 'path')
                    $entryModules = [string[]]@(foreach ($moduleRef in (Get-GateArray -Object $entry -Name 'modules')) { [string]$moduleRef })
                    $entrySources = [string[]]@(foreach ($source in (Get-GateArray -Object $entry -Name 'sources')) { ConvertTo-GateRelativeText -Value (Get-GatePropertyValue -Object $source -Name 'path') })
                    $byModule = ($null -ne $moduleId) -and ($entryModules -ccontains $moduleId)
                    if ($byModule -or ($entrySources -ccontains $changePath)) {
                        $mapped++
                        [void]$scopeDocs.Add($entryPath)
                    }
                }
                if ($mapped -eq 0) { Add-Failure 'unmapped_change' $changePath }
            }
            foreach ($docPath in $scopeDocs) {
                $mappedEntry = $entryByPath[$docPath]
                if ((Get-GatePropertyValue -Object $mappedEntry -Name 'state') -cne 'reviewed') {
                    Add-Failure 'mapped_not_reviewed' $docPath
                }
            }
        }
    }
    else {
        foreach ($docPath in $docPaths) { [void]$scopeDocs.Add($docPath) }
    }

    $excludedModules = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($excluded in $excludedEntries) {
        $excludedId = [string](Get-GatePropertyValue -Object $excluded -Name 'id')
        if (-not (Test-GateText (Get-GatePropertyValue -Object $excluded -Name 'reason'))) {
            Add-Failure 'reason_missing' ('excluded module {0}' -f $excludedId)
        }
        else {
            [void]$excludedModules.Add($excludedId)
        }
        if (-not $moduleIdSet.Contains($excludedId)) { Add-Failure 'unknown_module' $excludedId }
    }

    foreach ($entry in $entries) {
        $rawPath = ConvertTo-GateRelativeText -Value (Get-GatePropertyValue -Object $entry -Name 'path')
        $state = [string](Get-GatePropertyValue -Object $entry -Name 'state')
        $documentState = Get-GateFileState -Value $rawPath -RootFull $bankFull
        $sources = Get-GateArray -Object $entry -Name 'sources'

        if ($documentState.Status -eq 'escape') { Add-Failure 'path_invalid' $rawPath }
        elseif ($documentState.Status -eq 'reparse') { Add-Failure 'reparse_point' $rawPath }
        elseif ($documentState.Status -eq 'missing') { Add-Failure 'document_missing' $rawPath }

        if ($script:ValidStates -cnotcontains $state) {
            Add-Failure 'state_invalid' ('{0}: {1}' -f $rawPath, $state)
        }
        if (($script:ReasonStates -ccontains $state) -and -not (Test-GateText (Get-GatePropertyValue -Object $entry -Name 'reason'))) {
            Add-Failure 'reason_missing' $rawPath
        }
        if ($state -ceq 'unverified') { Add-Failure 'unverified' $rawPath }
        if (($state -ceq 'reviewed') -and ($sources.Count -eq 0) -and ($script:SourcelessDocuments -cnotcontains $rawPath)) {
            Add-Failure 'no_sources' $rawPath
        }
        foreach ($moduleRef in (Get-GateArray -Object $entry -Name 'modules')) {
            if (-not $moduleIdSet.Contains([string]$moduleRef)) { Add-Failure 'unknown_module' ([string]$moduleRef) }
        }

        if (($state -ceq 'reviewed') -and ($documentState.Status -eq 'ok') -and $scopeDocs.Contains($rawPath)) {
            foreach ($source in $sources) {
                $sourcePath = ConvertTo-GateRelativeText -Value (Get-GatePropertyValue -Object $source -Name 'path')
                $sourceState = Get-GateFileState -Value $sourcePath -RootFull $repoFull
                if ($sourceState.Status -eq 'escape') { Add-Failure 'path_invalid' $sourcePath }
                elseif ($sourceState.Status -eq 'reparse') { Add-Failure 'reparse_point' $sourcePath }
                elseif ($sourceState.Status -eq 'missing') { Add-Failure 'source_missing' $sourcePath }
                elseif ((Get-GateHash12 -FullPath $sourceState.Full) -cne [string](Get-GatePropertyValue -Object $source -Name 'hash12')) {
                    Add-Failure 'source_hash_mismatch' $sourcePath
                }
            }
        }
    }

    if ($Mode -ne 'refresh-light') {
        $coveredModules = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $documentedPaths = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($entry in $entries) {
            [void]$documentedPaths.Add((ConvertTo-GateRelativeText -Value (Get-GatePropertyValue -Object $entry -Name 'path')))
            if ((Get-GatePropertyValue -Object $entry -Name 'state') -ceq 'reviewed') {
                foreach ($moduleRef in (Get-GateArray -Object $entry -Name 'modules')) { [void]$coveredModules.Add([string]$moduleRef) }
            }
        }
        foreach ($moduleId in $moduleIds) {
            if (-not $coveredModules.Contains($moduleId) -and -not $excludedModules.Contains($moduleId)) {
                Add-Failure 'module_uncovered' $moduleId
            }
        }
        foreach ($docPath in $docPaths) {
            if (-not $documentedPaths.Contains($docPath)) { Add-Failure 'uncovered_document' $docPath }
        }
    }

    foreach ($name in $script:MvpDocuments) {
        if ($bankFiles -cnotcontains $name) { Add-Failure 'mvp_missing' $name }
    }
    if ($null -ne $gapsText) {
        foreach ($match in [regex]::Matches($gapsText, $script:Phase2SignalPattern)) {
            $phase2Name = $match.Groups[1].Value + '.md'
            if ($bankFiles -cnotcontains $phase2Name) {
                Add-Failure 'phase2_missing' ('{0} (required by a signal line in gaps.md)' -f $phase2Name)
            }
        }
    }

    $readmeText = Read-GateText -Path (Join-Path $bankFull 'README.md')
    foreach ($docPath in $docPaths) {
        $docText = Read-GateText -Path (Join-Path $bankFull ($docPath -replace '/', [System.IO.Path]::DirectorySeparatorChar))
        if ($null -eq $docText) { continue }
        if ([regex]::IsMatch($docText, $script:PlaceholderPattern)) { Add-Failure 'placeholder' $docPath }
        if ($docText.Contains('<!--')) { Add-Failure 'html_comment' $docPath }
        if ($docPath.EndsWith('.md') -and ((Get-GateHeadings -Text $docText) -cnotcontains 'Index')) {
            Add-Failure 'index_missing' $docPath
        }
        if (($docPath -cne 'README.md') -and ($null -ne $readmeText) -and -not (Test-GateLinked -Text $readmeText -Name $docPath)) {
            Add-Failure 'not_linked' $docPath
        }
    }

    foreach ($docPath in $docPaths) {
        if (-not $scopeDocs.Contains($docPath)) { continue }
        $docText = Read-GateText -Path (Join-Path $bankFull ($docPath -replace '/', [System.IO.Path]::DirectorySeparatorChar))
        if ($null -eq $docText) { continue }
        if ($templateHeadings.ContainsKey($docPath)) {
            $headings = Get-GateHeadings -Text $docText
            foreach ($heading in $templateHeadings[$docPath]) {
                if ($headings -cnotcontains $heading) { Add-Failure 'template_section_missing' ('{0}: {1}' -f $docPath, $heading) }
            }
        }
        if (-not $docPath.EndsWith('.md')) { continue }
        foreach ($match in [regex]::Matches($docText, $script:FontesPattern)) {
            $cited = $match.Groups['path'].Value
            $tag = $match.Groups['tag'].Value
            $citedState = Get-GateFileState -Value $cited -RootFull $repoFull
            if ($citedState.Status -eq 'missing') { $citedState = Get-GateFileState -Value $cited -RootFull $bankFull }
            if ($citedState.Status -eq 'escape') { Add-Failure 'path_invalid' $cited }
            elseif ($citedState.Status -eq 'reparse') { Add-Failure 'reparse_point' $cited }
            elseif ($citedState.Status -eq 'missing') { Add-Failure 'fontes_missing' ('{0}: {1}' -f $docPath, $cited) }
            elseif (($tag -cmatch '^[a-f0-9]{12}$') -and ((Get-GateHash12 -FullPath $citedState.Full) -cne $tag)) {
                Add-Failure 'fontes_hash_mismatch' ('{0}: {1}' -f $docPath, $cited)
            }
        }
    }
}

try {
    Invoke-CoverageGate
}
catch {
    Add-Blocked 'gate_error' $_.Exception.Message
}

$lines = @(@($script:Blocked) + @($script:Failures) | Select-Object -Unique)
$verdict = 'complete'
if ($script:Failures.Count -gt 0) { $verdict = 'partial' }
if ($script:Blocked.Count -gt 0) { $verdict = 'blocked' }

Write-Output ('verdict: {0}' -f $verdict)
foreach ($line in $lines) { Write-Output $line }

if ($verdict -eq 'complete') { exit 0 }
exit 2
