#Requires -Version 5.1
<#
.SYNOPSIS
  Read-only consumer-repo scan; writes memory-bank/.inventory/ evidence index with governance status.

.DESCRIPTION
  Scans -RepoPath (consumer workspace) and updates -BankPath/.inventory/sources.json
  with path, last_write_utc, length, sha256 hash, and a 1-2 line summary heuristic.
  Emits inventory-level inventory_hash, inventory_summary, and status ready|not-ready + status_reason.
  Exit 0 = ready; exit 2 = not-ready (TE01). Path escape / no sources / incomplete hash /
  unreadable prior sources.json / prior entry without sha256 => not-ready.
  Preserves gap notes and BLOCKING lines and appends refresh-history.jsonl.
  Writes .inventory/modules.json: module map with repo-relative paths and sha256 only (no file content).
  create, refresh and refresh-light also write .inventory/run.json (run id and modules hash) for the coverage gate.

  Writes ONLY under <bank_root>/.inventory/ — never modifies application source files.

.PARAMETER RepoPath
  Consumer repository root to scan (defaults to toolkit repo when invoked from toolkit).

.PARAMETER BankPath
  Memory bank root (defaults to Join-Path RepoPath 'memory-bank').

.PARAMETER AllowCreateInventory
  Required when .inventory/ does not yet exist under BankPath.

.PARAMETER Action
  Logged in refresh-history.jsonl (inventory | create | refresh | refresh-light). Default: inventory.
  close runs the coverage gate for -Mode and, only when it exits 0, advances baseline.json, empties changes.json and sets last_full_review for create and refresh.

.PARAMETER Mode
  Coverage gate mode used by close (create | refresh | refresh-light). Default: refresh.

.PARAMETER CoverageGatePath
  Test-only override of the coverage gate script. Default: Test-MemoryBankCoverage.ps1 beside this script.

.EXAMPLE
  .\scripts\inventory\Invoke-MemoryBankInventory.ps1 -RepoPath . -BankPath .\memory-bank -AllowCreateInventory
#>
[CmdletBinding()]
param(
    [string] $RepoPath,
    [string] $BankPath,
    [switch] $AllowCreateInventory,
    [ValidateSet('inventory', 'create', 'refresh', 'refresh-light', 'close')]
    [string] $Action = 'inventory',
    [ValidateSet('create', 'refresh', 'refresh-light')]
    [string] $Mode,
    [string] $CoverageGatePath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$scriptDir = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($scriptDir)) {
    $scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
}

function Get-NormalizedFullPath {
    param([Parameter(Mandatory = $true)][string] $Path)
    $expanded = [Environment]::ExpandEnvironmentVariables($Path.Trim())
    if (-not [System.IO.Path]::IsPathRooted($expanded)) {
        $expanded = Join-Path (Get-Location).Path $expanded
    }
    return [System.IO.Path]::GetFullPath($expanded)
}

function Test-IsPathUnderOrEqual {
    param(
        [Parameter(Mandatory = $true)][string] $ChildPath,
        [Parameter(Mandatory = $true)][string] $ParentPath
    )
    $child = Get-NormalizedFullPath -Path $ChildPath
    $parent = Get-NormalizedFullPath -Path $ParentPath
    if ([string]::Equals($child, $parent, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    return $child.StartsWith(($parent.TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar), [System.StringComparison]::OrdinalIgnoreCase)
}

# Local governance constants (PASSO 1 / REQ-001) — keep out of shared ToolkitConstants during parallel waves.
$script:InventorySchemaVersion = 3
$script:InventoryStatusReady = 'ready'
$script:InventoryStatusNotReady = 'not-ready'
$script:InventoryExitReady = 0
$script:InventoryExitNotReady = 2
$script:InventoryReasonReady = 'sources indexed with hash and summary'
$script:InventoryReasonNoSources = 'no_sources: no readable sources under repo root'
$script:InventoryReasonPathEscape = 'path_escape: source path escapes repo root'
$script:InventoryReasonIncompleteHash = 'incomplete_hash: one or more sources missing sha256'
$script:InventoryReasonInvalidRoot = 'invalid_root: repo or bank root is missing or not a directory'
$script:InventoryReasonUnreadablePrior = 'sources_unreadable: existing sources.json could not be parsed; source drift cannot be checked'
$script:InventoryReasonBloatedReset = 'bloated_reset: existing source count exceeded {0}; reset to curated discovery'
$script:InventoryReasonPriorSnapshotInvalid = 'prior_snapshot_invalid: sources.json has no non-empty sources array; prior baseline cannot anchor source drift'
$script:InventoryReasonReparsePoint = 'path_reparse_point: source path is or passes through a reparse point; not read'
$script:InventoryReasonPendingChanges = 'pending_changes: {0} change(s) since baseline; close with an approved coverage gate to clear'
$script:InventoryReasonHumanBlocking = 'human_blocking: {0} unchecked BLOCKING line(s) in gaps.md'
$script:InventoryReasonMissingDocument = 'missing_document: {0} required by a detected signal and not written yet'
$script:InventoryReasonStaleLockfile = 'stale_lockfile: lockfile changed against baseline or newer than previous snapshot: {0}'
$script:InventoryReasonStaleAge = 'stale_age: baseline older than {0} day(s); refresh and close'
$script:InventoryReasonCoverageGateMissing = 'coverage_gate_missing: coverage gate script not found: {0}'
$script:InventoryReasonCoverageGateNotPassed = 'coverage_gate_not_passed: coverage gate exit {0}; baseline not advanced'
$script:InventoryReasonBaselineUnreadable = 'baseline_unreadable: baseline.json could not be parsed; pending changes cannot be computed'
$script:InventoryDriftLinePattern = '^\s*-\s+\[[ xX]\]\s+BLOCKING: source drift detected'
$script:InventoryPhase2LinePattern = '^\s*-\s+\[[ xX]\]\s+BLOCKING: (api-contracts|database-schema|component-catalog)\.md required \(signal: .*\)\s*$'
$script:InventoryUncheckedBlockingPattern = '^\s*-\s+\[ \]\s+BLOCKING:'
$script:CoverageGateFileName = 'Test-MemoryBankCoverage.ps1'
$script:BaselineFileName = 'baseline.json'
$script:ChangesFileName = 'changes.json'
$script:StaleLockfileNames = @(
    'package-lock.json', 'pnpm-lock.yaml', 'yarn.lock', 'bun.lockb',
    'Directory.Packages.props', 'packages.lock.json', 'Cargo.lock', 'poetry.lock',
    'uv.lock', 'go.sum', 'Gemfile.lock', 'composer.lock'
)
$script:InventorySummaryNonMarkdown = '[non-markdown: content summary omitted]'
$script:InventoryMaxMergedSources = 200
$script:Sha256HexPattern = '^[a-f0-9]{64}$'
$script:InventorySummaryRedacted = '[redacted: secret-named source]'
$script:InventorySensitiveSummaryRedacted = '[redacted: sensitive content]'
# Match credential/PII-like text in the candidate summary, independent of the
# source filename. This protects headings and first non-empty lines alike.
# The phone-like alternative skips ISO dates (YYYY-MM-DD not followed by a digit) so release dates survive.
$script:InventorySensitiveContentPattern = '(?i)(-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----|(?:api[_-]?key|access[_-]?token|refresh[_-]?token|token|secret|password|credential)\s*[:=]\s*\S|\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b|(?!\d{4}-\d{2}-\d{2}(?!\d))\b\+?\d[\d ()-]{8,}\d\b)'
# Single source for gaps.md: tokens are rendered on write and the same lines are recognized as generated on read.
$script:GapsEmptyMarker = '_(none)_'
$script:LegacyPreservedNotePrefix = 'Preserved note (validity unverified): '
$script:LegacyGapsTemplate = @'
# Inventory gaps

## Index

- Responde: open uncertainties, conflicts and blocking items of this bank.
- Ler quando: before a refresh and before trusting a bank document.
- Secoes: Blocking, Notes.

Unchecked items mean the bank is incomplete for that topic.
Use `- [ ] BLOCKING:` only when Step 0 must treat the bank as stale/incomplete.

## MVP coverage

- [ ] project-context filled from evidence
- [ ] tech-stack.json matches detected manifests (<<STACK>>)
- [ ] architecture entry points verified
- [ ] domain-knowledge has at least one evidenced area (or N/A noted)
- [ ] conventions aligned with AGENTS/README
- [ ] known-risks reviewed once

## Phase 2 / rich contracts

When Prior/cited content already has DDL, OpenAPI, or a UI component map, the matching file is **BLOCKING** (write/promote it, or `- [ ] BLOCKING:` until written).

- [ ] api-contracts (OpenAPI/Swagger detected: <<OPENAPI>>)
- [ ] database-schema (EF/Prisma/SQL migrations detected: <<DATABASE>>)
- [ ] component-catalog (design system / large UI kit detected: <<UI>>)

## Blocking

<<BLOCKING>>

## Notes

Preserved content records provenance only; its current validity is unverified until reviewed against its source.
<<HUMAN>>

Regenerated by Invoke-MemoryBankInventory.ps1.
'@
$script:GapsTemplate = @'
# Inventory gaps

## Index

- Responde: open uncertainties, conflicts and blocking items of this bank.
- Ler quando: before a refresh and before trusting a bank document.
- Secoes: Blocking, Phase 2 / rich contracts, Conflicts, Open gaps, Notes.

The inventory cannot verify documentation coverage. Record evidence-based unresolved gaps below.
Unchecked BLOCKING entries require review; checked entries remain as history.

## Blocking

<<BLOCKING>>

## Phase 2 / rich contracts

Signals detected in the repository. A BLOCKING line is written under Blocking until the matching file exists.

- [ ] api-contracts (OpenAPI/Swagger detected: <<OPENAPI>>)
- [ ] database-schema (database access detected: <<DATABASE>>)
- [ ] component-catalog (design system / large UI kit detected: <<UI>>)

## Conflicts

<<CONFLICTS>>

## Open gaps

<<OPENGAPS>>

## Notes

<<NOTES>>

Regenerated by Invoke-MemoryBankInventory.ps1.
'@
# Leaf / relative-path patterns — skip first-line heuristic so secrets never land in sources.json summary.
$script:InventorySecretFileNamePatterns = @(
    '(?i)^\.env$',
    '(?i)^\.env\..+$',
    '(?i)^credentials\.json$',
    '(?i)^secrets\.json$',
    '(?i)^.*secret.*$',
    '(?i)^id_rsa$',
    '(?i)^id_dsa$',
    '(?i)^id_ed25519$',
    '(?i)^.*\.pem$',
    '(?i)^.*\.key$'
)

function Get-Utf8NoBomEncoding {
    return (New-Object System.Text.UTF8Encoding $false)
}

function Convert-ToInventoryRelativePath {
    param(
        [Parameter(Mandatory = $true)][string] $FullPath,
        [Parameter(Mandatory = $true)][string] $RootPath
    )

    if (-not (Test-IsPathUnderOrEqual -ChildPath $FullPath -ParentPath $RootPath)) {
        throw ("Path escapes repo root: {0}" -f $FullPath)
    }

    $root = (Get-NormalizedFullPath -Path $RootPath).TrimEnd('\', '/')
    $full = Get-NormalizedFullPath -Path $FullPath
    $relative = $full.Substring($root.Length).TrimStart('\', '/')
    return ($relative -replace '\\', '/')
}

function Test-PathUnderOrEqual {
    param(
        [Parameter(Mandatory = $true)][string] $CandidatePath,
        [Parameter(Mandatory = $true)][string] $RootPath
    )

    return (Test-IsPathUnderOrEqual -ChildPath $CandidatePath -ParentPath $RootPath)
}

function Resolve-InventorySourceFullPath {
    param(
        [Parameter(Mandatory = $true)][string] $RepoRoot,
        [Parameter(Mandatory = $true)][string] $RelativePath
    )

    $normRel = ($RelativePath -replace '/', [System.IO.Path]::DirectorySeparatorChar).TrimStart([char[]]@('\', '/'))
    # Path.Combine avoids Join-Path Unix quirk that turns ".env" into ".env."
    return [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($RepoRoot, $normRel))
}

function Get-FileSha256Hex {
    param([Parameter(Mandatory = $true)][string] $LiteralPath)

    $hash = Get-FileHash -LiteralPath $LiteralPath -Algorithm SHA256
    return $hash.Hash.ToLowerInvariant()
}

function Test-IsSecretNamedInventorySource {
    param(
        [Parameter(Mandatory = $true)][string] $LiteralPath,
        [string] $RelativePath = ''
    )

    $leaf = [System.IO.Path]::GetFileName($LiteralPath)
    foreach ($pattern in $script:InventorySecretFileNamePatterns) {
        if ($leaf -match $pattern) {
            return $true
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($RelativePath)) {
        $normalized = ($RelativePath -replace '\\', '/').TrimStart('/')
        $segments = @($normalized.Split('/') | Where-Object { $_ -ne '' })
        foreach ($segment in $segments) {
            foreach ($pattern in $script:InventorySecretFileNamePatterns) {
                if ($segment -match $pattern) {
                    return $true
                }
            }
        }
    }

    return $false
}

function Get-FileSummaryHeuristic {
    param(
        [Parameter(Mandatory = $true)][string] $LiteralPath,
        [string] $RelativePath = ''
    )

    if (Test-IsSecretNamedInventorySource -LiteralPath $LiteralPath -RelativePath $RelativePath) {
        return $script:InventorySummaryRedacted
    }

    # Only markdown headings/first lines are echoed; other file types are never read for a summary.
    if ($LiteralPath -notmatch '(?i)\.md$') {
        return $script:InventorySummaryNonMarkdown
    }

    $maxChars = 240
    try {
        $lines = @(Get-Content -LiteralPath $LiteralPath -Encoding UTF8 -ErrorAction Stop)
    }
    catch {
        return ''
    }

    $heading = $null
    $firstNonEmpty = $null
    foreach ($line in $lines) {
        $trimmed = $line.Trim()
        if ([string]::IsNullOrWhiteSpace($trimmed)) {
            continue
        }

        if ($null -eq $firstNonEmpty) {
            $firstNonEmpty = $trimmed
        }

        if ($trimmed -match '^(#{1,6})\s+(.+)$') {
            $heading = $Matches[2].Trim()
            break
        }
    }

    $summary = if ($heading) { $heading } else { $firstNonEmpty }
    if ([string]::IsNullOrWhiteSpace($summary)) {
        return ''
    }

    if ($summary -match $script:InventorySensitiveContentPattern) {
        return $script:InventorySensitiveSummaryRedacted
    }

    $summary = ($summary -replace '\s+', ' ').Trim()
    if ($summary.Length -gt $maxChars) {
        return ($summary.Substring(0, $maxChars).TrimEnd() + '…')
    }

    return $summary
}

function Add-InventoryRelativePath {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.HashSet[string]] $Set,
        [AllowEmptyString()][string] $RelativePath,
        [System.Collections.Generic.List[string]] $PathEscapeHits = $null
    )

    if ([string]::IsNullOrWhiteSpace($RelativePath)) {
        return
    }

    $normalized = ($RelativePath -replace '\\', '/').TrimStart('/')
    if ($normalized -match '(^|/)\.\.(/|$)') {
        if ($null -ne $PathEscapeHits) {
            [void]$PathEscapeHits.Add($normalized)
        }
        return
    }

    [void]$Set.Add($normalized)
}

function Add-InventoryPathIfExists {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.HashSet[string]] $Set,
        [Parameter(Mandatory = $true)][string] $RepoRoot,
        [Parameter(Mandatory = $true)][string] $RelativePath,
        [System.Collections.Generic.List[string]] $PathEscapeHits = $null
    )

    $full = Join-Path $RepoRoot ($RelativePath -replace '/', [System.IO.Path]::DirectorySeparatorChar)
    if (Test-Path -LiteralPath $full -PathType Leaf) {
        Add-InventoryRelativePath -Set $Set -RelativePath $RelativePath -PathEscapeHits $PathEscapeHits
    }
}

function Get-PathsFromExistingInventory {
    param(
        [Parameter(Mandatory = $true)][object] $InventoryObject,
        [System.Collections.Generic.List[string]] $PathEscapeHits = $null
    )

    $paths = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)

    # Official wire: sources[]. Legacy v1 `files` treated as sources once (rewritten to v3 on write).
    foreach ($bucketName in @('sources', 'files')) {
        if (-not ($InventoryObject.PSObject.Properties.Name -contains $bucketName)) {
            continue
        }

        $bucket = $InventoryObject.$bucketName
        if ($null -eq $bucket) {
            continue
        }

        foreach ($entry in @($bucket)) {
            if ($entry -is [string]) {
                Add-InventoryRelativePath -Set $paths -RelativePath $entry -PathEscapeHits $PathEscapeHits
            }
            elseif ($null -ne $entry.path) {
                Add-InventoryRelativePath -Set $paths -RelativePath ([string]$entry.path) -PathEscapeHits $PathEscapeHits
            }
        }
    }

    foreach ($category in @('lockfiles', 'manifests', 'docs', 'entry_points')) {
        if (-not ($InventoryObject.PSObject.Properties.Name -contains $category)) {
            continue
        }

        $bucket = $InventoryObject.$category
        if ($null -eq $bucket) {
            continue
        }

        foreach ($entry in @($bucket)) {
            if ($entry -is [string]) {
                Add-InventoryRelativePath -Set $paths -RelativePath $entry -PathEscapeHits $PathEscapeHits
            }
            elseif ($null -ne $entry.path) {
                Add-InventoryRelativePath -Set $paths -RelativePath ([string]$entry.path) -PathEscapeHits $PathEscapeHits
            }
        }
    }

    return @($paths | Sort-Object)
}

function Get-DefaultInventoryRelativePaths {
    param(
        [Parameter(Mandatory = $true)][string] $RepoRoot,
        [System.Collections.Generic.List[string]] $PathEscapeHits = $null,
        [System.Collections.Generic.List[string]] $ReparseHits = $null
    )

    $paths = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)

    $rootNames = @(
        'README.md', 'SECURITY.md', 'CONTRIBUTING.md', 'LICENSE', '.gitignore', 'AGENTS.md', 'CLAUDE.md'
    )
    foreach ($name in $rootNames) {
        Add-InventoryPathIfExists -Set $paths -RepoRoot $RepoRoot -RelativePath $name -PathEscapeHits $PathEscapeHits
    }

    foreach ($name in $script:StaleLockfileNames) {
        Add-InventoryPathIfExists -Set $paths -RepoRoot $RepoRoot -RelativePath $name -PathEscapeHits $PathEscapeHits
    }

    $manifestNames = @(
        'package.json', 'pyproject.toml', 'Cargo.toml', 'go.mod', 'Gemfile', 'composer.json'
    )
    foreach ($name in $manifestNames) {
        Add-InventoryPathIfExists -Set $paths -RepoRoot $RepoRoot -RelativePath $name -PathEscapeHits $PathEscapeHits
    }

    Add-InventoryPathIfExists -Set $paths -RepoRoot $RepoRoot -RelativePath 'adapters/registry.json' -PathEscapeHits $PathEscapeHits
    foreach ($scriptRel in @(
            'scripts/toolkit.ps1',
            'scripts/sync-agent.ps1',
            'scripts/validate-agent.ps1',
            'scripts/validation/validate-core.ps1'
        )) {
        Add-InventoryPathIfExists -Set $paths -RepoRoot $RepoRoot -RelativePath $scriptRel -PathEscapeHits $PathEscapeHits
    }

    Add-InventoryPathIfExists -Set $paths -RepoRoot $RepoRoot -RelativePath 'core/skills/_shared/agents/SPAWN.md' -PathEscapeHits $PathEscapeHits
    Add-InventoryPathIfExists -Set $paths -RepoRoot $RepoRoot -RelativePath 'core/router/AGENTS.md' -PathEscapeHits $PathEscapeHits

    $globRoots = @(
        @{ Root = $RepoRoot; Pattern = '*.sln' },
        @{ Root = Join-Path $RepoRoot 'scripts/_lib'; Pattern = '*.ps1' },
        @{ Root = Join-Path $RepoRoot '.github/workflows'; Pattern = '*.yml' },
        @{ Root = Join-Path $RepoRoot 'adapters'; Pattern = '*Adapter.ps1' },
        @{ Root = Join-Path $RepoRoot 'adapters'; Pattern = 'Publish-*.ps1' },
        @{ Root = Join-Path $RepoRoot 'adapters'; Pattern = 'Uninstall-*.ps1' }
    )

    foreach ($spec in $globRoots) {
        if (-not (Test-Path -LiteralPath $spec.Root)) {
            continue
        }

        $matches = @(Get-ChildItem -LiteralPath $spec.Root -Filter $spec.Pattern -File -Recurse -ErrorAction SilentlyContinue)
        foreach ($item in $matches) {
            try {
                $relative = Convert-ToInventoryRelativePath -FullPath $item.FullName -RootPath $RepoRoot
                Add-InventoryRelativePath -Set $paths -RelativePath $relative -PathEscapeHits $PathEscapeHits
            }
            catch {
                if ($null -ne $PathEscapeHits) {
                    [void]$PathEscapeHits.Add(($item.FullName -replace '\\', '/'))
                }
            }
        }
    }

    $docsRoot = Join-Path $RepoRoot 'docs'
    if (Test-Path -LiteralPath $docsRoot -PathType Container) {
        $pending = [System.Collections.Generic.Stack[string]]::new()
        $pending.Push($docsRoot)
        while ($pending.Count -gt 0) {
            $directory = $pending.Pop()
            $directoryItem = Get-Item -LiteralPath $directory -Force
            if (($directoryItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
                if ($null -ne $ReparseHits) { $ReparseHits.Add((Convert-ToInventoryRelativePath -FullPath $directoryItem.FullName -RootPath $RepoRoot)) }
                continue
            }
            foreach ($item in @(Get-ChildItem -LiteralPath $directory -Force -ErrorAction Stop)) {
                if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
                    if ($null -ne $ReparseHits) { $ReparseHits.Add((Convert-ToInventoryRelativePath -FullPath $item.FullName -RootPath $RepoRoot)) }
                    continue
                }
                if ($item.PSIsContainer) { $pending.Push($item.FullName); continue }
                if ($item.Extension -notin @('.md', '.mdx', '.rst', '.txt')) { continue }
                $relative = Convert-ToInventoryRelativePath -FullPath $item.FullName -RootPath $RepoRoot
                Add-InventoryRelativePath -Set $paths -RelativePath $relative -PathEscapeHits $PathEscapeHits
            }
        }
    }

    $ordered = [string[]]@($paths)
    [Array]::Sort($ordered, [StringComparer]::Ordinal)
    return $ordered
}

$script:ModulesSchemaVersion = 1
$script:ModulesFileName = 'modules.json'
$script:RunFileName = 'run.json'
$script:RunSchemaVersion = 1
$script:ModuleKindOther = 'other'
$script:ModuleKindPriority = @('dotnet', 'node', 'python', 'go', 'rust', 'java')
$script:ModuleExcludedDirectoryNames = @('.git', 'node_modules', 'bin', 'obj', 'dist', 'vendor')
$script:ModuleManifestKinds = @{
    'package.json'     = 'node'
    'pyproject.toml'   = 'python'
    'go.mod'           = 'go'
    'Cargo.toml'       = 'rust'
    'pom.xml'          = 'java'
    'build.gradle'     = 'java'
    'build.gradle.kts' = 'java'
}

function Invoke-GitCommandCapture {
    param(
        [Parameter(Mandatory = $true)][string] $RepoRoot,
        [Parameter(Mandatory = $true)][string] $Arguments
    )

    $startInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $startInfo.FileName = 'git'
    $startInfo.Arguments = ('-C "{0}" {1}' -f $RepoRoot, $Arguments)
    $startInfo.UseShellExecute = $false
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $startInfo.CreateNoWindow = $true

    $process = [System.Diagnostics.Process]::Start($startInfo)
    try {
        $buffer = [System.IO.MemoryStream]::new()
        $process.StandardOutput.BaseStream.CopyTo($buffer)
        [void]$process.StandardError.ReadToEnd()
        $process.WaitForExit()
        return [pscustomobject]@{
            ExitCode = $process.ExitCode
            Output   = [System.Text.Encoding]::UTF8.GetString($buffer.ToArray())
        }
    }
    finally {
        $process.Dispose()
    }
}

function Get-GitWorkTreeFilePaths {
    param([Parameter(Mandatory = $true)][string] $RepoRoot)

    try {
        $inside = Invoke-GitCommandCapture -RepoRoot $RepoRoot -Arguments 'rev-parse --is-inside-work-tree'
        if ($inside.ExitCode -ne 0 -or $inside.Output.Trim() -ne 'true') { return $null }
        $prefix = Invoke-GitCommandCapture -RepoRoot $RepoRoot -Arguments 'rev-parse --show-prefix'
        if ($prefix.ExitCode -ne 0 -or $prefix.Output.Trim() -ne '') { return $null }
        $listing = Invoke-GitCommandCapture -RepoRoot $RepoRoot -Arguments 'ls-files -co --exclude-standard -z'
        if ($listing.ExitCode -ne 0) { return $null }
    }
    catch {
        return $null
    }

    $paths = [string[]]@($listing.Output.Split([char]0) | Where-Object { $_ -ne '' })
    return [pscustomobject]@{ Paths = $paths }
}

function Get-WalkedRepositoryFilePaths {
    param(
        [Parameter(Mandatory = $true)][string] $RepoRoot,
        [System.Collections.Generic.List[string]] $ReparseHits = $null
    )

    $rootFull = [System.IO.Path]::GetFullPath($RepoRoot).TrimEnd('\', '/')
    $found = [System.Collections.Generic.List[string]]::new()
    $pending = [System.Collections.Generic.Stack[string]]::new()
    $pending.Push($rootFull)
    while ($pending.Count -gt 0) {
        $directory = $pending.Pop()
        foreach ($item in @(Get-ChildItem -LiteralPath $directory -Force -ErrorAction Stop)) {
            if ($item.Name -eq '.git') { continue }
            if ($item.PSIsContainer -and ($script:ModuleExcludedDirectoryNames -contains $item.Name)) { continue }
            $relative = $item.FullName.Substring($rootFull.Length + 1).Replace('\', '/')
            if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                if ($null -ne $ReparseHits) { $ReparseHits.Add($relative) }
                continue
            }
            if ($item.PSIsContainer) { $pending.Push($item.FullName); continue }
            $found.Add($relative)
        }
    }

    return @($found)
}

function Test-InventoryPathChainHasReparsePoint {
    param(
        [Parameter(Mandatory = $true)][string] $RepoRoot,
        [Parameter(Mandatory = $true)][string] $RelativePath,
        [Parameter()][hashtable] $Cache
    )

    $current = [System.IO.Path]::GetFullPath($RepoRoot).TrimEnd('\', '/')
    foreach ($segment in @($RelativePath.Split('/'))) {
        $current = [System.IO.Path]::Combine($current, $segment)
        if (-not $Cache.ContainsKey($current)) {
            $isReparse = $false
            try {
                $attributes = [System.IO.File]::GetAttributes($current)
                $isReparse = (($attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)
            }
            catch {
                $isReparse = $false
            }
            $Cache[$current] = $isReparse
        }
        if ($Cache[$current]) { return $true }
    }
    return $false
}

function Test-RelativePathUnderPrefix {
    param(
        [Parameter(Mandatory = $true)][string] $RelativePath,
        [AllowEmptyString()][string] $Prefix = ''
    )

    if ([string]::IsNullOrEmpty($Prefix)) { return $false }
    return ($RelativePath -eq $Prefix -or $RelativePath.StartsWith($Prefix + '/', [System.StringComparison]::OrdinalIgnoreCase))
}

function Get-RepositoryFileList {
    param(
        [Parameter(Mandatory = $true)][string] $RepoRoot,
        [AllowEmptyString()][string] $ExcludeRelativePrefix = '',
        [System.Collections.Generic.List[string]] $ReparseHits = $null
    )

    $files = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $gitListing = Get-GitWorkTreeFilePaths -RepoRoot $RepoRoot
    if ($null -ne $gitListing) {
        $reparseCache = @{}
        foreach ($candidate in @($gitListing.Paths)) {
            $path = $candidate.Replace('\', '/')
            if (Test-RelativePathUnderPrefix -RelativePath $path -Prefix $ExcludeRelativePrefix) { continue }
            if (Test-InventoryPathChainHasReparsePoint -RepoRoot $RepoRoot -RelativePath $path -Cache $reparseCache) {
                if ($null -ne $ReparseHits) { $ReparseHits.Add($path) }
                continue
            }
            if (-not [System.IO.File]::Exists((Resolve-InventorySourceFullPath -RepoRoot $RepoRoot -RelativePath $path))) { continue }
            [void]$files.Add($path)
        }
    }
    else {
        foreach ($path in @(Get-WalkedRepositoryFilePaths -RepoRoot $RepoRoot -ReparseHits $ReparseHits)) {
            if (Test-RelativePathUnderPrefix -RelativePath $path -Prefix $ExcludeRelativePrefix) { continue }
            [void]$files.Add($path)
        }
    }

    $ordered = [string[]]@($files)
    [Array]::Sort($ordered, [StringComparer]::Ordinal)
    return $ordered
}

function Get-ModuleKindFromManifestName {
    param([Parameter(Mandatory = $true)][string] $FileName)

    if ($FileName -like '*.csproj') { return 'dotnet' }
    if ($script:ModuleManifestKinds.ContainsKey($FileName)) { return [string]$script:ModuleManifestKinds[$FileName] }
    return $null
}

function Get-ModuleKindRank {
    param([Parameter(Mandatory = $true)][string] $Kind)

    $index = [array]::IndexOf($script:ModuleKindPriority, $Kind)
    if ($index -lt 0) { return $script:ModuleKindPriority.Count }
    return $index
}

function Get-RepositoryParentDirectory {
    param([Parameter(Mandatory = $true)][string] $RelativePath)

    $index = $RelativePath.LastIndexOf('/')
    if ($index -lt 0) { return '' }
    return $RelativePath.Substring(0, $index)
}

function Get-ModuleFallbackKey {
    param([AllowEmptyString()][string] $DirectoryPath)

    if ([string]::IsNullOrEmpty($DirectoryPath)) { return '' }
    $segments = @($DirectoryPath.Split('/'))
    if ($segments.Count -ge 2) { return ($segments[0] + '/' + $segments[1]) }
    return $segments[0]
}

function Find-ModuleAncestorKey {
    param(
        [AllowEmptyString()][string] $DirectoryPath,
        [Parameter(Mandatory = $true)][hashtable] $ManifestKindByDirectory
    )

    $current = $DirectoryPath
    while ($true) {
        if ($ManifestKindByDirectory.ContainsKey($current)) { return $current }
        if ($current -eq '') { return $null }
        $current = Get-RepositoryParentDirectory -RelativePath $current
    }
}

function Get-ModuleTreeHash {
    param([Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]] $Files)

    $lines = [string[]]@($Files | ForEach-Object { '{0}:{1}' -f [string]$_.path, [string]$_.hash })
    [Array]::Sort($lines, [StringComparer]::Ordinal)
    $bytes = [System.Text.Encoding]::UTF8.GetBytes([string]::Join("`n", $lines))
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha.ComputeHash($bytes)
    }
    finally {
        $sha.Dispose()
    }
    return -join ($hashBytes | ForEach-Object { $_.ToString('x2') })
}

function Get-ModulesFingerprint {
    param([AllowNull()][object[]] $Modules)

    $lines = [string[]]@($Modules | ForEach-Object { '{0}:{1}' -f [string]$_.id, [string]$_.tree_hash })
    [Array]::Sort($lines, [StringComparer]::Ordinal)
    $bytes = [System.Text.Encoding]::UTF8.GetBytes([string]::Join("`n", $lines))
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha.ComputeHash($bytes)
    }
    finally {
        $sha.Dispose()
    }
    return -join ($hashBytes | ForEach-Object { $_.ToString('x2') })
}

function Get-ModuleMap {
    param(
        [Parameter(Mandatory = $true)][string] $RepoRoot,
        [AllowEmptyCollection()][string[]] $RelativePaths,
        [hashtable] $HashByPath,
        [System.Collections.Generic.List[string]] $HashFailures
    )

    $manifestKindByDirectory = @{}
    foreach ($path in @($RelativePaths)) {
        $fileName = $path.Substring($path.LastIndexOf('/') + 1)
        $kind = Get-ModuleKindFromManifestName -FileName $fileName
        if ($null -eq $kind) { continue }
        $directory = Get-RepositoryParentDirectory -RelativePath $path
        if (-not $manifestKindByDirectory.ContainsKey($directory) -or (Get-ModuleKindRank -Kind $kind) -lt (Get-ModuleKindRank -Kind $manifestKindByDirectory[$directory])) {
            $manifestKindByDirectory[$directory] = $kind
        }
    }

    $groupPaths = @{}
    $groupKind = @{}
    foreach ($path in @($RelativePaths)) {
        $directory = Get-RepositoryParentDirectory -RelativePath $path
        $key = Find-ModuleAncestorKey -DirectoryPath $directory -ManifestKindByDirectory $manifestKindByDirectory
        if ($null -ne $key) {
            $kind = [string]$manifestKindByDirectory[$key]
        }
        else {
            $key = Get-ModuleFallbackKey -DirectoryPath $directory
            $kind = $script:ModuleKindOther
        }
        if (-not $groupPaths.ContainsKey($key)) {
            $groupPaths[$key] = [System.Collections.Generic.List[string]]::new()
            $groupKind[$key] = $kind
        }
        $groupPaths[$key].Add($path)
    }

    $modules = [System.Collections.Generic.List[object]]::new()
    $keys = [string[]]@($groupPaths.Keys)
    [Array]::Sort($keys, [StringComparer]::Ordinal)
    foreach ($key in $keys) {
        $paths = [string[]]@($groupPaths[$key])
        [Array]::Sort($paths, [StringComparer]::Ordinal)
        $files = [System.Collections.Generic.List[object]]::new()
        foreach ($path in $paths) {
            try {
                $hash = Get-FileSha256Hex -LiteralPath (Resolve-InventorySourceFullPath -RepoRoot $RepoRoot -RelativePath $path)
            }
            catch {
                [void]$HashFailures.Add($path)
                continue
            }
            $HashByPath[$path] = $hash
            $files.Add([ordered]@{ path = $path; hash = $hash })
        }
        if ($files.Count -eq 0) { continue }
        $fileArray = [object[]]$files.ToArray()
        $moduleId = $key
        if ($key -eq '') { $moduleId = '.' }
        $modules.Add([ordered]@{
                id        = $moduleId
                kind      = $groupKind[$key]
                tree_hash = (Get-ModuleTreeHash -Files $fileArray)
                files     = $fileArray
            })
    }

    return [object[]]$modules.ToArray()
}

function Get-InventoryAggregateHash {
    param(
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]] $SourceEntries = @()
    )

    $entries = @()
    if ($null -ne $SourceEntries) {
        $entries = @($SourceEntries)
    }

    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($entry in $entries) {
        if ($null -eq $entry) {
            continue
        }
        $path = [string]$entry.path
        $hash = [string]$entry.hash
        if ([string]::IsNullOrWhiteSpace($path) -or [string]::IsNullOrWhiteSpace($hash)) {
            continue
        }
        [void]$lines.Add(('{0}:{1}' -f $path, $hash.ToLowerInvariant()))
    }

    $sorted = @($lines | Sort-Object)
    $material = [string]::Join("`n", $sorted)
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($material)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha.ComputeHash($bytes)
    }
    finally {
        $sha.Dispose()
    }

    return -join ($hashBytes | ForEach-Object { $_.ToString('x2') })
}

function Get-InventoryAggregateSummary {
    param(
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]] $SourceEntries = @(),
        [AllowEmptyCollection()]
        [AllowNull()]
        [string[]] $StackHints = @()
    )

    $entries = @()
    if ($null -ne $SourceEntries) {
        $entries = @($SourceEntries)
    }

    $hints = @()
    if ($null -ne $StackHints) {
        $hints = @($StackHints | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    }

    $count = $entries.Length
    $stackText = if ($hints.Length -gt 0) { ($hints -join ', ') } else { 'unknown' }
    return ('{0} source(s); stack: {1}' -f $count, $stackText)
}

function Test-SourcePathUnderRepo {
    param(
        [Parameter(Mandatory = $true)][string] $RepoRoot,
        [Parameter(Mandatory = $true)][string] $RelativePath
    )

    $full = [System.IO.Path]::GetFullPath((Join-Path $RepoRoot ($RelativePath -replace '/', [System.IO.Path]::DirectorySeparatorChar)))
    return (Test-IsPathUnderOrEqual -ChildPath $full -ParentPath $RepoRoot)
}

function Test-InventoryPathHasReparsePoint {
    param(
        [Parameter(Mandatory = $true)][string] $RepoRoot,
        [Parameter(Mandatory = $true)][string] $FullPath
    )

    $repoFull = [System.IO.Path]::GetFullPath($RepoRoot).TrimEnd('\', '/')
    $current = [System.IO.Path]::GetFullPath($FullPath)
    while (-not [string]::IsNullOrEmpty($current) -and $current.Length -gt $repoFull.Length) {
        if (Test-Path -LiteralPath $current) {
            $item = Get-Item -LiteralPath $current -Force
            if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                return $true
            }
        }
        $current = Split-Path -Parent $current
    }
    return $false
}

function Write-InventoryGovernancePayload {
    param(
        [Parameter(Mandatory = $true)][string] $SourcesPath,
        [Parameter(Mandatory = $true)]$Payload
    )

    $json = ($Payload | ConvertTo-Json -Depth 6)
    Write-InventoryFileAndVerify -Path $SourcesPath -Content $json
}

function Write-InventoryFileAndVerify {
    param(
        [Parameter(Mandatory = $true)][string] $Path,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string] $Content
    )

    $directory = Split-Path -Parent $Path
    $temporaryPath = Join-Path $directory ('.{0}.{1}.tmp' -f [System.IO.Path]::GetFileName($Path), [Guid]::NewGuid().ToString('N'))
    try {
        [System.IO.File]::WriteAllText($temporaryPath, $Content, (Get-Utf8NoBomEncoding))
        Move-Item -LiteralPath $temporaryPath -Destination $Path -Force
        $readBack = [System.IO.File]::ReadAllText($Path, (Get-Utf8NoBomEncoding))
        if ($readBack -cne $Content) {
            throw ("Inventory readback mismatch: {0}" -f $Path)
        }
    }
    finally {
        if (Test-Path -LiteralPath $temporaryPath) {
            Remove-Item -LiteralPath $temporaryPath -Force -ErrorAction SilentlyContinue
        }
    }
}

function Get-StackHintsFromPaths {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]] $RelativePaths
    )

    $hints = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($path in @($RelativePaths)) {
        $lower = $path.ToLowerInvariant()
        if ($lower -match '\.ps1$') { [void]$hints.Add('powershell') }
        if ($lower -match '\.md$') { [void]$hints.Add('markdown') }
        if ($lower -match 'package\.json|package-lock\.json|pnpm-lock|yarn\.lock|bun\.lockb') { [void]$hints.Add('node') }
        if ($lower -match '\.sln$|\.csproj$|directory\.packages\.props|packages\.lock\.json') { [void]$hints.Add('dotnet') }
        if ($lower -match 'pyproject\.toml|poetry\.lock|uv\.lock') { [void]$hints.Add('python') }
        if ($lower -match 'cargo\.(toml|lock)') { [void]$hints.Add('rust') }
        if ($lower -match 'go\.(mod|sum)') { [void]$hints.Add('go') }
        if ($lower -match 'gemfile|composer\.') { [void]$hints.Add('ruby') }
    }

    return @($hints | Sort-Object)
}

$script:OpenApiSpecFileNamePattern = '(?i)^(openapi|swagger).*\.(ya?ml|json)$'
$script:SignalManifestLeafPattern = '(?i)^(.+\.csproj|Directory\.Packages\.props|package\.json|pom\.xml|build\.gradle(\.kts)?|requirements\.txt|pyproject\.toml)$'
$script:ApiContractSignalSpec = @{
    NuGet       = '(?i)<Package(?:Reference|Version)\b[^>]*?\b(?:Include|Update)\s*=\s*"(?:(?:Swashbuckle|NSwag)\.[\w.]+|Microsoft\.AspNetCore\.OpenApi)"'
    Maven       = '<artifactId>\s*springdoc-openapi[\w.-]*\s*</artifactId>'
    Gradle      = 'org\.springdoc:springdoc-openapi[\w.-]*(?=[:''"])'
    NpmNames    = @('@nestjs/swagger', 'swagger-ui-express', 'swagger-jsdoc')
    PythonNames = @('fastapi')
}
$script:DatabaseSignalSpec = @{
    NuGet       = '(?i)<Package(?:Reference|Version)\b[^>]*?\b(?:Include|Update)\s*=\s*"(?:(?:Microsoft\.EntityFrameworkCore|Npgsql|Microsoft\.Data\.SqlClient|MongoDB\.Driver)(?:\.[\w.]+)?|Dapper)"'
    Maven       = '<artifactId>\s*(?:spring-boot-starter-data-jpa|hibernate-core)\s*</artifactId>'
    Gradle      = '(?:org\.springframework\.boot:spring-boot-starter-data-jpa|org\.hibernate(?:\.orm)?:hibernate-core)(?=[:''"])'
    NpmNames    = @('typeorm', 'sequelize', 'mongoose', 'pg', 'prisma', '@prisma/client')
    PythonNames = @('sqlalchemy')
}

function Select-SignalCandidatePaths {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]] $RepositoryFiles,
        [AllowEmptyString()][string] $ExcludePrefix = ''
    )

    $candidates = [System.Collections.Generic.List[string]]::new()
    foreach ($path in @($RepositoryFiles)) {
        if (Test-RelativePathUnderPrefix -RelativePath $path -Prefix $ExcludePrefix) { continue }
        $directorySegments = @($path.Split('/') | Select-Object -SkipLast 1)
        $excluded = $false
        foreach ($segment in $directorySegments) {
            if ($script:ModuleExcludedDirectoryNames -contains $segment) {
                $excluded = $true
                break
            }
        }
        if (-not $excluded) { $candidates.Add($path) }
    }
    return @($candidates)
}

function Read-SignalSourceText {
    param(
        [Parameter(Mandatory = $true)][string] $RepoRoot,
        [Parameter(Mandatory = $true)][string] $RelativePath
    )

    $full = Resolve-InventorySourceFullPath -RepoRoot $RepoRoot -RelativePath $RelativePath
    if (-not [System.IO.File]::Exists($full)) { return $null }
    try {
        return [System.IO.File]::ReadAllText($full, [System.Text.Encoding]::UTF8)
    }
    catch {
        return $null
    }
}

function Get-PackageJsonDependencyNames {
    param([AllowEmptyString()][string] $Text)

    $names = [System.Collections.Generic.List[string]]::new()
    try {
        $package = $Text | ConvertFrom-Json
    }
    catch {
        return @()
    }
    if ($null -eq $package) { return @() }

    foreach ($section in @('dependencies', 'devDependencies', 'peerDependencies', 'optionalDependencies')) {
        if (-not ($package.PSObject.Properties.Name -contains $section)) { continue }
        $bucket = $package.$section
        if ($null -eq $bucket) { continue }
        foreach ($name in @($bucket.PSObject.Properties.Name)) {
            $names.Add([string]$name)
        }
    }
    return @($names)
}

function Get-PythonRequirementPattern {
    param([Parameter(Mandatory = $true)][string[]] $Names)

    $alternatives = @($Names | ForEach-Object { [regex]::Escape($_) }) -join '|'
    return ('(?im)(?:^[ \t]*|["''])(?:{0})(?:\[[^\]\r\n]*\])?[ \t]*(?:[<>=!~;#,\]]|$)' -f $alternatives)
}

function Test-ManifestDeclaresSignal {
    param(
        [Parameter(Mandatory = $true)][string] $Leaf,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string] $Text,
        [Parameter(Mandatory = $true)][hashtable] $Spec
    )

    if ($Leaf -like '*.csproj' -or $Leaf -ieq 'Directory.Packages.props') {
        return ($Text -match $Spec.NuGet)
    }
    if ($Leaf -ieq 'package.json') {
        $declared = @(Get-PackageJsonDependencyNames -Text $Text)
        return (@($declared | Where-Object { $Spec.NpmNames -contains $_ }).Count -gt 0)
    }
    if ($Leaf -ieq 'pom.xml') {
        return ($Text -match $Spec.Maven)
    }
    if ($Leaf -like 'build.gradle*') {
        return ($Text -match $Spec.Gradle)
    }
    if ($Leaf -ieq 'requirements.txt' -or $Leaf -ieq 'pyproject.toml') {
        return ($Text -match (Get-PythonRequirementPattern -Names $Spec.PythonNames))
    }
    return $false
}

function Get-DependencySignalPath {
    param(
        [Parameter(Mandatory = $true)][string] $RepoRoot,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]] $Candidates,
        [Parameter(Mandatory = $true)][hashtable] $Spec
    )

    foreach ($path in @($Candidates)) {
        $leaf = $path.Substring($path.LastIndexOf('/') + 1)
        if ($leaf -notmatch $script:SignalManifestLeafPattern) { continue }
        $text = Read-SignalSourceText -RepoRoot $RepoRoot -RelativePath $path
        if ($null -eq $text) { continue }
        if (Test-ManifestDeclaresSignal -Leaf $leaf -Text $text -Spec $Spec) { return $path }
    }
    return $null
}

function Get-OpenApiSignalPath {
    param(
        [Parameter(Mandatory = $true)][string] $RepoRoot,
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]] $RepositoryFiles,
        [AllowEmptyString()][string] $ExcludePrefix = ''
    )

    $candidates = @(Select-SignalCandidatePaths -RepositoryFiles $RepositoryFiles -ExcludePrefix $ExcludePrefix)
    foreach ($path in $candidates) {
        $leaf = $path.Substring($path.LastIndexOf('/') + 1)
        if ($leaf -match $script:OpenApiSpecFileNamePattern) { return $path }
    }

    return (Get-DependencySignalPath -RepoRoot $RepoRoot -Candidates $candidates -Spec $script:ApiContractSignalSpec)
}

function Get-DatabaseMigrationSignalPath {
    param(
        [Parameter(Mandatory = $true)][string] $RepoRoot,
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]] $RepositoryFiles,
        [AllowEmptyString()][string] $ExcludePrefix = ''
    )

    $candidates = @(Select-SignalCandidatePaths -RepositoryFiles $RepositoryFiles -ExcludePrefix $ExcludePrefix)
    foreach ($path in $candidates) {
        if ($path -match '(?i)(^|/)Migrations/.+\.cs$' -or
            $path -match '(?i)(^|/)migrations/.+\.sql$' -or
            $path -match '(?i)(^|/)schema\.prisma$') {
            return $path
        }
    }

    foreach ($path in $candidates) {
        if ($path -notmatch '(?i)\.sql$') { continue }
        $text = Read-SignalSourceText -RepoRoot $RepoRoot -RelativePath $path
        if ($null -ne $text -and $text -match '(?i)\bCREATE\s+TABLE\b') { return $path }
    }

    return (Get-DependencySignalPath -RepoRoot $RepoRoot -Candidates $candidates -Spec $script:DatabaseSignalSpec)
}

function Get-UiKitSignalPath {
    param([Parameter(Mandatory = $true)][string] $RepoRoot)

    $pkgPath = Join-Path $RepoRoot 'package.json'
    if (-not (Test-Path -LiteralPath $pkgPath)) {
        return $null
    }

    try {
        $pkg = Get-Content -LiteralPath $pkgPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $depNames = @()
        foreach ($prop in @('dependencies', 'devDependencies')) {
            if (-not ($pkg.PSObject.Properties.Name -contains $prop)) { continue }
            $bucket = $pkg.$prop
            if ($null -ne $bucket) {
                $depNames += @($bucket.PSObject.Properties.Name)
            }
        }

        $uiMarkers = @('react', '@mui/material', 'antd', '@angular/core', 'vue', 'storybook', 'tailwindcss')
        foreach ($marker in $uiMarkers) {
            if ($depNames -contains $marker) {
                return 'package.json'
            }
        }
    }
    catch {
        return $null
    }

    return $null
}

function Read-InventoryJsonOrNull {
    param([Parameter(Mandatory = $true)][string] $Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    try {
        return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json)
    }
    catch {
        return $null
    }
}

function ConvertTo-InventoryUtcDateTime {
    param([AllowNull()] $Value)

    if ($null -eq $Value) { return $null }
    if ($Value -is [datetime]) {
        if ($Value.Kind -eq [System.DateTimeKind]::Local) { return $Value.ToUniversalTime() }
        return [datetime]::SpecifyKind($Value, [System.DateTimeKind]::Utc)
    }
    $text = [string]$Value
    if ([string]::IsNullOrWhiteSpace($text)) { return $null }
    try {
        return [datetime]::Parse($text, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AdjustToUniversal)
    }
    catch {
        return $null
    }
}

function Get-InventoryPropertyValue {
    param(
        [AllowNull()] $Object,
        [Parameter(Mandatory = $true)][string] $Name
    )

    if ($null -eq $Object) { return $null }
    $value = $null
    if ($Object -is [System.Collections.IDictionary]) {
        if (-not $Object.Contains($Name)) { return $null }
        $value = $Object[$Name]
    }
    elseif ($Object.PSObject.Properties.Name -contains $Name) {
        $value = $Object.$Name
    }
    else {
        return $null
    }
    if ($value -is [System.Array]) { return ,$value }
    return $value
}

function Get-ModuleFileHashMap {
    param([AllowNull()][object[]] $Modules)

    $map = [System.Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
    foreach ($module in @($Modules)) {
        $files = Get-InventoryPropertyValue -Object $module -Name 'files'
        foreach ($file in @($files)) {
            $path = Get-InventoryPropertyValue -Object $file -Name 'path'
            $hash = Get-InventoryPropertyValue -Object $file -Name 'hash'
            if ($null -eq $path -or $null -eq $hash) { continue }
            $map[[string]$path] = [string]$hash
        }
    }
    return ,$map
}

function Test-StaleLockfilePath {
    param([Parameter(Mandatory = $true)][string] $RelativePath)

    $leaf = $RelativePath.Substring($RelativePath.LastIndexOf('/') + 1)
    if ($leaf -like '*.sln') { return $true }
    return ($script:StaleLockfileNames -contains $leaf)
}

function Get-ModuleMapChanges {
    param(
        [AllowNull()][object[]] $CurrentModules,
        [AllowNull()][object[]] $BaselineModules
    )

    $current = Get-ModuleFileHashMap -Modules $CurrentModules
    $baseline = Get-ModuleFileHashMap -Modules $BaselineModules
    $added = [System.Collections.Generic.List[string]]::new()
    $changed = [System.Collections.Generic.List[string]]::new()
    $removed = [System.Collections.Generic.List[string]]::new()
    foreach ($path in $current.Keys) {
        if (-not $baseline.ContainsKey($path)) {
            $added.Add($path)
        }
        elseif ($baseline[$path] -cne $current[$path]) {
            $changed.Add($path)
        }
    }
    foreach ($path in $baseline.Keys) {
        if (-not $current.ContainsKey($path)) { $removed.Add($path) }
    }

    $sortedAdded = [string[]]@($added); [Array]::Sort($sortedAdded, [StringComparer]::Ordinal)
    $sortedChanged = [string[]]@($changed); [Array]::Sort($sortedChanged, [StringComparer]::Ordinal)
    $sortedRemoved = [string[]]@($removed); [Array]::Sort($sortedRemoved, [StringComparer]::Ordinal)
    return [pscustomobject]@{
        Added   = $sortedAdded
        Changed = $sortedChanged
        Removed = $sortedRemoved
    }
}

function Get-SensitiveSafeNoteText {
    param([AllowEmptyString()][string] $Text)
    if ($Text -match $script:InventorySensitiveContentPattern) {
        return $script:InventorySensitiveSummaryRedacted
    }
    return $Text
}

function Get-GapsLineContent {
    param([AllowEmptyString()][string] $Line)

    $text = $Line
    if ($text.StartsWith($script:LegacyPreservedNotePrefix, [System.StringComparison]::Ordinal)) {
        $text = $text.Substring($script:LegacyPreservedNotePrefix.Length)
    }
    $text = [regex]::Replace($text, '\s*<!--.*?-->\s*$', '')
    return $text.Trim()
}

function Get-PreservedBlockingLines {
    param([string] $GapsPath)

    if (-not (Test-Path -LiteralPath $GapsPath)) {
        return @()
    }

    $lines = @(Get-Content -LiteralPath $GapsPath -Encoding UTF8)
    $preserved = [System.Collections.Generic.List[string]]::new()
    foreach ($rawLine in $lines) {
        $line = Get-GapsLineContent -Line $rawLine
        if ($line -match '^(\s*-\s+\[[ xX]\]\s+BLOCKING:)(.*)$') {
            $prefix = $Matches[1]
            $body = $Matches[2].Trim()
            if ([string]::IsNullOrEmpty($body)) {
                [void]$preserved.Add($prefix)
            }
            else {
                [void]$preserved.Add(('{0} {1}' -f $prefix, (Get-SensitiveSafeNoteText -Text $body)))
            }
        }
    }
    return @($preserved)
}

function Test-PriorSnapshotHasSourceBaseline {
    param([AllowNull()][object] $InventoryObject)

    if ($null -eq $InventoryObject) { return $false }
    $names = @($InventoryObject.PSObject.Properties.Name)
    if ($names -contains 'sources') {
        $bucketName = 'sources'
    }
    elseif ($names -contains 'files') {
        # Legacy v1 snapshot: accepted as a baseline only when it carries entries.
        $bucketName = 'files'
    }
    else {
        return $false
    }

    $bucket = $InventoryObject.$bucketName
    if ($null -eq $bucket -or $bucket -is [string] -or $bucket -isnot [System.Collections.IEnumerable]) {
        return $false
    }
    return (@($bucket).Count -gt 0)
}

function Get-PriorSnapshotIntegrity {
    param(
        [AllowEmptyCollection()][object[]] $PriorSources = @(),
        [Parameter(Mandatory = $true)][hashtable] $CurrentByPath,
        [Parameter(Mandatory = $true)][string] $RepoRoot,
        [Parameter(Mandatory = $true)][bool] $SkipHashlessEntries,
        [System.Collections.Generic.List[string]] $ReparseHits = $null
    )

    $hashMissing = 0
    foreach ($previous in @($PriorSources)) {
        if ($null -eq $previous -or $previous -is [string]) {
            if (-not $SkipHashlessEntries) { $hashMissing++ }
            continue
        }
        $previousPath = ([string]$previous.path -replace '\\', '/')
        $hasHash = ($previous.PSObject.Properties.Name -contains 'hash') -and -not [string]::IsNullOrWhiteSpace([string]$previous.hash)
        if ([string]::IsNullOrWhiteSpace($previousPath) -or -not $hasHash) {
            if (-not $SkipHashlessEntries) { $hashMissing++ }
            continue
        }
        if ($CurrentByPath.ContainsKey($previousPath)) { continue }

        if (-not (Test-SourcePathUnderRepo -RepoRoot $RepoRoot -RelativePath $previousPath)) { continue }
        $fullPath = Resolve-InventorySourceFullPath -RepoRoot $RepoRoot -RelativePath $previousPath
        if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) { continue }
        if ((Test-InventoryPathHasReparsePoint -RepoRoot $RepoRoot -FullPath $fullPath) -and $null -ne $ReparseHits) {
            $ReparseHits.Add($previousPath)
        }
    }

    return [pscustomobject]@{ HashMissing = $hashMissing }
}

function Get-GapsGeneratedLinePatterns {
    $patterns = [System.Collections.Generic.List[string]]::new()
    foreach ($templateLine in @(($script:GapsTemplate + "`n" + $script:LegacyGapsTemplate) -split "`n")) {
        $line = $templateLine.TrimEnd("`r")
        # Lines that are only a section token carry human content; they are not generated lines.
        if ($line -match '^<<[A-Z]+>>$') { continue }
        $pieces = @([regex]::Split($line, '<<[A-Z]+>>') | ForEach-Object { [regex]::Escape($_) })
        [void]$patterns.Add('^' + ($pieces -join '.*?') + '$')
    }
    [void]$patterns.Add('^' + [regex]::Escape($script:GapsEmptyMarker) + '$')
    return @($patterns)
}

function Get-SafeGapEntryText {
    param(
        [Parameter(Mandatory = $true)][string] $Head,
        [AllowEmptyString()][string] $Body
    )

    $safeBody = Get-SensitiveSafeNoteText -Text $Body.Trim()
    return ('{0} {1}' -f $Head, $safeBody).TrimEnd()
}

function Get-PreservedGapSections {
    param([string] $GapsPath)

    $conflicts = [System.Collections.Generic.List[string]]::new()
    $openGaps = [System.Collections.Generic.List[string]]::new()
    $notes = [System.Collections.Generic.List[string]]::new()

    if (Test-Path -LiteralPath $GapsPath) {
        $generatedPatterns = @(Get-GapsGeneratedLinePatterns)
        foreach ($rawLine in @(Get-Content -LiteralPath $GapsPath -Encoding UTF8)) {
            $line = Get-GapsLineContent -Line $rawLine
            if ([string]::IsNullOrEmpty($line)) { continue }
            if ($line -match '^-\s+\[[ xX]\]\s+BLOCKING:') { continue }
            $isGenerated = $false
            foreach ($pattern in $generatedPatterns) { if ($line -match $pattern) { $isGenerated = $true; break } }
            if ($isGenerated) { continue }
            if ($line -match '^-\s+\[([ xX])\]\s+Conflict:(.*)$') {
                [void]$conflicts.Add((Get-SafeGapEntryText -Head ('- [{0}] Conflict:' -f $Matches[1]) -Body $Matches[2]))
            }
            elseif ($line -match '^-\s+\[ \]\s*(.*)$') {
                [void]$openGaps.Add((Get-SafeGapEntryText -Head '- [ ]' -Body $Matches[1]))
            }
            elseif ($line -match '^-\s+\[[xX]\]') {
                continue
            }
            else {
                [void]$notes.Add((Get-SensitiveSafeNoteText -Text $line))
            }
        }
    }

    return [pscustomobject]@{
        Conflicts = @($conflicts | Select-Object -Unique)
        OpenGaps  = @($openGaps | Select-Object -Unique)
        Notes     = @($notes | Select-Object -Unique)
    }
}

function Format-GapsSectionBody {
    param([AllowEmptyCollection()][string[]] $Lines)

    $items = @($Lines)
    if ($items.Count -gt 0) { return ($items -join "`n") }
    return $script:GapsEmptyMarker
}

function Update-GapsMarkdownStubs {
    param(
        [Parameter(Mandatory = $true)][string] $GapsPath,
        [Parameter(Mandatory = $true)][bool] $OpenApiDetected,
        [Parameter(Mandatory = $true)][bool] $DatabaseDetected,
        [Parameter(Mandatory = $true)][bool] $UiKitDetected,
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]] $StackHints,
        [AllowEmptyCollection()][string[]] $PreservedBlockingLines = @(),
        [AllowEmptyCollection()][string[]] $PreservedConflictLines = @(),
        [AllowEmptyCollection()][string[]] $PreservedOpenGapLines = @(),
        [AllowEmptyCollection()][string[]] $PreservedNoteLines = @()
    )

    $hintList = @()
    if ($null -ne $StackHints) {
        $hintList = @($StackHints)
    }
    $openapiHint = if ($OpenApiDetected) { 'yes' } else { 'no' }
    $dbHint = if ($DatabaseDetected) { 'yes' } else { 'no' }
    $uiHint = if ($UiKitDetected) { 'yes' } else { 'no' }
    $stackText = if ($hintList.Length -gt 0) { ($hintList -join ', ') } else { 'unknown' }

    $blockingSection = if ($PreservedBlockingLines.Count -gt 0) {
        ($PreservedBlockingLines -join "`n")
    }
    else {
        '_(none)_'
    }

    $conflictsSection = Format-GapsSectionBody -Lines $PreservedConflictLines
    $openGapsSection = Format-GapsSectionBody -Lines $PreservedOpenGapLines
    $notesSection = Format-GapsSectionBody -Lines $PreservedNoteLines

    $content = $script:GapsTemplate.Replace('<<STACK>>', $stackText).Replace('<<OPENAPI>>', $openapiHint).Replace('<<DATABASE>>', $dbHint).Replace('<<UI>>', $uiHint).Replace('<<BLOCKING>>', $blockingSection).Replace('<<CONFLICTS>>', $conflictsSection).Replace('<<OPENGAPS>>', $openGapsSection).Replace('<<NOTES>>', $notesSection)
    $content = $content -replace "`r`n", "`n"

    Write-InventoryFileAndVerify -Path $GapsPath -Content $content
}

function Add-RefreshHistoryEntry {
    param(
        [Parameter(Mandatory = $true)][string] $HistoryPath,
        [Parameter(Mandatory = $true)][string] $RepoName,
        [Parameter(Mandatory = $true)][string] $HistoryAction,
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]] $Hints
    )

    $hintList = @()
    if ($null -ne $Hints) {
        $hintList = @($Hints)
    }

    $entry = [ordered]@{
        at     = (Get-Date).ToUniversalTime().ToString('o')
        action = $HistoryAction
        repo   = $RepoName
        hints  = @($hintList)
    } | ConvertTo-Json -Compress

    $existing = if (Test-Path -LiteralPath $HistoryPath) { [System.IO.File]::ReadAllText($HistoryPath, (Get-Utf8NoBomEncoding)) } else { '' }
    $content = $existing + $entry + "`n"
    Write-InventoryFileAndVerify -Path $HistoryPath -Content $content
}

if ([string]::IsNullOrWhiteSpace($RepoPath)) {
    throw 'RepoPath is required when the inventory script is run from an installed toolkit package.'
}

$runStartedAt = (Get-Date).ToUniversalTime().ToString('o')
$pathEscapeHits = [System.Collections.Generic.List[string]]::new()
$governanceStatus = $script:InventoryStatusReady
$governanceReason = $script:InventoryReasonReady
$exitCode = $script:InventoryExitReady

if ([string]::IsNullOrWhiteSpace($RepoPath) -or -not (Test-Path -LiteralPath $RepoPath -PathType Container)) {
    throw ("{0} (RepoPath={1})" -f $script:InventoryReasonInvalidRoot, $RepoPath)
}

$repoRoot = (Resolve-Path -LiteralPath $RepoPath).Path
$repoName = Split-Path -Leaf $repoRoot

if ([string]::IsNullOrWhiteSpace($BankPath)) {
    $BankPath = Join-Path $repoRoot 'memory-bank'
}

if (-not (Test-Path -LiteralPath $BankPath)) {
    if (-not $AllowCreateInventory) {
        throw ("BankPath not found: {0}. Pass -AllowCreateInventory to create .inventory/." -f $BankPath)
    }

    New-Item -ItemType Directory -Path $BankPath -Force | Out-Null
}

if (-not (Test-Path -LiteralPath $BankPath -PathType Container)) {
    throw ("{0} (BankPath={1})" -f $script:InventoryReasonInvalidRoot, $BankPath)
}

$bankRoot = (Resolve-Path -LiteralPath $BankPath).Path
$inventoryDir = Join-Path $bankRoot '.inventory'
$sourcesPath = Join-Path $inventoryDir 'sources.json'
$gapsPath = Join-Path $inventoryDir 'gaps.md'
$historyPath = Join-Path $inventoryDir 'refresh-history.jsonl'

# Contracted writes: only under bank_root/.inventory (never app sources).
$inventoryDirFull = [System.IO.Path]::GetFullPath($inventoryDir)
if (-not (Test-IsPathUnderOrEqual -ChildPath $inventoryDirFull -ParentPath $bankRoot)) {
    throw ("Inventory directory escapes bank root: {0}" -f $inventoryDir)
}

if (-not (Test-Path -LiteralPath $inventoryDir)) {
    if (-not $AllowCreateInventory) {
        throw ("Inventory directory missing: {0}. Pass -AllowCreateInventory." -f $inventoryDir)
    }

    New-Item -ItemType Directory -Path $inventoryDir -Force | Out-Null
}

$existingInventory = $null
$existingUnreadable = $false
$priorSnapshotPresent = Test-Path -LiteralPath $sourcesPath
if ($priorSnapshotPresent) {
    try {
        $existingInventory = Get-Content -LiteralPath $sourcesPath -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    catch {
        $existingUnreadable = $true
        Write-Warning ("Existing sources.json could not be parsed; using default discovery only: {0}" -f $_.Exception.Message)
    }
}
# An empty, null, or source-less prior snapshot is not a baseline: drift cannot be anchored to it.
$priorSnapshotInvalid = $priorSnapshotPresent -and -not $existingUnreadable -and -not (Test-PriorSnapshotHasSourceBaseline -InventoryObject $existingInventory)

$relativePaths = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$bloatedReset = $false
if ($null -ne $existingInventory -and -not $priorSnapshotInvalid) {
    $existingPaths = @(Get-PathsFromExistingInventory -InventoryObject $existingInventory -PathEscapeHits $pathEscapeHits)
    # Never re-merge a full-tree dump (refresh-light / refresh / create). Prefer curated discovery.
    if ($existingPaths.Count -gt $script:InventoryMaxMergedSources) {
        $bloatedReset = $true
    }
    else {
        foreach ($path in $existingPaths) {
            [void]$relativePaths.Add($path)
        }
    }
}

$reparseHits = [System.Collections.Generic.List[string]]::new()
foreach ($path in @(Get-DefaultInventoryRelativePaths -RepoRoot $repoRoot -PathEscapeHits $pathEscapeHits -ReparseHits $reparseHits)) {
    [void]$relativePaths.Add($path)
}
$orderedRelativePaths = [string[]]@($relativePaths)
[Array]::Sort($orderedRelativePaths, [StringComparer]::Ordinal)
$omittedSourceCount = [Math]::Max(0, $orderedRelativePaths.Count - $script:InventoryMaxMergedSources)
if ($omittedSourceCount -gt 0) {
    $orderedRelativePaths = $orderedRelativePaths[0..($script:InventoryMaxMergedSources - 1)]
}

$sourceEntries = [System.Collections.Generic.List[object]]::new()
$priorHashMissing = 0
$incompleteHash = $false

$moduleExcludePrefix = ''
if (Test-IsPathUnderOrEqual -ChildPath $bankRoot -ParentPath $repoRoot) {
    $moduleExcludePrefix = Convert-ToInventoryRelativePath -FullPath $bankRoot -RootPath $repoRoot
}
$moduleHashByPath = @{}
$moduleHashFailures = [System.Collections.Generic.List[string]]::new()
$repositoryFiles = @(Get-RepositoryFileList -RepoRoot $repoRoot -ExcludeRelativePrefix $moduleExcludePrefix -ReparseHits $reparseHits)
$modules = @(Get-ModuleMap -RepoRoot $repoRoot -RelativePaths $repositoryFiles -HashByPath $moduleHashByPath -HashFailures $moduleHashFailures)
if ($moduleHashFailures.Count -gt 0) {
    $incompleteHash = $true
}
foreach ($relativePath in $orderedRelativePaths) {
    if (-not (Test-SourcePathUnderRepo -RepoRoot $repoRoot -RelativePath $relativePath)) {
        [void]$pathEscapeHits.Add(($relativePath -replace '\\', '/'))
        continue
    }

    $fullPath = Resolve-InventorySourceFullPath -RepoRoot $repoRoot -RelativePath $relativePath
    if (Test-InventoryPathHasReparsePoint -RepoRoot $repoRoot -FullPath $fullPath) {
        [void]$reparseHits.Add(($relativePath -replace '\\', '/'))
        continue
    }
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
        continue
    }

    try {
        $item = Get-Item -LiteralPath $fullPath -ErrorAction Stop
    }
    catch {
        $incompleteHash = $true
        continue
    }
    $hash = $null
    if ($moduleHashByPath.ContainsKey($relativePath)) {
        $hash = $moduleHashByPath[$relativePath]
    }
    else {
        try {
            $hash = Get-FileSha256Hex -LiteralPath $fullPath
        }
        catch {
            $incompleteHash = $true
            continue
        }
    }

    if ([string]::IsNullOrWhiteSpace($hash) -or ($hash -notmatch $script:Sha256HexPattern)) {
        $incompleteHash = $true
        continue
    }

    $sourceEntries.Add([ordered]@{
            path           = ($relativePath -replace '\\', '/')
            last_write_utc = $item.LastWriteTimeUtc.ToString('o')
            length         = $item.Length
            hash           = $hash
            summary        = (Get-FileSummaryHeuristic -LiteralPath $fullPath -RelativePath $relativePath)
        })
}

$sortedPaths = @($sourceEntries | ForEach-Object { $_.path })
if ($null -eq $sortedPaths) {
    $sortedPaths = @()
}
$stackHints = @(Get-StackHintsFromPaths -RelativePaths $sortedPaths)
$moduleKinds = @($modules | ForEach-Object { [string]$_.kind } | Where-Object { $_ -ne $script:ModuleKindOther })
$stackHints = @(@($stackHints) + $moduleKinds | Sort-Object -Unique)

# Prior entries without sha256 count as prior_hash_missing. Legacy v1 `files` entries and a bloated reset are exempt.
# The baseline bucket is `sources`, or legacy `files` when no `sources` key exists (same as Test-PriorSnapshotHasSourceBaseline).
if (-not $priorSnapshotInvalid -and $null -ne $existingInventory) {
    $priorBucketName = if ($existingInventory.PSObject.Properties.Name -contains 'sources') { 'sources' } else { 'files' }
    $currentByPath = @{}
    foreach ($entry in @($sourceEntries)) { $currentByPath[[string]$entry.path] = $entry }
    $skipHashless = $bloatedReset -or ($priorBucketName -eq 'files')
    $priorIntegrity = Get-PriorSnapshotIntegrity -PriorSources @($existingInventory.$priorBucketName) -CurrentByPath $currentByPath -RepoRoot $repoRoot -SkipHashlessEntries $skipHashless -ReparseHits $reparseHits
    $priorHashMissing = [int]$priorIntegrity.HashMissing
}
if ($null -eq $stackHints) {
    $stackHints = @()
}
$inventoryHash = Get-InventoryAggregateHash -SourceEntries @($sourceEntries.ToArray())
$inventorySummary = Get-InventoryAggregateSummary -SourceEntries @($sourceEntries.ToArray()) -StackHints $stackHints

$baselinePath = Join-Path $inventoryDir $script:BaselineFileName
$changesPath = Join-Path $inventoryDir $script:ChangesFileName
$gatePathResolved = if ([string]::IsNullOrWhiteSpace($CoverageGatePath)) { Join-Path $scriptDir $script:CoverageGateFileName } else { $CoverageGatePath }

$openApiPath = Get-OpenApiSignalPath -RepoRoot $repoRoot -RepositoryFiles $repositoryFiles -ExcludePrefix $moduleExcludePrefix
$dbSignalPath = Get-DatabaseMigrationSignalPath -RepoRoot $repoRoot -RepositoryFiles $repositoryFiles -ExcludePrefix $moduleExcludePrefix
$uiSignalPath = Get-UiKitSignalPath -RepoRoot $repoRoot
$phase2Lines = [System.Collections.Generic.List[string]]::new()
$missingDocuments = [System.Collections.Generic.List[string]]::new()
foreach ($signal in @(
        @{ Document = 'api-contracts.md'; SignalPath = $openApiPath },
        @{ Document = 'database-schema.md'; SignalPath = $dbSignalPath },
        @{ Document = 'component-catalog.md'; SignalPath = $uiSignalPath }
    )) {
    if ($null -eq $signal.SignalPath) { continue }
    if (Test-Path -LiteralPath (Join-Path $bankRoot $signal.Document) -PathType Leaf) { continue }
    [void]$phase2Lines.Add(('- [ ] BLOCKING: {0} required (signal: {1})' -f $signal.Document, $signal.SignalPath))
    [void]$missingDocuments.Add($signal.Document)
}

$preservedSections = Get-PreservedGapSections -GapsPath $gapsPath
$preservedBlocking = @(Get-PreservedBlockingLines -GapsPath $gapsPath | Where-Object {
        $_ -notmatch $script:InventoryDriftLinePattern -and $_ -notmatch $script:InventoryPhase2LinePattern
    })
$humanBlockingCount = @($preservedBlocking | Where-Object { $_ -match $script:InventoryUncheckedBlockingPattern }).Count
$preservedBlocking = @($preservedBlocking) + @($phase2Lines)

Update-GapsMarkdownStubs `
    -GapsPath $gapsPath `
    -OpenApiDetected ($null -ne $openApiPath) `
    -DatabaseDetected ($null -ne $dbSignalPath) `
    -UiKitDetected ($null -ne $uiSignalPath) `
    -StackHints $stackHints `
    -PreservedBlockingLines $preservedBlocking `
    -PreservedConflictLines $preservedSections.Conflicts `
    -PreservedOpenGapLines $preservedSections.OpenGaps `
    -PreservedNoteLines $preservedSections.Notes

Add-RefreshHistoryEntry -HistoryPath $historyPath -RepoName $repoName -HistoryAction $Action -Hints $stackHints

$modulesPayload = [ordered]@{
    schema_version = $script:ModulesSchemaVersion
    modules        = @($modules)
}
$modulesText = ($modulesPayload | ConvertTo-Json -Depth 6 -Compress)
Write-InventoryFileAndVerify -Path (Join-Path $inventoryDir $script:ModulesFileName) -Content $modulesText

if ($Action -in @('create', 'refresh', 'refresh-light')) {
    $runPayload = [ordered]@{
        schema_version = $script:RunSchemaVersion
        run_id         = [guid]::NewGuid().ToString()
        mode           = $Action
        started_at     = $runStartedAt
        modules_hash   = (Get-ModulesFingerprint -Modules $modules)
    }
    Write-InventoryFileAndVerify -Path (Join-Path $inventoryDir $script:RunFileName) -Content ($runPayload | ConvertTo-Json -Depth 4 -Compress)
}

$priorChangesDocument = Read-InventoryJsonOrNull -Path $changesPath
$lastFullReviewUtc = ConvertTo-InventoryUtcDateTime -Value (Get-InventoryPropertyValue -Object $priorChangesDocument -Name 'last_full_review')
$baselinePresent = Test-Path -LiteralPath $baselinePath -PathType Leaf
$baselineUnreadable = $false
$baselineModules = @()
if ($baselinePresent) {
    $baselineDocument = Read-InventoryJsonOrNull -Path $baselinePath
    $baselineModulesValue = Get-InventoryPropertyValue -Object $baselineDocument -Name 'modules'
    if ($null -eq $baselineModulesValue) {
        $baselineUnreadable = $true
    }
    else {
        $baselineModules = $baselineModulesValue
    }
}
$baselineActive = $baselinePresent -and -not $baselineUnreadable

$baselineSinceUtc = $null
if ($baselineActive) {
    $changesDocument = Read-InventoryJsonOrNull -Path $changesPath
    $baselineSinceUtc = ConvertTo-InventoryUtcDateTime -Value (Get-InventoryPropertyValue -Object $changesDocument -Name 'since')
    if ($null -eq $baselineSinceUtc) {
        $baselineSinceUtc = (Get-Item -LiteralPath $baselinePath).LastWriteTimeUtc
    }
}

$changeSet = [pscustomobject]@{ Added = @(); Changed = @(); Removed = @() }
if ($baselineActive) {
    $changeSet = Get-ModuleMapChanges -CurrentModules $modules -BaselineModules $baselineModules
}

if (-not $baselineUnreadable) {
    $changesSinceText = ''
    if ($null -ne $baselineSinceUtc) { $changesSinceText = $baselineSinceUtc.ToString('o') }
    $changesPayload = [ordered]@{
        since   = $changesSinceText
        added   = @($changeSet.Added)
        changed = @($changeSet.Changed)
        removed = @($changeSet.Removed)
    }
    if (-not $baselinePresent) { $changesPayload['baseline'] = $false }
    if ($null -ne $lastFullReviewUtc) { $changesPayload['last_full_review'] = $lastFullReviewUtc.ToString('o') }
    Write-InventoryFileAndVerify -Path $changesPath -Content ($changesPayload | ConvertTo-Json -Depth 4 -Compress)
}

$integrityFailure = $null
if ($pathEscapeHits.Count -gt 0) {
    $integrityFailure = $script:InventoryReasonPathEscape
}
elseif ($reparseHits.Count -gt 0) {
    $integrityFailure = ('{0}: {1}' -f $script:InventoryReasonReparsePoint, (@($reparseHits | Sort-Object -Unique) -join ', '))
}
elseif ($omittedSourceCount -gt 0) {
    $integrityFailure = ('source_limit_exceeded: {0} source(s) omitted; limit {1}' -f $omittedSourceCount, $script:InventoryMaxMergedSources)
}
elseif ($incompleteHash) {
    $integrityFailure = $script:InventoryReasonIncompleteHash
}
elseif ($existingUnreadable) {
    $integrityFailure = $script:InventoryReasonUnreadablePrior
}
elseif ($priorSnapshotInvalid) {
    $integrityFailure = $script:InventoryReasonPriorSnapshotInvalid
}
elseif ($priorHashMissing -gt 0) {
    $integrityFailure = ('prior_hash_missing: {0} prior source entr(y/ies) lack sha256; source drift cannot be checked' -f $priorHashMissing)
}
elseif ($sourceEntries.Count -lt 1) {
    $integrityFailure = $script:InventoryReasonNoSources
}
elseif ($baselineUnreadable) {
    $integrityFailure = $script:InventoryReasonBaselineUnreadable
}

$staleDays = 90
if ($null -ne $existingInventory -and ($existingInventory.PSObject.Properties.Name -contains 'stale_days')) {
    $staleDays = [int]$existingInventory.stale_days
}
$previousSnapshotUtc = ConvertTo-InventoryUtcDateTime -Value (Get-InventoryPropertyValue -Object $existingInventory -Name 'generated_at')

$closeAdvanced = $false
$closeGateReason = $null
$closeUtc = (Get-Date).ToUniversalTime()
if ($Action -eq 'close' -and $null -eq $integrityFailure) {
    if (-not (Test-Path -LiteralPath $gatePathResolved -PathType Leaf)) {
        $closeGateReason = ($script:InventoryReasonCoverageGateMissing -f $gatePathResolved)
    }
    else {
        $gateMode = if ([string]::IsNullOrWhiteSpace($Mode)) { 'refresh' } else { $Mode }
        $hostExecutable = (Get-Process -Id $PID).Path
        & $hostExecutable -NoProfile -File $gatePathResolved -RepoPath $repoRoot -BankPath $bankRoot -Mode $gateMode
        if ($LASTEXITCODE -ne 0) {
            $closeGateReason = ($script:InventoryReasonCoverageGateNotPassed -f $LASTEXITCODE)
        }
    }

    if ($null -eq $closeGateReason) {
        Write-InventoryFileAndVerify -Path $baselinePath -Content $modulesText
        if ($Mode -ne 'refresh-light') { $lastFullReviewUtc = $closeUtc }
        $closedChanges = [ordered]@{
            since   = $closeUtc.ToString('o')
            added   = @()
            changed = @()
            removed = @()
        }
        if ($null -ne $lastFullReviewUtc) { $closedChanges['last_full_review'] = $lastFullReviewUtc.ToString('o') }
        Write-InventoryFileAndVerify -Path $changesPath -Content ($closedChanges | ConvertTo-Json -Depth 4 -Compress)
        $closeAdvanced = $true
    }
}

$staleLockfiles = @()
$ageAnchorUtc = $previousSnapshotUtc
if ($closeAdvanced) {
    $ageAnchorUtc = $closeUtc
}
elseif ($baselineActive) {
    $ageAnchorUtc = $baselineSinceUtc
    $staleLockfiles = @(@($changeSet.Added) + @($changeSet.Changed) | Where-Object { Test-StaleLockfilePath -RelativePath $_ })
}
elseif ($null -ne $previousSnapshotUtc) {
    $staleLockfiles = @($repositoryFiles | Where-Object {
            (Test-StaleLockfilePath -RelativePath $_) -and
            ([System.IO.File]::GetLastWriteTimeUtc((Resolve-InventorySourceFullPath -RepoRoot $repoRoot -RelativePath $_)) -gt $previousSnapshotUtc)
        })
}
if ($null -ne $lastFullReviewUtc) { $ageAnchorUtc = $lastFullReviewUtc }
$isStaleAge = ($null -ne $ageAnchorUtc) -and (((Get-Date).ToUniversalTime() - $ageAnchorUtc).TotalDays -gt $staleDays)

$pendingCount = 0
if (-not $closeAdvanced) {
    $pendingCount = @($changeSet.Added).Count + @($changeSet.Changed).Count + @($changeSet.Removed).Count
}

$statusReason = $null
if ($null -ne $integrityFailure) {
    $statusReason = $integrityFailure
}
elseif ($null -ne $closeGateReason) {
    $statusReason = $closeGateReason
}
elseif ($humanBlockingCount -gt 0) {
    $statusReason = ($script:InventoryReasonHumanBlocking -f $humanBlockingCount)
}
elseif ($missingDocuments.Count -gt 0) {
    $statusReason = ($script:InventoryReasonMissingDocument -f ($missingDocuments -join ', '))
}
elseif ($staleLockfiles.Count -gt 0) {
    $statusReason = ($script:InventoryReasonStaleLockfile -f (@($staleLockfiles) -join ', '))
}
elseif ($pendingCount -gt 0) {
    $statusReason = ($script:InventoryReasonPendingChanges -f $pendingCount)
}
elseif ($isStaleAge) {
    $statusReason = ($script:InventoryReasonStaleAge -f $staleDays)
}

if ($null -ne $statusReason) {
    $governanceStatus = $script:InventoryStatusNotReady
    $governanceReason = $statusReason
    $exitCode = $script:InventoryExitNotReady
}
else {
    $governanceStatus = $script:InventoryStatusReady
    $governanceReason = $script:InventoryReasonReady
    $exitCode = $script:InventoryExitReady
    if ($bloatedReset) {
        $governanceReason = ('{0}; {1}' -f $script:InventoryReasonReady, ($script:InventoryReasonBloatedReset -f $script:InventoryMaxMergedSources))
    }
}

$skillsRoot = Join-Path $repoRoot 'core/skills'
$skillCount = 0
if (Test-Path -LiteralPath $skillsRoot) {
    $skillCount = @(Get-ChildItem -LiteralPath $skillsRoot -Directory |
        Where-Object { $_.Name -ne '_shared' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'SKILL.md')) }).Count
}

$validationRoot = Join-Path $repoRoot 'scripts/validation'
$assertScriptCount = 0
if (Test-Path -LiteralPath $validationRoot) {
    $assertScriptCount = @(Get-ChildItem -LiteralPath $validationRoot -Filter 'Assert-*.ps1' -File).Count
}

# Portable paths only in sources.json (versioned under memory-bank/) — never OS absolute / machine-local roots.
$portableRepoPath = '.'
$portableBankPath = 'memory-bank'
if (Test-IsPathUnderOrEqual -ChildPath $bankRoot -ParentPath $repoRoot) {
    $bankRelative = Convert-ToInventoryRelativePath -FullPath $bankRoot -RootPath $repoRoot
    if (-not [string]::IsNullOrWhiteSpace($bankRelative)) {
        $portableBankPath = $bankRelative
    }
}

$payload = [ordered]@{
    schema_version      = $script:InventorySchemaVersion
    repo                = $repoName
    repo_path           = $portableRepoPath
    bank_path           = $portableBankPath
    generated_at        = (Get-Date).ToUniversalTime().ToString('o')
    stale_days          = $staleDays
    status              = $governanceStatus
    status_reason       = $governanceReason
    inventory_hash      = $inventoryHash
    inventory_summary   = $inventorySummary
    stack_hints         = @($stackHints)
    skill_count         = $skillCount
    assert_script_count = $assertScriptCount
    sources             = @($sourceEntries)
}

# sources.json is the freshness record; commit it only after the other independent outputs
# have been written and read back successfully.
Write-InventoryGovernancePayload -SourcesPath $sourcesPath -Payload $payload

Write-Host ("Invoke-MemoryBankInventory: status={0}; reason={1}; hash={2}; summary={3}; sources={4} -> {5}" -f `
        $governanceStatus, $governanceReason, $inventoryHash, $inventorySummary, $sourceEntries.Count, $sourcesPath)
exit $exitCode
