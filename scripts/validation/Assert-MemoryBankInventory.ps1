#Requires -Version 5.1
# Tests:
#   Should_Pass_When_InventoryCreatedReady
#   Should_ReconcileLegacyGapsWithoutInventingPendingItems
#   Should_WriteIndexBlock_When_GapsRegenerated
#   Should_PreserveDocsAndIndexOnce_When_GlobalInventoryRepeated
#   Should_ReportTruncation_When_SourceLimitExceeded
#   Should_ReportExcludedReparsePoint
#   Should_MarkNotReady_When_NoSources
#   Should_MarkNotReady_When_PathEscapeSeeded
#   Should_RedactSummary_When_SecretNamedSource
#   Should_MarkPendingChanges_When_SourceDriftsOrDisappears
#   Should_NotIndexSibling_When_PathSharesRepoPrefix
#   Should_BuildModuleMap_When_GitRepositoryFixtureHasCsprojModule
#   Should_BeDeterministic_When_InventoryRunTwice
#   Should_ExcludeIgnoredAndBankFolders_When_GitListsFixture
#   Should_RecogniseDotnet_When_CsprojInModuleMap
#   Should_WriteModulesWithoutContentOrAbsolutePath
#   Should_WalkWithExclusions_When_NotGitWorkTree
#   Should_TrackChangesAcrossRuns_When_FileAddedChangedRemoved
#   Should_KeepBaselineAndPending_When_CloseGateFails
#   Should_ReportCoverageGateMissing_When_CloseGateAbsent
#   Should_ReportHumanBlocking_When_UncheckedBlockingLineKept
#   Should_RemoveLegacyDriftLine_When_CheckedOrUnchecked
#   Should_WritePhase2BlockingLine_When_SignalWithoutDocument
#   Should_NotCountPhase2LineAsHuman_When_HumanBlockingLineAlsoKept
#   Should_ReportStaleAge_When_BaselineOlderThanStaleDays
#   Should_ReportStaleLockfile_When_LockfileNewerOrChanged
#   Should_ReportBaselineUnreadable_When_BaselineCorrupt
#   Should_MarkNotReady_When_PriorHashMissing
#   Should_AnchorAgeOnLastFullReview_When_RefreshLightCloses
#   Should_SignalApiContracts_When_CsprojReferencesSwashbuckle
#   Should_SignalDatabaseSchema_When_CsprojReferencesNpgsqlEfCore
#   Should_NotSignalApiOrDatabase_When_PlainProjectOrBankFilesOnly
$ErrorActionPreference = 'Stop'

$scriptDir = $PSScriptRoot
$libDir = Join-Path (Split-Path -Parent $scriptDir) '_lib'
. (Join-Path $libDir 'ToolkitConstants.ps1')
. (Join-Path $libDir 'Get-ToolkitRepoRoot.ps1')
. (Join-Path $libDir 'New-ToolkitWorkRoot.ps1')
. (Join-Path $libDir 'Resolve-InstallRoot.ps1')
$repoRoot = Get-ToolkitRepoRoot -FromPath $scriptDir
$inv = Join-Path $repoRoot ($script:ToolkitConstant.InvokeMemoryBankInventoryScriptRelativePath -replace '/', [System.IO.Path]::DirectorySeparatorChar)

$ExitReady = 0
$ExitNotReady = 2
$utf8 = New-Object System.Text.UTF8Encoding $false

function Write-Pass { param([string] $Name) Write-Host ("{0}: PASS" -f $Name) }
function Write-Fail { param([string] $Name, [string] $Reason) Write-Error ("{0}: FAIL - {1}" -f $Name, $Reason); exit 1 }

function Get-GapsSectionLines {
    param([string] $Text, [string] $Heading)

    $found = [System.Collections.Generic.List[string]]::new()
    $inside = $false
    foreach ($line in @($Text -split '\r?\n')) {
        if ($line -match '^## ') {
            $inside = ($line -eq ('## ' + $Heading))
            continue
        }
        if ($inside) { [void]$found.Add($line) }
    }
    return @($found)
}

function Invoke-Inventory {
    param([string] $Repo, [string] $Bank, [string] $Action = 'inventory', [string] $Gate = '', [string] $Mode = '')
    $params = @{ RepoPath = $Repo; BankPath = $Bank; AllowCreateInventory = $true; Action = $Action }
    if (-not [string]::IsNullOrEmpty($Gate)) { $params['CoverageGatePath'] = $Gate }
    if (-not [string]::IsNullOrEmpty($Mode)) { $params['Mode'] = $Mode }
    & $inv @params 2>$null 6>$null | Out-Null
    $code = $LASTEXITCODE
    if ($null -eq $code) { $code = 0 }
    $src = Join-Path $Bank '.inventory\sources.json'
    $doc = $null
    if (Test-Path -LiteralPath $src) { $doc = Get-Content -LiteralPath $src -Raw -Encoding UTF8 | ConvertFrom-Json }
    return [pscustomobject]@{ Code = $code; Doc = $doc; Path = $src }
}

function Write-ModuleFixtureFile {
    param([string] $Root, [string] $RelativePath, [string] $Content)

    $full = Join-Path $Root ($RelativePath -replace '/', [System.IO.Path]::DirectorySeparatorChar)
    New-Item -ItemType Directory -Path (Split-Path -Parent $full) -Force | Out-Null
    [System.IO.File]::WriteAllText($full, $Content, $utf8)
}

function New-ModuleFixtureTree {
    param([string] $Root)

    Write-ModuleFixtureFile $Root 'Api/Blip.Api.ModuleAutocred/Blip.Api.ModuleAutocred.csproj' '<Project Sdk="Microsoft.NET.Sdk" />'
    Write-ModuleFixtureFile $Root 'Api/Blip.Api.ModuleAutocred/Controllers/AutocredController.cs' 'class AutocredMarkerController { }'
    Write-ModuleFixtureFile $Root 'Api/Blip.Api.ModuleAutocred/bin/Debug/Blip.Api.dll' 'binary-fixture'
    Write-ModuleFixtureFile $Root 'cache/Snapshot.cs' 'class CacheSnapshotMarker { }'
    Write-ModuleFixtureFile $Root 'scripts/tool.ps1' "Write-Output 'tool'"
    Write-ModuleFixtureFile $Root 'README.md' '# Module fixture'
}

function Read-ModuleMapText {
    param([string] $Bank)

    return [System.IO.File]::ReadAllText((Join-Path $Bank '.inventory\modules.json'), $utf8)
}

function Get-Sha256HexOfText {
    param([string] $Text)

    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha.ComputeHash($utf8.GetBytes($Text))
    }
    finally {
        $sha.Dispose()
    }
    return -join ($hashBytes | ForEach-Object { $_.ToString('x2') })
}

function Get-ModuleFilePaths {
    param([object] $Map)

    return @(@($Map.modules) | ForEach-Object { @($_.files) } | ForEach-Object { [string]$_.path })
}

function Write-GateStub {
    param([string] $Path, [int] $ExitCode)

    $body = @'
param([string] $RepoPath, [string] $BankPath, [string] $Mode)
Set-Content -LiteralPath (Join-Path $PSScriptRoot 'gate-args.txt') -Value ('{0}|{1}' -f $Mode, [System.IO.Path]::GetFileName($BankPath)) -Encoding UTF8
exit __EXIT__
'@
    [System.IO.File]::WriteAllText($Path, $body.Replace('__EXIT__', [string]$ExitCode), $utf8)
}

function Read-BankText {
    param([string] $Bank, [string] $Name)

    return [System.IO.File]::ReadAllText((Join-Path $Bank ('.inventory\' + $Name)), $utf8)
}

function Write-BankText {
    param([string] $Bank, [string] $Name, [string] $Text)

    [System.IO.File]::WriteAllText((Join-Path $Bank ('.inventory\' + $Name)), $Text, $utf8)
}

function Write-GapsFixture {
    param([string] $Bank, [string] $Text)

    New-Item -ItemType Directory -Path (Join-Path $Bank '.inventory') -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $Bank '.inventory\gaps.md'), $Text, $utf8)
}

function Get-GapsLineCount {
    param([string] $Bank, [string] $Line)

    return @(@([System.IO.File]::ReadAllText((Join-Path $Bank '.inventory\gaps.md'), $utf8) -split "`n") | Where-Object { $_.TrimEnd("`r") -ceq $Line }).Count
}

if (-not (Test-Path -LiteralPath $inv)) { Write-Fail 'Should_Pass_When_InventoryCreatedReady' 'missing inventory script' }

$work = New-ToolkitWorkRoot -RepoRoot $repoRoot
try {
    $gatePass = Join-Path $work 'gate-pass.ps1'
    $gateFail = Join-Path $work 'gate-fail.ps1'
    Write-GateStub -Path $gatePass -ExitCode 0
    Write-GateStub -Path $gateFail -ExitCode 2

    # --- create: ready, schema, hashes, portable roots, writes confined to .inventory ---
    $r = Join-Path $work 'ready'
    $b = Join-Path $r 'memory-bank'
    New-Item -ItemType Directory -Path $r -Force | Out-Null
    '# Memory bank inventory fixture' | Set-Content -LiteralPath (Join-Path $r 'README.md') -Encoding UTF8
    $res = Invoke-Inventory $r $b
    $n = 'Should_Pass_When_InventoryCreatedReady'
    if ($res.Code -ne $ExitReady) { Write-Fail $n "exit $($res.Code)" }
    $d = $res.Doc
    if ([int]$d.schema_version -ne 3 -or [string]$d.status -ne 'ready') { Write-Fail $n 'schema/status' }
    if ([string]$d.inventory_hash -notmatch '^[a-f0-9]{64}$') { Write-Fail $n 'inventory_hash' }
    if ([string]$d.repo_path -ne '.' -or [string]$d.bank_path -ne 'memory-bank') { Write-Fail $n 'roots not portable' }
    $e = @($d.sources | Where-Object { $_.path -eq 'README.md' })[0]
    if ($null -eq $e -or [string]$e.hash -notmatch '^[a-f0-9]{64}$' -or [string]$e.summary -notmatch 'Memory bank inventory fixture') { Write-Fail $n 'README entry' }
    $allowed = [System.IO.Path]::GetFullPath((Join-Path $b '.inventory'))
    foreach ($f in @(Get-ChildItem -LiteralPath $r -Recurse -File -Force)) {
        if ($f.Name -ne 'README.md' -and -not $f.FullName.StartsWith($allowed, [System.StringComparison]::OrdinalIgnoreCase)) { Write-Fail $n "write outside .inventory: $($f.FullName)" }
    }
    Write-Pass $n

    $n = 'Should_ReconcileLegacyGapsWithoutInventingPendingItems'
    $gapPath = Join-Path $b '.inventory/gaps.md'
    @'
# Inventory gaps
Preserved note (validity unverified): Legacy migrated note
- [x] project-context filled from evidence
- [ ] api-contracts (OpenAPI/Swagger detected: no)
- [ ] database-schema (EF/Prisma/SQL migrations detected: no)
- [ ] BLOCKING: investigate a real issue
- [ ] Source conflict between docs and code
- [ ] Conflict: README and AGENTS disagree on release flow <!-- bank-gap:generated -->
Real human note
'@ | Set-Content -LiteralPath $gapPath -Encoding UTF8
    $res = Invoke-Inventory $r $b 'refresh'
    $res = Invoke-Inventory $r $b 'refresh'
    $gapText = Get-Content -LiteralPath $gapPath -Raw
    $blockingLines = @(Get-GapsSectionLines -Text $gapText -Heading 'Blocking')
    $conflictLines = @(Get-GapsSectionLines -Text $gapText -Heading 'Conflicts')
    $openLines = @(Get-GapsSectionLines -Text $gapText -Heading 'Open gaps')
    $noteLines = @(Get-GapsSectionLines -Text $gapText -Heading 'Notes')
    if ($gapText -match 'Preserved note' -or $gapText -match '<!--') { Write-Fail $n 'legacy prefix or comment marker written' }
    if ($gapText -match 'project-context filled from evidence') { Write-Fail $n 'obsolete checked stub kept' }
    if (@(Get-GapsSectionLines -Text $gapText -Heading 'Phase 2 / rich contracts' | Where-Object { $_.StartsWith('- [ ] api-contracts (OpenAPI/Swagger detected:', [System.StringComparison]::Ordinal) }).Count -ne 1) { Write-Fail $n 'generated phase 2 stub not written exactly once' }
    if ($gapText -match 'EF/Prisma/SQL migrations detected') { Write-Fail $n 'legacy database signal line kept' }
    if ((Get-GapsLineCount -Bank $b -Line '- [ ] database-schema (database access detected: no)') -ne 1) { Write-Fail $n 'database signal line not regenerated once with the new label' }
    if (@($blockingLines | Where-Object { $_ -eq '- [ ] BLOCKING: investigate a real issue' }).Count -ne 1) { Write-Fail $n 'BLOCKING line not kept once under Blocking' }
    if (@($conflictLines | Where-Object { $_ -eq '- [ ] Conflict: README and AGENTS disagree on release flow' }).Count -ne 1) { Write-Fail $n 'Conflict line missing, duplicated or still commented under Conflicts' }
    if (@($openLines | Where-Object { $_ -eq '- [ ] Source conflict between docs and code' }).Count -ne 1) { Write-Fail $n 'open gap not kept once under Open gaps' }
    if (@($noteLines | Where-Object { $_ -eq 'Real human note' }).Count -ne 1) { Write-Fail $n 'plain note not kept once under Notes' }
    if (@($noteLines | Where-Object { $_ -eq 'Legacy migrated note' }).Count -ne 1) { Write-Fail $n 'legacy prefixed note not migrated once under Notes' }
    Write-Pass $n

    $n = 'Should_WriteIndexBlock_When_GapsRegenerated'
    if ((Get-Content -LiteralPath $gapPath -Raw) -notmatch '(?m)^## Index\s*$') { Write-Fail $n 'gaps.md has no Index block' }
    Write-Pass $n

    # Documentation discovery, repeated runs, and portable global bank.
    $r = Join-Path $work 'docs-source'
    $b = Join-Path $work 'global-bank'
    $docs = Join-Path $r 'docs'
    New-Item -ItemType Directory -Path $docs -Force | Out-Null
    $source = Join-Path $docs 'domain.md'
    [System.IO.File]::WriteAllText($source, 'unique domain fact [link](other.md)', $utf8)
    $before = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash.ToLowerInvariant()
    $n = 'Should_PreserveDocsAndIndexOnce_When_GlobalInventoryRepeated'
    $res = Invoke-Inventory $r $b
    $res = Invoke-Inventory $r $b 'refresh'
    $entries = @($res.Doc.sources | Where-Object { $_.path -eq 'docs/domain.md' })
    if ($res.Code -ne $ExitReady -or $entries.Count -ne 1 -or $entries[0].hash -ne $before -or (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash.ToLowerInvariant() -ne $before -or $res.Doc.repo_path -ne '.' -or $res.Doc.bank_path -ne 'memory-bank') { Write-Fail $n 'source, hash, repetition or portable roots' }
    Write-Pass $n

    $r = Join-Path $work 'source-limit'
    $docs = Join-Path $r 'docs'
    New-Item -ItemType Directory -Path $docs -Force | Out-Null
    foreach ($i in 1..201) { [System.IO.File]::WriteAllText((Join-Path $docs ('{0:D3}.md' -f $i)), 'fixture', $utf8) }
    $n = 'Should_ReportTruncation_When_SourceLimitExceeded'
    $res = Invoke-Inventory $r (Join-Path $r 'memory-bank')
    if ($res.Code -ne $ExitNotReady -or $res.Doc.status_reason -notlike 'source_limit_exceeded:*1 source(s) omitted*' -or @($res.Doc.sources).Count -ne 200) { Write-Fail $n "exit $($res.Code), reason $($res.Doc.status_reason)" }
    Write-Pass $n

    $r = Join-Path $work 'reparse-source'
    $docs = Join-Path $r 'docs'
    New-Item -ItemType Directory -Path $docs -Force | Out-Null
    $target = Join-Path $work 'reparse-target'
    New-Item -ItemType Directory -Path $target -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $target 'hidden.md'), 'outside', $utf8)
    $n = 'Should_ReportExcludedReparsePoint'
    try { New-Item -ItemType SymbolicLink -Path (Join-Path $docs 'linked') -Target $target -ErrorAction Stop | Out-Null; $linkCreated = $true }
    catch { $linkCreated = $false }
    if ($linkCreated) {
        $res = Invoke-Inventory $r (Join-Path $r 'memory-bank')
        if ($res.Code -ne $ExitNotReady -or $res.Doc.status_reason -notmatch 'reparse' -or @($res.Doc.sources | Where-Object { $_.path -like '*hidden.md' }).Count -ne 0) { Write-Fail $n 'reparse not reported or followed' }
        Write-Pass $n
    } else { Write-Host "$($n): SKIP - symbolic link creation unavailable" }

    # --- no sources ---
    $r = Join-Path $work 'empty'
    $b = Join-Path $r 'memory-bank'
    New-Item -ItemType Directory -Path $r -Force | Out-Null
    $res = Invoke-Inventory $r $b
    $n = 'Should_MarkNotReady_When_NoSources'
    if ($res.Code -ne $ExitNotReady -or [string]$res.Doc.status -ne 'not-ready' -or [string]$res.Doc.status_reason -notlike 'no_sources:*') { Write-Fail $n "exit $($res.Code)" }
    Write-Pass $n

    # --- path escape ---
    $r = Join-Path $work 'escape'
    $b = Join-Path $r 'memory-bank'
    New-Item -ItemType Directory -Path (Join-Path $b '.inventory') -Force | Out-Null
    'fixture' | Set-Content -LiteralPath (Join-Path $r 'README.md') -Encoding UTF8
    'secret' | Set-Content -LiteralPath (Join-Path $work 'outside.txt') -Encoding UTF8
    $seed = [ordered]@{ schema_version = 3; sources = @([ordered]@{ path = '../outside.txt' }) }
    [System.IO.File]::WriteAllText((Join-Path $b '.inventory\sources.json'), ($seed | ConvertTo-Json -Depth 6), $utf8)
    $res = Invoke-Inventory $r $b
    $n = 'Should_MarkNotReady_When_PathEscapeSeeded'
    if ($res.Code -ne $ExitNotReady -or [string]$res.Doc.status_reason -notlike 'path_escape:*') { Write-Fail $n "exit $($res.Code) reason $($res.Doc.status_reason)" }
    if (@($res.Doc.sources | Where-Object { [string]$_.path -match '\.\.' }).Count -gt 0) { Write-Fail $n 'escaped path indexed' }
    if ((Get-Content -LiteralPath (Join-Path $work 'outside.txt') -Raw) -notmatch 'secret') { Write-Fail $n 'outside file modified' }
    Write-Pass $n

    # --- secret-named source: summary redacted, file untouched ---
    $r = Join-Path $work 'secret'
    $b = Join-Path $r 'memory-bank'
    New-Item -ItemType Directory -Path (Join-Path $b '.inventory') -Force | Out-Null
    'fixture' | Set-Content -LiteralPath (Join-Path $r 'README.md') -Encoding UTF8
    $sf = [System.IO.Path]::Combine($r, 'credentials.json')
    $payload = 'API_KEY=supersecret-must-not-land-in-summary'
    [System.IO.File]::WriteAllText($sf, $payload, $utf8)
    $seed = [ordered]@{ schema_version = 3; sources = @(
            [ordered]@{ path = 'README.md'; hash = (Get-FileHash -LiteralPath (Join-Path $r 'README.md') -Algorithm SHA256).Hash.ToLowerInvariant() },
            [ordered]@{ path = 'credentials.json'; hash = (Get-FileHash -LiteralPath $sf -Algorithm SHA256).Hash.ToLowerInvariant() }) }
    [System.IO.File]::WriteAllText((Join-Path $b '.inventory\sources.json'), ($seed | ConvertTo-Json -Depth 6), $utf8)
    $res = Invoke-Inventory $r $b
    $n = 'Should_RedactSummary_When_SecretNamedSource'
    $se = @($res.Doc.sources | Where-Object { $_.path -eq 'credentials.json' })[0]
    if ($res.Code -ne $ExitReady -or $null -eq $se) { Write-Fail $n "exit $($res.Code) or entry missing" }
    if ([string]$se.summary -ne '[redacted: secret-named source]') { Write-Fail $n "summary '$($se.summary)'" }
    if ([System.IO.File]::ReadAllText($sf).Trim() -ne $payload) { Write-Fail $n 'secret file modified' }
    Write-Pass $n

    # --- prior entry without sha256: not ready, reason reported ---
    $n = 'Should_MarkNotReady_When_PriorHashMissing'
    $hr = Join-Path $work 'prior-hash'
    $hb = Join-Path $hr 'memory-bank'
    New-Item -ItemType Directory -Path (Join-Path $hb '.inventory') -Force | Out-Null
    'prior hash fixture' | Set-Content -LiteralPath (Join-Path $hr 'README.md') -Encoding UTF8
    $seed = [ordered]@{ schema_version = 3; sources = @([ordered]@{ path = 'README.md' }) }
    [System.IO.File]::WriteAllText((Join-Path $hb '.inventory\sources.json'), ($seed | ConvertTo-Json -Depth 6), $utf8)
    $res = Invoke-Inventory $hr $hb
    if ($res.Code -ne $ExitNotReady -or [string]$res.Doc.status_reason -notlike 'prior_hash_missing:*') { Write-Fail $n "exit $($res.Code) reason $($res.Doc.status_reason)" }
    Write-Pass $n

    # --- drift is pending until an approved close; the baseline is the reference, not the previous run ---
    $r = Join-Path $work 'drift'
    $b = Join-Path $r 'memory-bank'
    New-Item -ItemType Directory -Path $r -Force | Out-Null
    'Drift fixture' | Set-Content -LiteralPath (Join-Path $r 'README.md') -Encoding UTF8
    'Second source' | Set-Content -LiteralPath (Join-Path $r 'AGENTS.md') -Encoding UTF8
    $n = 'Should_MarkPendingChanges_When_SourceDriftsOrDisappears'
    if ((Invoke-Inventory $r $b 'create').Code -ne $ExitReady) { Write-Fail $n 'initial inventory' }
    if ((Invoke-Inventory $r $b 'close' $gatePass 'refresh').Code -ne $ExitReady) { Write-Fail $n 'approved close' }
    if ((Invoke-Inventory $r $b 'refresh-light').Code -ne $ExitReady) { Write-Fail $n 'unchanged refresh must stay ready' }
    'changed' | Add-Content -LiteralPath (Join-Path $r 'README.md') -Encoding UTF8
    $res = Invoke-Inventory $r $b 'refresh-light'
    if ($res.Code -ne $ExitNotReady -or [string]$res.Doc.status_reason -notlike 'pending_changes:*') { Write-Fail $n 'drift not flagged as pending' }
    if (@((Get-Content -LiteralPath (Join-Path $b '.inventory\changes.json') -Raw -Encoding UTF8 | ConvertFrom-Json).changed) -cnotcontains 'README.md') { Write-Fail $n 'changed README not recorded' }
    Remove-Item -LiteralPath (Join-Path $r 'README.md') -Force
    $res = Invoke-Inventory $r $b 'refresh-light'
    if ($res.Code -ne $ExitNotReady -or [string]$res.Doc.status_reason -notlike 'pending_changes:*') { Write-Fail $n 'missing source not flagged as pending' }
    if (@((Get-Content -LiteralPath (Join-Path $b '.inventory\changes.json') -Raw -Encoding UTF8 | ConvertFrom-Json).removed) -cnotcontains 'README.md') { Write-Fail $n 'removed README not recorded' }
    Write-Pass $n

    # --- sibling prefix (repo vs repo-evil) ---
    $p = Join-Path $work 'sibling'
    $r = Join-Path $p 'repo'
    $evil = Join-Path $p 'repo-evil'
    New-Item -ItemType Directory -Path $r, $evil -Force | Out-Null
    'repo-only' | Set-Content -LiteralPath (Join-Path $r 'README.md') -Encoding UTF8
    'evil-marker-should-not-index' | Set-Content -LiteralPath (Join-Path $evil 'README.md') -Encoding UTF8
    $n = 'Should_NotIndexSibling_When_PathSharesRepoPrefix'
    if (Test-IsPathUnderOrEqual -ChildPath $evil -ParentPath $r) { Write-Fail $n 'prefix sibling treated as child' }
    $res = Invoke-Inventory $r (Join-Path $r 'memory-bank')
    if ($res.Code -ne $ExitReady) { Write-Fail $n "exit $($res.Code)" }
    if (@($res.Doc.sources | Where-Object { [string]$_.path -match 'repo-evil' -or [string]$_.summary -match 'evil-marker' }).Count -gt 0) { Write-Fail $n 'sibling indexed' }
    Write-Pass $n

    $gitAvailable = $null -ne (Get-Command git -ErrorAction SilentlyContinue)
    if ($gitAvailable) {
        $g = Join-Path $work 'module-git'
        $gb = Join-Path $g 'memory-bank'
        New-ModuleFixtureTree -Root $g
        [System.IO.File]::WriteAllText((Join-Path $g '.gitignore'), "cache/`nbin/`nobj/`n", $utf8)
        & git -C $g init -q 2>$null | Out-Null

        $n = 'Should_BuildModuleMap_When_GitRepositoryFixtureHasCsprojModule'
        $first = Invoke-Inventory $g $gb
        if ($first.Code -ne $ExitReady) { Write-Fail $n "exit $($first.Code)" }
        $firstText = Read-ModuleMapText -Bank $gb
        $map = $firstText | ConvertFrom-Json
        if ([int]$map.schema_version -ne 1) { Write-Fail $n 'schema_version' }
        $ids = @(@($map.modules) | ForEach-Object { [string]$_.id })
        if (($ids -join '|') -cne '.|Api/Blip.Api.ModuleAutocred|scripts') { Write-Fail $n "module ids: $($ids -join '|')" }
        $api = @(@($map.modules) | Where-Object { [string]$_.id -ceq 'Api/Blip.Api.ModuleAutocred' })[0]
        if ([string]$api.kind -cne 'dotnet') { Write-Fail $n "kind $($api.kind)" }
        $apiPaths = @(@($api.files) | ForEach-Object { [string]$_.path })
        if (($apiPaths -join '|') -cne 'Api/Blip.Api.ModuleAutocred/Blip.Api.ModuleAutocred.csproj|Api/Blip.Api.ModuleAutocred/Controllers/AutocredController.cs') { Write-Fail $n "api files: $($apiPaths -join '|')" }
        foreach ($f in @($api.files)) {
            $full = Join-Path $g ([string]$f.path -replace '/', [System.IO.Path]::DirectorySeparatorChar)
            $expected = (Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash.ToLowerInvariant()
            if ([string]$f.hash -cne $expected) { Write-Fail $n "hash mismatch $($f.path)" }
        }
        $treeLines = [string[]]@(@($api.files) | ForEach-Object { '{0}:{1}' -f [string]$_.path, [string]$_.hash })
        [Array]::Sort($treeLines, [StringComparer]::Ordinal)
        if ([string]$api.tree_hash -cne (Get-Sha256HexOfText -Text ([string]::Join("`n", $treeLines)))) { Write-Fail $n 'tree_hash mismatch' }
        $rootModule = @(@($map.modules) | Where-Object { [string]$_.id -ceq '.' })[0]
        if ([string]$rootModule.kind -cne 'other' -or ((@($rootModule.files) | ForEach-Object { [string]$_.path }) -join '|') -cne '.gitignore|README.md') { Write-Fail $n 'root module kind or files' }
        $scriptsModule = @(@($map.modules) | Where-Object { [string]$_.id -ceq 'scripts' })[0]
        if ([string]$scriptsModule.kind -cne 'other' -or ((@($scriptsModule.files) | ForEach-Object { [string]$_.path }) -join '|') -cne 'scripts/tool.ps1') { Write-Fail $n 'manifest-less module' }
        Write-Pass $n

        $n = 'Should_BeDeterministic_When_InventoryRunTwice'
        $second = Invoke-Inventory $g $gb 'refresh'
        if ($second.Code -ne $ExitReady) { Write-Fail $n "exit $($second.Code)" }
        $secondText = Read-ModuleMapText -Bank $gb
        if ($secondText -cne $firstText) { Write-Fail $n 'modules.json differs between runs' }
        Write-Pass $n

        $n = 'Should_ExcludeIgnoredAndBankFolders_When_GitListsFixture'
        $paths = @(Get-ModuleFilePaths -Map ($secondText | ConvertFrom-Json))
        if (@($paths | Where-Object { $_ -like 'cache/*' -or $_ -like '*/bin/*' -or $_ -like 'memory-bank/*' }).Count -gt 0) { Write-Fail $n 'ignored or bank file listed' }
        Write-Pass $n

        $n = 'Should_RecogniseDotnet_When_CsprojInModuleMap'
        if (@($second.Doc.stack_hints) -cnotcontains 'dotnet') { Write-Fail $n "stack_hints: $(@($second.Doc.stack_hints) -join ',')" }
        Write-Pass $n

        $n = 'Should_WriteModulesWithoutContentOrAbsolutePath'
        if ($secondText -match 'AutocredMarker|CacheSnapshotMarker|binary-fixture|Module fixture') { Write-Fail $n 'file content stored' }
        if ($secondText.Contains($g)) { Write-Fail $n 'absolute repo path stored' }
        if ($secondText -match '[A-Za-z]:[\\/]') { Write-Fail $n 'drive-qualified path stored' }
        Write-Pass $n
    }
    else {
        Write-Host 'Should_BuildModuleMap_When_GitRepositoryFixtureHasCsprojModule: SKIP - git unavailable'
    }

    $n = 'Should_WalkWithExclusions_When_NotGitWorkTree'
    $w = Join-Path $work 'module-walk'
    $wb = Join-Path $w 'memory-bank'
    New-ModuleFixtureTree -Root $w
    Write-ModuleFixtureFile $w 'node_modules/left-pad/package.json' '{}'
    $walk = Invoke-Inventory $w $wb
    if ($walk.Code -ne $ExitReady) { Write-Fail $n "exit $($walk.Code)" }
    $walkMap = Read-ModuleMapText -Bank $wb | ConvertFrom-Json
    $walkIds = @(@($walkMap.modules) | ForEach-Object { [string]$_.id })
    foreach ($required in @('Api/Blip.Api.ModuleAutocred', 'scripts', 'cache')) {
        if ($walkIds -cnotcontains $required) { Write-Fail $n "missing module $required" }
    }
    if (@($walkIds | Where-Object { $_ -match '(^|/)(bin|obj|node_modules|dist|vendor)(/|$)' }).Count -gt 0) { Write-Fail $n 'excluded directory became a module' }
    $walkPaths = @(Get-ModuleFilePaths -Map $walkMap)
    if (@($walkPaths | Where-Object { $_ -match '(^|/)(bin|obj|node_modules)(/|$)' -or $_ -like 'memory-bank/*' }).Count -gt 0) { Write-Fail $n 'excluded or bank file listed' }
    Write-Pass $n

    # --- changes persist across runs; only an approved close clears them and advances the baseline ---
    $cw = Join-Path $work 'changes'
    $cb = Join-Path $cw 'memory-bank'
    New-ModuleFixtureTree -Root $cw
    'agents fixture' | Set-Content -LiteralPath (Join-Path $cw 'AGENTS.md') -Encoding UTF8
    $expectChanges = {
        param([string] $Bank)
        $c = Read-BankText -Bank $Bank -Name 'changes.json' | ConvertFrom-Json
        return ((@($c.added) -join '|') -ceq 'Api/Blip.Api.ModuleAutocred/Controllers/NewController.cs' -and
            (@($c.changed) -join '|') -ceq 'Api/Blip.Api.ModuleAutocred/Controllers/AutocredController.cs' -and
            (@($c.removed) -join '|') -ceq 'README.md')
    }
    $n = 'Should_TrackChangesAcrossRuns_When_FileAddedChangedRemoved'
    if ((Invoke-Inventory $cw $cb 'create').Code -ne $ExitReady) { Write-Fail $n 'create' }
    $closed = Invoke-Inventory $cw $cb 'close' $gatePass 'refresh'
    if ($closed.Code -ne $ExitReady) { Write-Fail $n "close exit $($closed.Code) reason $($closed.Doc.status_reason)" }
    $baselineAfterClose = Read-BankText -Bank $cb -Name 'baseline.json'
    if ($baselineAfterClose -cne (Read-BankText -Bank $cb -Name 'modules.json')) { Write-Fail $n 'baseline is not a copy of modules.json' }
    $closedChanges = Read-BankText -Bank $cb -Name 'changes.json' | ConvertFrom-Json
    if ([string]$closedChanges.since -eq '' -or @($closedChanges.added).Count + @($closedChanges.changed).Count + @($closedChanges.removed).Count -ne 0) { Write-Fail $n 'close did not empty changes' }
    Write-ModuleFixtureFile $cw 'Api/Blip.Api.ModuleAutocred/Controllers/NewController.cs' 'class NewMarkerController { }'
    Write-ModuleFixtureFile $cw 'Api/Blip.Api.ModuleAutocred/Controllers/AutocredController.cs' 'class ChangedMarkerController { }'
    Remove-Item -LiteralPath (Join-Path $cw 'README.md') -Force
    $run1 = Invoke-Inventory $cw $cb 'refresh'
    if ($run1.Code -ne $ExitNotReady -or [string]$run1.Doc.status_reason -notlike 'pending_changes:*') { Write-Fail $n "run1 exit $($run1.Code) reason $($run1.Doc.status_reason)" }
    if (-not (& $expectChanges $cb)) { Write-Fail $n 'first run did not record added, changed and removed' }
    $run2 = Invoke-Inventory $cw $cb 'refresh-light'
    if ($run2.Code -ne $ExitNotReady) { Write-Fail $n "second run exit $($run2.Code)" }
    if (-not (& $expectChanges $cb)) { Write-Fail $n 'changes did not persist to the second run' }
    if ((Read-BankText -Bank $cb -Name 'baseline.json') -cne $baselineAfterClose) { Write-Fail $n 'baseline advanced without close' }
    Write-Pass $n

    $n = 'Should_KeepBaselineAndPending_When_CloseGateFails'
    $failed = Invoke-Inventory $cw $cb 'close' $gateFail 'refresh'
    if ($failed.Code -ne $ExitNotReady -or [string]$failed.Doc.status_reason -notlike 'coverage_gate_not_passed:*') { Write-Fail $n "exit $($failed.Code) reason $($failed.Doc.status_reason)" }
    if ((Read-BankText -Bank $cb -Name 'baseline.json') -cne $baselineAfterClose) { Write-Fail $n 'baseline moved by failing gate' }
    if (-not (& $expectChanges $cb)) { Write-Fail $n 'pending changes cleared by failing gate' }
    $passed = Invoke-Inventory $cw $cb 'close' $gatePass 'refresh-light'
    if ($passed.Code -ne $ExitReady) { Write-Fail $n "approved close exit $($passed.Code) reason $($passed.Doc.status_reason)" }
    $clearedChanges = Read-BankText -Bank $cb -Name 'changes.json' | ConvertFrom-Json
    if (@($clearedChanges.added).Count + @($clearedChanges.changed).Count + @($clearedChanges.removed).Count -ne 0) { Write-Fail $n 'changes not cleared by approved close' }
    if ((Read-BankText -Bank $cb -Name 'baseline.json') -ceq $baselineAfterClose) { Write-Fail $n 'baseline not advanced by approved close' }
    if ((Get-Content -LiteralPath (Join-Path $work 'gate-args.txt') -Raw).Trim() -cne 'refresh-light|memory-bank') { Write-Fail $n 'gate not called with mode and bank' }
    Write-Pass $n

    $n = 'Should_ReportCoverageGateMissing_When_CloseGateAbsent'
    Write-ModuleFixtureFile $cw 'Api/Blip.Api.ModuleAutocred/Controllers/AutocredController.cs' 'class MissingGateMarker { }'
    $baselineBeforeMissing = Read-BankText -Bank $cb -Name 'baseline.json'
    $missing = Invoke-Inventory $cw $cb 'close' (Join-Path $work 'no-such-gate.ps1') 'refresh'
    if ($missing.Code -ne $ExitNotReady -or [string]$missing.Doc.status_reason -notlike 'coverage_gate_missing:*') { Write-Fail $n "exit $($missing.Code) reason $($missing.Doc.status_reason)" }
    if ((Read-BankText -Bank $cb -Name 'baseline.json') -cne $baselineBeforeMissing) { Write-Fail $n 'baseline moved without a gate' }
    Write-Pass $n

    # --- human BLOCKING lines: kept as written, unchecked ones reported ---
    $n = 'Should_ReportHumanBlocking_When_UncheckedBlockingLineKept'
    $hr = Join-Path $work 'human'
    $hb = Join-Path $hr 'memory-bank'
    New-Item -ItemType Directory -Path $hr -Force | Out-Null
    'human fixture' | Set-Content -LiteralPath (Join-Path $hr 'README.md') -Encoding UTF8
    Write-GapsFixture -Bank $hb -Text "# Inventory gaps`n- [ ] BLOCKING: confirm release owner`n- [x] BLOCKING: old decision`n"
    $res = Invoke-Inventory $hr $hb 'refresh'
    if ($res.Code -ne $ExitNotReady -or [string]$res.Doc.status_reason -notlike 'human_blocking:*1 unchecked*') { Write-Fail $n "exit $($res.Code) reason $($res.Doc.status_reason)" }
    if ((Get-GapsLineCount -Bank $hb -Line '- [ ] BLOCKING: confirm release owner') -ne 1) { Write-Fail $n 'unchecked human line not kept once' }
    if ((Get-GapsLineCount -Bank $hb -Line '- [x] BLOCKING: old decision') -ne 1) { Write-Fail $n 'checked human line not kept once' }
    Write-Pass $n

    $n = 'Should_RemoveLegacyDriftLine_When_CheckedOrUnchecked'
    $lr = Join-Path $work 'legacy-drift'
    $lb = Join-Path $lr 'memory-bank'
    New-Item -ItemType Directory -Path $lr -Force | Out-Null
    'legacy fixture' | Set-Content -LiteralPath (Join-Path $lr 'README.md') -Encoding UTF8
    Write-GapsFixture -Bank $lb -Text "# Inventory gaps`n- [ ] BLOCKING: source drift detected (1 source(s)); review and check off`n- [x] BLOCKING: source drift detected (2 source(s)); review and check off`n- [ ] BLOCKING: human decision pending`n"
    $res = Invoke-Inventory $lr $lb 'refresh'
    if ($res.Code -ne $ExitNotReady -or [string]$res.Doc.status_reason -notlike 'human_blocking:*1 unchecked*') { Write-Fail $n "exit $($res.Code) reason $($res.Doc.status_reason)" }
    if ((Read-BankText -Bank $lb -Name 'gaps.md') -match 'source drift detected') { Write-Fail $n 'legacy drift line kept' }
    if ((Get-GapsLineCount -Bank $lb -Line '- [ ] BLOCKING: human decision pending') -ne 1) { Write-Fail $n 'human line not kept once' }
    Write-Pass $n

    # --- phase 2 signals: one machine line per missing document, removed when the document exists ---
    $n = 'Should_WritePhase2BlockingLine_When_SignalWithoutDocument'
    $pr = Join-Path $work 'phase2'
    $pb = Join-Path $pr 'memory-bank'
    New-Item -ItemType Directory -Path $pr -Force | Out-Null
    'phase2 fixture' | Set-Content -LiteralPath (Join-Path $pr 'README.md') -Encoding UTF8
    'openapi: 3.0.0' | Set-Content -LiteralPath (Join-Path $pr 'openapi.yaml') -Encoding UTF8
    Write-ModuleFixtureFile $pr 'Migrations/0001_Init.cs' 'class InitMigration { }'
    Write-ModuleFixtureFile $pr 'package.json' '{"dependencies":{"react":"18.0.0"}}'
    $lineApi = '- [ ] BLOCKING: api-contracts.md required (signal: openapi.yaml)'
    $lineDb = '- [ ] BLOCKING: database-schema.md required (signal: Migrations/0001_Init.cs)'
    $lineUi = '- [ ] BLOCKING: component-catalog.md required (signal: package.json)'
    $res = Invoke-Inventory $pr $pb 'create'
    if ($res.Code -ne $ExitNotReady -or [string]$res.Doc.status_reason -notlike 'missing_document:*api-contracts.md, database-schema.md, component-catalog.md*') { Write-Fail $n "exit $($res.Code) reason $($res.Doc.status_reason)" }
    $res = Invoke-Inventory $pr $pb 'refresh'
    foreach ($line in @($lineApi, $lineDb, $lineUi)) {
        if ((Get-GapsLineCount -Bank $pb -Line $line) -ne 1) { Write-Fail $n "not exactly once after repeated run: $line" }
    }
    [System.IO.File]::WriteAllText((Join-Path $pb 'api-contracts.md'), "# API contracts`n", $utf8)
    $res = Invoke-Inventory $pr $pb 'refresh'
    if ((Get-GapsLineCount -Bank $pb -Line $lineApi) -ne 0) { Write-Fail $n 'api line kept after its document exists' }
    if ((Get-GapsLineCount -Bank $pb -Line $lineDb) -ne 1 -or (Get-GapsLineCount -Bank $pb -Line $lineUi) -ne 1) { Write-Fail $n 'remaining phase 2 lines changed' }
    [System.IO.File]::WriteAllText((Join-Path $pb 'database-schema.md'), "# Database schema`n", $utf8)
    [System.IO.File]::WriteAllText((Join-Path $pb 'component-catalog.md'), "# Component catalog`n", $utf8)
    $res = Invoke-Inventory $pr $pb 'refresh'
    if ((Read-BankText -Bank $pb -Name 'gaps.md') -match 'required \(signal:') { Write-Fail $n 'phase 2 line kept after every document exists' }
    if ([string]$res.Doc.status_reason -match '^(human_blocking|missing_document):') { Write-Fail $n "machine phase 2 line still blocks: $($res.Doc.status_reason)" }
    Write-Pass $n

    $n = 'Should_NotCountPhase2LineAsHuman_When_HumanBlockingLineAlsoKept'
    $mr = Join-Path $work 'phase2-human'
    $mb = Join-Path $mr 'memory-bank'
    New-Item -ItemType Directory -Path $mr -Force | Out-Null
    'mixed fixture' | Set-Content -LiteralPath (Join-Path $mr 'README.md') -Encoding UTF8
    'openapi: 3.0.0' | Set-Content -LiteralPath (Join-Path $mr 'openapi.yaml') -Encoding UTF8
    Write-GapsFixture -Bank $mb -Text "# Inventory gaps`n- [ ] BLOCKING: confirm release owner`n"
    $res = Invoke-Inventory $mr $mb 'refresh'
    if ($res.Code -ne $ExitNotReady -or [string]$res.Doc.status_reason -notlike 'human_blocking:*1 unchecked*') { Write-Fail $n "exit $($res.Code) reason $($res.Doc.status_reason)" }
    if ((Get-GapsLineCount -Bank $mb -Line '- [ ] BLOCKING: api-contracts.md required (signal: openapi.yaml)') -ne 1) { Write-Fail $n 'phase 2 line not written beside the human line' }
    Write-Pass $n

    # --- code-first API and database signals from dependency declarations; plain projects and bank files stay silent ---
    $n = 'Should_SignalApiContracts_When_CsprojReferencesSwashbuckle'
    $cr = Join-Path $work 'code-first-api'
    $cb = Join-Path $cr 'memory-bank'
    New-Item -ItemType Directory -Path $cr -Force | Out-Null
    Write-ModuleFixtureFile $cr 'Api/Api.csproj' '<Project Sdk="Microsoft.NET.Sdk.Web"><ItemGroup><PackageReference Include="Swashbuckle.AspNetCore" Version="6.5.0" /></ItemGroup></Project>'
    $res = Invoke-Inventory $cr $cb 'create'
    if ($res.Code -ne $ExitNotReady -or (Get-GapsLineCount -Bank $cb -Line '- [ ] BLOCKING: api-contracts.md required (signal: Api/Api.csproj)') -ne 1) { Write-Fail $n "exit $($res.Code) reason $($res.Doc.status_reason)" }
    if ((Get-GapsLineCount -Bank $cb -Line '- [ ] api-contracts (OpenAPI/Swagger detected: yes)') -ne 1) { Write-Fail $n 'phase 2 stub not rendered with detected yes' }
    Write-Pass $n

    $n = 'Should_SignalDatabaseSchema_When_CsprojReferencesNpgsqlEfCore'
    $dr = Join-Path $work 'code-first-db'
    $db = Join-Path $dr 'memory-bank'
    New-Item -ItemType Directory -Path $dr -Force | Out-Null
    Write-ModuleFixtureFile $dr 'Data/Data.csproj' '<Project Sdk="Microsoft.NET.Sdk"><ItemGroup><PackageReference Include="Npgsql.EntityFrameworkCore.PostgreSQL" Version="8.0.0" /></ItemGroup></Project>'
    $res = Invoke-Inventory $dr $db 'create'
    if ($res.Code -ne $ExitNotReady -or (Get-GapsLineCount -Bank $db -Line '- [ ] BLOCKING: database-schema.md required (signal: Data/Data.csproj)') -ne 1) { Write-Fail $n "exit $($res.Code) reason $($res.Doc.status_reason)" }
    if ((Get-GapsLineCount -Bank $db -Line '- [ ] database-schema (database access detected: yes)') -ne 1) { Write-Fail $n 'phase 2 stub not rendered with the database access label' }
    Write-Pass $n

    $n = 'Should_NotSignalApiOrDatabase_When_PlainProjectOrBankFilesOnly'
    $pp = Join-Path $work 'plain-project'
    $pb = Join-Path $pp 'memory-bank'
    Write-ModuleFixtureFile $pp 'App/App.csproj' '<Project Sdk="Microsoft.NET.Sdk"><ItemGroup><PackageReference Include="Newtonsoft.Json" Version="13.0.3" /></ItemGroup></Project>'
    Write-ModuleFixtureFile $pp 'package.json' '{"dependencies":{"pg-promise":"11.0.0","swagger-stats":"0.99.0"}}'
    Write-ModuleFixtureFile $pp 'README.md' 'Prose may name Swashbuckle, Npgsql and CREATE TABLE without declaring them.'
    Write-ModuleFixtureFile $pp 'memory-bank/legacy-seed.sql' 'CREATE TABLE seeded (id int);'
    $res = Invoke-Inventory $pp $pb 'create'
    if ($res.Code -ne $ExitReady) { Write-Fail $n "exit $($res.Code) reason $($res.Doc.status_reason)" }
    if ((Read-BankText -Bank $pb -Name 'gaps.md') -match 'required \(signal:') { Write-Fail $n 'false phase 2 signal on plain project' }
    if ((Get-GapsLineCount -Bank $pb -Line '- [ ] api-contracts (OpenAPI/Swagger detected: no)') -ne 1 -or (Get-GapsLineCount -Bank $pb -Line '- [ ] database-schema (database access detected: no)') -ne 1) { Write-Fail $n 'absent signals not rendered as no' }
    Write-Pass $n

    # --- staleness: age from the baseline, lockfile from mtime without a baseline or from hash with one ---
    $n = 'Should_ReportStaleAge_When_BaselineOlderThanStaleDays'
    $ar = Join-Path $work 'age'
    $ab = Join-Path $ar 'memory-bank'
    New-Item -ItemType Directory -Path $ar -Force | Out-Null
    'age fixture' | Set-Content -LiteralPath (Join-Path $ar 'README.md') -Encoding UTF8
    if ((Invoke-Inventory $ar $ab 'create').Code -ne $ExitReady) { Write-Fail $n 'create' }
    if ((Invoke-Inventory $ar $ab 'close' $gatePass 'refresh').Code -ne $ExitReady) { Write-Fail $n 'close' }
    $oldSince = (Get-Date).ToUniversalTime().AddDays(-200).ToString('o')
    Write-BankText -Bank $ab -Name 'changes.json' -Text ('{"since":"' + $oldSince + '","added":[],"changed":[],"removed":[]}')
    $res = Invoke-Inventory $ar $ab 'refresh'
    if ($res.Code -ne $ExitNotReady -or [string]$res.Doc.status_reason -notlike 'stale_age:*') { Write-Fail $n "exit $($res.Code) reason $($res.Doc.status_reason)" }
    if ((Invoke-Inventory $ar $ab 'close' $gatePass 'refresh').Code -ne $ExitReady) { Write-Fail $n 'close did not clear stale age' }
    Write-Pass $n

    $n = 'Should_AnchorAgeOnLastFullReview_When_RefreshLightCloses'
    $fr = Join-Path $work 'full-review'
    $fb = Join-Path $fr 'memory-bank'
    New-Item -ItemType Directory -Path $fr -Force | Out-Null
    'full review fixture' | Set-Content -LiteralPath (Join-Path $fr 'README.md') -Encoding UTF8
    if ((Invoke-Inventory $fr $fb 'create').Code -ne $ExitReady) { Write-Fail $n 'create' }
    if ((Invoke-Inventory $fr $fb 'close' $gatePass 'refresh').Code -ne $ExitReady) { Write-Fail $n 'close refresh' }
    $fullReview = [string](Read-BankText -Bank $fb -Name 'changes.json' | ConvertFrom-Json).last_full_review
    if ([string]::IsNullOrEmpty($fullReview)) { Write-Fail $n 'refresh close did not record last_full_review' }
    if ((Invoke-Inventory $fr $fb 'close' $gatePass 'refresh-light').Code -ne $ExitReady) { Write-Fail $n 'close refresh-light' }
    if ([string](Read-BankText -Bank $fb -Name 'changes.json' | ConvertFrom-Json).last_full_review -cne $fullReview) { Write-Fail $n 'refresh-light close moved last_full_review' }
    $oldFull = (Get-Date).ToUniversalTime().AddDays(-200).ToString('o')
    $nowSince = (Get-Date).ToUniversalTime().ToString('o')
    Write-BankText -Bank $fb -Name 'changes.json' -Text ('{"since":"' + $nowSince + '","last_full_review":"' + $oldFull + '","added":[],"changed":[],"removed":[]}')
    $res = Invoke-Inventory $fr $fb 'refresh'
    if ($res.Code -ne $ExitNotReady -or [string]$res.Doc.status_reason -notlike 'stale_age:*') { Write-Fail $n "exit $($res.Code) reason $($res.Doc.status_reason)" }
    Write-Pass $n

    $n = 'Should_ReportStaleLockfile_When_LockfileNewerOrChanged'
    $kr = Join-Path $work 'lockfile'
    $kb = Join-Path $kr 'memory-bank'
    New-Item -ItemType Directory -Path $kr -Force | Out-Null
    'lock fixture' | Set-Content -LiteralPath (Join-Path $kr 'README.md') -Encoding UTF8
    '{}' | Set-Content -LiteralPath (Join-Path $kr 'package-lock.json') -Encoding UTF8
    if ((Invoke-Inventory $kr $kb 'create').Code -ne $ExitReady) { Write-Fail $n 'create' }
    (Get-Item -LiteralPath (Join-Path $kr 'package-lock.json')).LastWriteTimeUtc = (Get-Date).ToUniversalTime().AddDays(1)
    $res = Invoke-Inventory $kr $kb 'refresh'
    if ($res.Code -ne $ExitNotReady -or [string]$res.Doc.status_reason -notlike 'stale_lockfile:*package-lock.json*') { Write-Fail $n "no baseline: exit $($res.Code) reason $($res.Doc.status_reason)" }
    if ((Invoke-Inventory $kr $kb 'close' $gatePass 'refresh').Code -ne $ExitReady) { Write-Fail $n 'close after lockfile review' }
    '{"lockfileVersion":3}' | Set-Content -LiteralPath (Join-Path $kr 'package-lock.json') -Encoding UTF8
    $res = Invoke-Inventory $kr $kb 'refresh'
    if ($res.Code -ne $ExitNotReady -or [string]$res.Doc.status_reason -notlike 'stale_lockfile:*package-lock.json*') { Write-Fail $n "baseline: exit $($res.Code) reason $($res.Doc.status_reason)" }
    Write-Pass $n

    $n = 'Should_ReportBaselineUnreadable_When_BaselineCorrupt'
    Write-BankText -Bank $kb -Name 'baseline.json' -Text 'not json'
    $res = Invoke-Inventory $kr $kb 'refresh'
    if ($res.Code -ne $ExitNotReady -or [string]$res.Doc.status_reason -notlike 'baseline_unreadable:*') { Write-Fail $n "exit $($res.Code) reason $($res.Doc.status_reason)" }
    Write-Pass $n
}
finally {
    Remove-ToolkitWorkRoot -RepoRoot $repoRoot -Path $work
}

exit 0
