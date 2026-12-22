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
#   Should_MarkNotReady_When_SourceDriftsOrDisappears
#   Should_NotIndexSibling_When_PathSharesRepoPrefix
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
    param([string] $Repo, [string] $Bank, [string] $Action = 'inventory')
    & $inv -RepoPath $Repo -BankPath $Bank -AllowCreateInventory -Action $Action 2>$null 6>$null | Out-Null
    $code = $LASTEXITCODE
    if ($null -eq $code) { $code = 0 }
    $src = Join-Path $Bank '.inventory\sources.json'
    $doc = $null
    if (Test-Path -LiteralPath $src) { $doc = Get-Content -LiteralPath $src -Raw -Encoding UTF8 | ConvertFrom-Json }
    return [pscustomobject]@{ Code = $code; Doc = $doc; Path = $src }
}

if (-not (Test-Path -LiteralPath $inv)) { Write-Fail 'Should_Pass_When_InventoryCreatedReady' 'missing inventory script' }

$work = New-ToolkitWorkRoot -RepoRoot $repoRoot
try {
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
    if ($gapText -match 'project-context filled from evidence' -or $gapText -match 'api-contracts \(OpenAPI/Swagger detected') { Write-Fail $n 'obsolete checked stub or generated stub kept' }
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

    # --- refresh: stable when unchanged, not-ready on drift and on missing source ---
    $r = Join-Path $work 'drift'
    $b = Join-Path $r 'memory-bank'
    New-Item -ItemType Directory -Path $r -Force | Out-Null
    'Drift fixture' | Set-Content -LiteralPath (Join-Path $r 'README.md') -Encoding UTF8
    'Second source' | Set-Content -LiteralPath (Join-Path $r 'AGENTS.md') -Encoding UTF8
    $n = 'Should_MarkNotReady_When_SourceDriftsOrDisappears'
    if ((Invoke-Inventory $r $b).Code -ne $ExitReady) { Write-Fail $n 'initial inventory' }
    if ((Invoke-Inventory $r $b 'refresh-light').Code -ne $ExitReady) { Write-Fail $n 'unchanged refresh must stay ready' }
    'changed' | Add-Content -LiteralPath (Join-Path $r 'README.md') -Encoding UTF8
    $res = Invoke-Inventory $r $b 'refresh-light'
    if ($res.Code -ne $ExitNotReady -or [string]$res.Doc.status_reason -notlike 'source_drift:*') { Write-Fail $n 'drift not flagged' }
    Remove-Item -LiteralPath (Join-Path $r 'README.md') -Force
    $res = Invoke-Inventory $r $b 'refresh-light'
    if ($res.Code -ne $ExitNotReady -or [string]$res.Doc.status_reason -notlike '*source_drift:*missing:README.md*') { Write-Fail $n 'missing source not flagged' }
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
}
finally {
    Remove-ToolkitWorkRoot -RepoRoot $repoRoot -Path $work
}

exit 0
