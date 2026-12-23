#Requires -Version 5.1
# Tests:
#   Should_WriteRunIdentity_When_InventoryRefresh
#   Should_Pass_When_RefreshBankComplete, Should_Pass_When_RefreshRerunMatchesRun
#   Should_ClearChanges_When_CloseGatePasses, Should_ClearChanges_When_CloseGatePassesAfterEdit
#   Should_Fail_When_CoverageFromPreviousRun
#   Should_Fail_When_RunIdMismatch, Should_Fail_When_ModeMismatch, Should_Fail_When_ModulesHashStale
#   Should_Fail_When_MvpMissing, Should_Fail_When_Phase2Missing, Should_Fail_When_UncoveredDocument
#   Should_Fail_When_StateInvalid, Should_Fail_When_Unverified, Should_Fail_When_ReasonMissing
#   Should_Fail_When_NoSources, Should_Fail_When_SourceMissing, Should_Fail_When_SourceHashMismatch
#   Should_Fail_When_PathInvalid, Should_Fail_When_ModuleUncovered, Should_Fail_When_ExcludedReasonMissing
#   Should_Fail_When_UnknownModule, Should_Fail_When_Placeholder, Should_Fail_When_HtmlComment
#   Should_Fail_When_IndexMissing, Should_Fail_When_TemplateSectionMissing, Should_Fail_When_NotLinked
#   Should_Fail_When_FontesMissing, Should_Fail_When_FontesHashMismatch
#   Should_Block_When_RunMissing, Should_Block_When_ModulesMissing, Should_Block_When_CoverageMissing
#   Should_Block_When_BlockingGapUnchecked
#   Should_NotBlock_When_Phase2MachineLineUnchecked
#   Should_Pass_When_RefreshLightCoversChange
#   Should_Fail_When_RefreshLightChangeUnmapped, Should_Fail_When_RefreshLightDocumentNotReviewed
#   Should_Fail_When_RefreshLightSourceStale, Should_Fail_When_RefreshLightHasNoBaseline
$ErrorActionPreference = 'Stop'

$scriptDir = $PSScriptRoot
$libDir = Join-Path (Split-Path -Parent $scriptDir) '_lib'
. (Join-Path $libDir 'ToolkitConstants.ps1')
. (Join-Path $libDir 'Get-ToolkitRepoRoot.ps1')
. (Join-Path $libDir 'New-ToolkitWorkRoot.ps1')
. (Join-Path $libDir 'Resolve-InstallRoot.ps1')
$repoRoot = Get-ToolkitRepoRoot -FromPath $scriptDir
$gate = Join-Path $repoRoot 'scripts\inventory\Test-MemoryBankCoverage.ps1'
$inv = Join-Path $repoRoot 'scripts\inventory\Invoke-MemoryBankInventory.ps1'
$templateDir = Join-Path $repoRoot 'core\skills\_shared\templates\memory-bank'
$pwshPath = (Get-Process -Id $PID).Path
$utf8 = New-Object System.Text.UTF8Encoding $false
$memoryBankDocs = @('README.md', 'project-context.md', 'tech-stack.json', 'architecture.md', 'domain-knowledge.md', 'conventions.md', 'known-risks.md')

function Write-Pass { param([string] $Name) Write-Host ("{0}: PASS" -f $Name) }
function Write-Fail { param([string] $Name, [string] $Reason) Write-Error ("{0}: FAIL - {1}" -f $Name, $Reason); exit 1 }

if (-not (Test-Path -LiteralPath $gate)) { Write-Fail 'Should_Pass_When_RefreshBankComplete' 'missing coverage gate script' }
if (-not (Test-Path -LiteralPath $inv)) { Write-Fail 'Should_WriteRunIdentity_When_InventoryRefresh' 'missing inventory script' }

function Write-FixtureFile {
    param([string] $Root, [string] $RelativePath, [string] $Content)
    $full = Join-Path $Root ($RelativePath -replace '/', [System.IO.Path]::DirectorySeparatorChar)
    New-Item -ItemType Directory -Path (Split-Path -Parent $full) -Force | Out-Null
    [System.IO.File]::WriteAllText($full, $Content, $utf8)
}

function New-FixtureRepo {
    param([string] $Root)
    Write-FixtureFile $Root 'Api/Demo.Api/Demo.Api.csproj' '<Project Sdk="Microsoft.NET.Sdk" />'
    Write-FixtureFile $Root 'Api/Demo.Api/Program.cs' 'class Program { }'
    Write-FixtureFile $Root 'Tools/Other/Other.csproj' '<Project Sdk="Microsoft.NET.Sdk" />'
    Write-FixtureFile $Root 'Tools/Other/Other.cs' 'class OtherMarker { }'
    Write-FixtureFile $Root 'README.md' '# Fixture repository'
}

function Read-FixtureJson {
    param([string] $Path)
    return ([System.IO.File]::ReadAllText($Path, $utf8) | ConvertFrom-Json)
}

function Edit-FixtureJson {
    param([string] $Path, [scriptblock] $Mutate)
    $document = Read-FixtureJson -Path $Path
    & $Mutate $document
    [System.IO.File]::WriteAllText($Path, ($document | ConvertTo-Json -Depth 10), $utf8)
}

function Invoke-Inventory {
    param([string] $Repo, [string] $Bank, [string] $Action, [string] $Mode = '')
    $argList = @('-NoProfile', '-File', $inv, '-RepoPath', $Repo, '-BankPath', $Bank, '-AllowCreateInventory', '-Action', $Action)
    if (-not [string]::IsNullOrEmpty($Mode)) { $argList += @('-Mode', $Mode) }
    & $pwshPath @argList 2>$null | Out-Null
    return $LASTEXITCODE
}

function Invoke-Gate {
    param([string] $Repo, [string] $Bank, [string] $Mode)
    $output = (& $pwshPath -NoProfile -File $gate -RepoPath $Repo -BankPath $Bank -Mode $Mode | Out-String)
    return [pscustomobject]@{ Code = $LASTEXITCODE; Output = $output }
}

function Get-HashText12 {
    param([string] $Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant().Substring(0, 12)
}

function New-FixtureSources {
    param([string] $Repo)
    return @(
        @{ path = 'Api/Demo.Api/Program.cs'; hash12 = (Get-HashText12 (Join-Path $Repo 'Api\Demo.Api\Program.cs')) },
        @{ path = 'Api/Demo.Api/Demo.Api.csproj'; hash12 = (Get-HashText12 (Join-Path $Repo 'Api\Demo.Api\Demo.Api.csproj')) }
    )
}

function New-FixtureDocumentText {
    param([string] $Repo, [string] $Name)
    $sources = New-FixtureSources -Repo $Repo
    $citation = (@($sources | ForEach-Object { '{0} ({1})' -f $_.path, $_.hash12 })) -join '; '
    $template = [System.IO.File]::ReadAllText((Join-Path $templateDir $Name), $utf8)
    $text = $template.Replace('{{SOURCE_REFS}}', $citation)
    return [regex]::Replace($text, '\{\{[A-Z_0-9]+\}\}', 'fixture')
}

function Write-BankFile {
    param([string] $Bank, [string] $Name, [string] $Text)
    $full = Join-Path $Bank ($Name -replace '/', [System.IO.Path]::DirectorySeparatorChar)
    New-Item -ItemType Directory -Path (Split-Path -Parent $full) -Force | Out-Null
    [System.IO.File]::WriteAllText($full, $Text, $utf8)
}

function Read-BankFile {
    param([string] $Bank, [string] $Name)
    return [System.IO.File]::ReadAllText((Join-Path $Bank $Name), $utf8)
}

function Write-FixtureDocuments {
    param([string] $Repo, [string] $Bank)
    foreach ($name in @($memoryBankDocs | Where-Object { $_ -ne 'README.md' })) {
        Write-BankFile -Bank $Bank -Name $name -Text (New-FixtureDocumentText -Repo $Repo -Name $name)
    }
    $links = @($memoryBankDocs | Where-Object { $_ -ne 'README.md' } | ForEach-Object { '- [{0}]({0})' -f $_ })
    $readme = (New-FixtureDocumentText -Repo $Repo -Name 'README.md') + "`r`n" + ($links -join "`r`n") + "`r`n"
    Write-BankFile -Bank $Bank -Name 'README.md' -Text $readme
}

function New-FixtureEntries {
    param([string] $Repo)
    $sources = New-FixtureSources -Repo $Repo
    return @(
        @{ path = 'README.md'; state = 'reviewed'; reason = ''; modules = @('.'); sources = @() },
        @{ path = 'project-context.md'; state = 'reviewed'; reason = ''; modules = @('Api/Demo.Api'); sources = $sources },
        @{ path = 'tech-stack.json'; state = 'reviewed'; reason = ''; modules = @(); sources = @() },
        @{ path = 'architecture.md'; state = 'reviewed'; reason = ''; modules = @('Api/Demo.Api', '.'); sources = $sources },
        @{ path = 'domain-knowledge.md'; state = 'reviewed'; reason = ''; modules = @('Api/Demo.Api'); sources = $sources },
        @{ path = 'conventions.md'; state = 'reviewed'; reason = ''; modules = @('Api/Demo.Api'); sources = $sources },
        @{ path = 'known-risks.md'; state = 'reviewed'; reason = ''; modules = @('.'); sources = $sources }
    )
}

function New-FixtureExcluded {
    return @(@{ id = 'Tools/Other'; reason = 'fixture module outside the memory bank scope' })
}

function Write-FixtureCoverage {
    param([string] $Bank, [string] $Mode, [object[]] $Entries, [object[]] $Excluded)
    $run = Read-FixtureJson -Path (Join-Path $Bank '.inventory\run.json')
    $document = [ordered]@{
        schema_version   = 1
        run_id           = [string]$run.run_id
        mode             = $Mode
        documents        = @($Entries)
        excluded_modules = @($Excluded)
    }
    [System.IO.File]::WriteAllText((Join-Path $Bank '.inventory\coverage.json'), ($document | ConvertTo-Json -Depth 10), $utf8)
}

function Copy-Fixture {
    param([string] $From, [string] $To)
    Copy-Item -LiteralPath $From -Destination $To -Recurse
}

function Assert-GateComplete {
    param([string] $Name, [string] $Repo, [string] $Bank, [string] $Mode)
    $res = Invoke-Gate -Repo $Repo -Bank $Bank -Mode $Mode
    if ($res.Code -ne 0 -or $res.Output -notmatch '(?m)^verdict: complete\s*$') { Write-Fail $Name ("exit {0}; {1}" -f $res.Code, $res.Output.Trim()) }
    Write-Pass $Name
}

function Assert-GateNotComplete {
    param([string] $Name, [string] $Repo, [string] $Bank, [string] $Mode, [string] $Verdict, [string[]] $Codes)
    $res = Invoke-Gate -Repo $Repo -Bank $Bank -Mode $Mode
    if ($res.Code -ne 2) { Write-Fail $Name ("exit {0}, expected 2" -f $res.Code) }
    if ($res.Output -notmatch ('(?m)^verdict: {0}\s*$' -f $Verdict)) { Write-Fail $Name ("expected verdict {0}; {1}" -f $Verdict, $res.Output.Trim()) }
    foreach ($code in $Codes) {
        if ($res.Output -notmatch ('(?m)^{0}:' -f [regex]::Escape($code))) { Write-Fail $Name ("missing code {0}; {1}" -f $code, $res.Output.Trim()) }
    }
    Write-Pass $Name
}

function Invoke-PartialCase {
    param([string] $Name, [string] $Snapshot, [string] $Folder, [scriptblock] $Mutate, [string[]] $Codes, [string] $Mode = 'refresh', [string] $Verdict = 'partial')
    $caseRepo = Join-Path $work $Folder
    Copy-Fixture -From $Snapshot -To $caseRepo
    & $Mutate $caseRepo (Join-Path $caseRepo 'memory-bank')
    Assert-GateNotComplete -Name $Name -Repo $caseRepo -Bank (Join-Path $caseRepo 'memory-bank') -Mode $Mode -Verdict $Verdict -Codes $Codes
}

function Set-EntryField {
    param([object] $Document, [string] $Path, [string] $Field, [object] $Value)
    foreach ($entry in @($Document.documents)) {
        if ([string]$entry.path -eq $Path) { $entry.$Field = $Value }
    }
}

$work = New-ToolkitWorkRoot -RepoRoot $repoRoot
try {
    $repo = Join-Path $work 'repo'
    $bank = Join-Path $repo 'memory-bank'
    New-FixtureRepo -Root $repo

    $n = 'Should_WriteRunIdentity_When_InventoryRefresh'
    if ((Invoke-Inventory -Repo $repo -Bank $bank -Action 'refresh') -notin @(0, 2)) { Write-Fail $n 'inventory refresh did not run' }
    $run = Read-FixtureJson -Path (Join-Path $bank '.inventory\run.json')
    if ([int]$run.schema_version -ne 1 -or [string]$run.mode -ne 'refresh' -or [string]$run.run_id -notmatch '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' -or [string]$run.modules_hash -notmatch '^[a-f0-9]{64}$') {
        Write-Fail $n 'run.json fields'
    }
    Write-Pass $n

    Write-FixtureDocuments -Repo $repo -Bank $bank
    Write-FixtureCoverage -Bank $bank -Mode 'refresh' -Entries (New-FixtureEntries -Repo $repo) -Excluded (New-FixtureExcluded)
    Assert-GateComplete -Name 'Should_Pass_When_RefreshBankComplete' -Repo $repo -Bank $bank -Mode 'refresh'

    $snapshotNoBaseline = Join-Path $work 'snapshot-no-baseline'
    Copy-Fixture -From $repo -To $snapshotNoBaseline

    $n = 'Should_ClearChanges_When_CloseGatePasses'
    if ((Invoke-Inventory -Repo $repo -Bank $bank -Action 'close' -Mode 'refresh') -ne 0) { Write-Fail $n 'close did not pass the gate' }
    if (-not (Test-Path -LiteralPath (Join-Path $bank '.inventory\baseline.json'))) { Write-Fail $n 'baseline.json not written' }
    $changes = Read-FixtureJson -Path (Join-Path $bank '.inventory\changes.json')
    if (@($changes.added).Count -ne 0 -or @($changes.changed).Count -ne 0 -or @($changes.removed).Count -ne 0) { Write-Fail $n 'changes not cleared' }
    Write-Pass $n

    [System.IO.File]::WriteAllText((Join-Path $repo 'Api\Demo.Api\Program.cs'), 'class Program { static void Main() { } }', $utf8)
    Write-FixtureFile $repo 'Api/Demo.Api/Services/Svc.cs' 'class Svc { }'
    $n = 'Should_Fail_When_CoverageFromPreviousRun'
    Invoke-Inventory -Repo $repo -Bank $bank -Action 'refresh' | Out-Null
    $changes = Read-FixtureJson -Path (Join-Path $bank '.inventory\changes.json')
    if (@($changes.added) -notcontains 'Api/Demo.Api/Services/Svc.cs' -or @($changes.changed) -notcontains 'Api/Demo.Api/Program.cs') { Write-Fail $n 'changes.json did not track the edit' }
    Assert-GateNotComplete -Name $n -Repo $repo -Bank $bank -Mode 'refresh' -Verdict 'partial' -Codes @('run_id_mismatch', 'source_hash_mismatch')

    Write-FixtureDocuments -Repo $repo -Bank $bank
    Write-FixtureCoverage -Bank $bank -Mode 'refresh' -Entries (New-FixtureEntries -Repo $repo) -Excluded (New-FixtureExcluded)
    Assert-GateComplete -Name 'Should_Pass_When_RefreshRerunMatchesRun' -Repo $repo -Bank $bank -Mode 'refresh'
    $n = 'Should_ClearChanges_When_CloseGatePassesAfterEdit'
    if ((Invoke-Inventory -Repo $repo -Bank $bank -Action 'close' -Mode 'refresh') -ne 0) { Write-Fail $n 'close did not pass the gate after edit' }
    $changes = Read-FixtureJson -Path (Join-Path $bank '.inventory\changes.json')
    if (@($changes.added).Count -ne 0 -or @($changes.changed).Count -ne 0 -or @($changes.removed).Count -ne 0) { Write-Fail $n 'changes not cleared after edit' }
    Write-Pass $n

    $snapshotPass = Join-Path $work 'snapshot-pass'
    Copy-Fixture -From $repo -To $snapshotPass

    Invoke-PartialCase -Name 'Should_Fail_When_RunIdMismatch' -Snapshot $snapshotPass -Folder 'c-run-id' -Codes @('run_id_mismatch') -Mutate {
        param($root, $bankRoot)
        Edit-FixtureJson -Path (Join-Path $bankRoot '.inventory\coverage.json') -Mutate { param($d) $d.run_id = [guid]::NewGuid().ToString() }
    }
    Invoke-PartialCase -Name 'Should_Fail_When_ModeMismatch' -Snapshot $snapshotPass -Folder 'c-mode' -Codes @('mode_mismatch') -Mutate {
        param($root, $bankRoot)
        Edit-FixtureJson -Path (Join-Path $bankRoot '.inventory\coverage.json') -Mutate { param($d) $d.mode = 'create' }
    }
    Invoke-PartialCase -Name 'Should_Fail_When_ModulesHashStale' -Snapshot $snapshotPass -Folder 'c-modules-hash' -Codes @('modules_hash_stale') -Mutate {
        param($root, $bankRoot)
        Edit-FixtureJson -Path (Join-Path $bankRoot '.inventory\run.json') -Mutate { param($d) $d.modules_hash = ('0' * 64) }
    }
    Invoke-PartialCase -Name 'Should_Fail_When_MvpMissing' -Snapshot $snapshotPass -Folder 'c-mvp' -Codes @('mvp_missing') -Mutate {
        param($root, $bankRoot)
        Remove-Item -LiteralPath (Join-Path $bankRoot 'conventions.md') -Force
    }
    Invoke-PartialCase -Name 'Should_Fail_When_Phase2Missing' -Snapshot $snapshotPass -Folder 'c-phase2' -Codes @('phase2_missing') -Mutate {
        param($root, $bankRoot)
        Write-BankFile -Bank $bankRoot -Name '.inventory/gaps.md' -Text ((Read-BankFile -Bank $bankRoot -Name '.inventory/gaps.md') + "`r`n- [x] BLOCKING: api-contracts.md required (signal: Api/Demo.Api/openapi.yaml)`r`n")
    }
    Invoke-PartialCase -Name 'Should_Fail_When_UncoveredDocument' -Snapshot $snapshotPass -Folder 'c-uncovered' -Codes @('uncovered_document', 'index_missing', 'not_linked') -Mutate {
        param($root, $bankRoot)
        Write-BankFile -Bank $bankRoot -Name 'domains/extra.md' -Text "# Extra`r`n`r`nNo index here.`r`n"
    }
    Invoke-PartialCase -Name 'Should_Fail_When_StateInvalid' -Snapshot $snapshotPass -Folder 'c-state' -Codes @('state_invalid') -Mutate {
        param($root, $bankRoot)
        Edit-FixtureJson -Path (Join-Path $bankRoot '.inventory\coverage.json') -Mutate { param($d) Set-EntryField -Document $d -Path 'architecture.md' -Field 'state' -Value 'approved' }
    }
    Invoke-PartialCase -Name 'Should_Fail_When_Unverified' -Snapshot $snapshotPass -Folder 'c-unverified' -Codes @('unverified') -Mutate {
        param($root, $bankRoot)
        Edit-FixtureJson -Path (Join-Path $bankRoot '.inventory\coverage.json') -Mutate { param($d) Set-EntryField -Document $d -Path 'architecture.md' -Field 'state' -Value 'unverified'; Set-EntryField -Document $d -Path 'architecture.md' -Field 'reason' -Value 'pending review' }
    }
    Invoke-PartialCase -Name 'Should_Fail_When_ReasonMissing' -Snapshot $snapshotPass -Folder 'c-reason' -Codes @('reason_missing') -Mutate {
        param($root, $bankRoot)
        Edit-FixtureJson -Path (Join-Path $bankRoot '.inventory\coverage.json') -Mutate { param($d) Set-EntryField -Document $d -Path 'domain-knowledge.md' -Field 'state' -Value 'not-applicable' }
    }
    Invoke-PartialCase -Name 'Should_Fail_When_NoSources' -Snapshot $snapshotPass -Folder 'c-no-sources' -Codes @('no_sources') -Mutate {
        param($root, $bankRoot)
        Edit-FixtureJson -Path (Join-Path $bankRoot '.inventory\coverage.json') -Mutate { param($d) Set-EntryField -Document $d -Path 'architecture.md' -Field 'sources' -Value @() }
    }
    Invoke-PartialCase -Name 'Should_Fail_When_SourceMissing' -Snapshot $snapshotPass -Folder 'c-source-missing' -Codes @('source_missing') -Mutate {
        param($root, $bankRoot)
        Edit-FixtureJson -Path (Join-Path $bankRoot '.inventory\coverage.json') -Mutate { param($d) Set-EntryField -Document $d -Path 'architecture.md' -Field 'sources' -Value @(@{ path = 'Api/Demo.Api/Missing.cs'; hash12 = '000000000000' }) }
    }
    Invoke-PartialCase -Name 'Should_Fail_When_SourceHashMismatch' -Snapshot $snapshotPass -Folder 'c-source-hash' -Codes @('source_hash_mismatch') -Mutate {
        param($root, $bankRoot)
        Edit-FixtureJson -Path (Join-Path $bankRoot '.inventory\coverage.json') -Mutate { param($d) Set-EntryField -Document $d -Path 'architecture.md' -Field 'sources' -Value @(@{ path = 'Api/Demo.Api/Program.cs'; hash12 = '000000000000' }) }
    }
    Invoke-PartialCase -Name 'Should_Fail_When_PathInvalid' -Snapshot $snapshotPass -Folder 'c-path' -Codes @('path_invalid') -Mutate {
        param($root, $bankRoot)
        Edit-FixtureJson -Path (Join-Path $bankRoot '.inventory\coverage.json') -Mutate { param($d) Set-EntryField -Document $d -Path 'architecture.md' -Field 'sources' -Value @(@{ path = '../outside.txt'; hash12 = '000000000000' }) }
    }
    Invoke-PartialCase -Name 'Should_Fail_When_ModuleUncovered' -Snapshot $snapshotPass -Folder 'c-module' -Codes @('module_uncovered') -Mutate {
        param($root, $bankRoot)
        Edit-FixtureJson -Path (Join-Path $bankRoot '.inventory\coverage.json') -Mutate { param($d) $d.excluded_modules = @() }
    }
    Invoke-PartialCase -Name 'Should_Fail_When_ExcludedReasonMissing' -Snapshot $snapshotPass -Folder 'c-excluded-reason' -Codes @('reason_missing') -Mutate {
        param($root, $bankRoot)
        Edit-FixtureJson -Path (Join-Path $bankRoot '.inventory\coverage.json') -Mutate { param($d) $d.excluded_modules[0].reason = '' }
    }
    Invoke-PartialCase -Name 'Should_Fail_When_UnknownModule' -Snapshot $snapshotPass -Folder 'c-unknown-module' -Codes @('unknown_module') -Mutate {
        param($root, $bankRoot)
        Edit-FixtureJson -Path (Join-Path $bankRoot '.inventory\coverage.json') -Mutate { param($d) Set-EntryField -Document $d -Path 'architecture.md' -Field 'modules' -Value @('Api/Demo.Api', 'Ghost/Module') }
    }
    Invoke-PartialCase -Name 'Should_Fail_When_Placeholder' -Snapshot $snapshotPass -Folder 'c-placeholder' -Codes @('placeholder') -Mutate {
        param($root, $bankRoot)
        Write-BankFile -Bank $bankRoot -Name 'architecture.md' -Text ((Read-BankFile -Bank $bankRoot -Name 'architecture.md') + "`r`n{{TODO}}`r`nOwner: TBD`r`n")
    }
    Invoke-PartialCase -Name 'Should_Fail_When_HtmlComment' -Snapshot $snapshotPass -Folder 'c-html' -Codes @('html_comment') -Mutate {
        param($root, $bankRoot)
        Write-BankFile -Bank $bankRoot -Name 'project-context.md' -Text ((Read-BankFile -Bank $bankRoot -Name 'project-context.md') + "`r`n<!-- note -->`r`n")
    }
    Invoke-PartialCase -Name 'Should_Fail_When_IndexMissing' -Snapshot $snapshotPass -Folder 'c-index' -Codes @('index_missing', 'template_section_missing') -Mutate {
        param($root, $bankRoot)
        Write-BankFile -Bank $bankRoot -Name 'known-risks.md' -Text ((Read-BankFile -Bank $bankRoot -Name 'known-risks.md').Replace('## Index', '## Table of contents'))
    }
    Invoke-PartialCase -Name 'Should_Fail_When_TemplateSectionMissing' -Snapshot $snapshotPass -Folder 'c-section' -Codes @('template_section_missing') -Mutate {
        param($root, $bankRoot)
        Write-BankFile -Bank $bankRoot -Name 'conventions.md' -Text ((Read-BankFile -Bank $bankRoot -Name 'conventions.md').Replace('## Notes', '## Remarks'))
    }
    Invoke-PartialCase -Name 'Should_Fail_When_NotLinked' -Snapshot $snapshotPass -Folder 'c-link' -Codes @('not_linked') -Mutate {
        param($root, $bankRoot)
        Write-BankFile -Bank $bankRoot -Name 'README.md' -Text ((Read-BankFile -Bank $bankRoot -Name 'README.md').Replace('known-risks.md', 'risk file'))
    }
    Invoke-PartialCase -Name 'Should_Fail_When_FontesMissing' -Snapshot $snapshotPass -Folder 'c-fontes-missing' -Codes @('fontes_missing') -Mutate {
        param($root, $bankRoot)
        Write-BankFile -Bank $bankRoot -Name 'architecture.md' -Text ((Read-BankFile -Bank $bankRoot -Name 'architecture.md') + "`r`nFontes: Api/Demo.Api/Gone.cs (aaaaaaaaaaaa)`r`n")
    }
    Invoke-PartialCase -Name 'Should_Fail_When_FontesHashMismatch' -Snapshot $snapshotPass -Folder 'c-fontes-hash' -Codes @('fontes_hash_mismatch') -Mutate {
        param($root, $bankRoot)
        Write-BankFile -Bank $bankRoot -Name 'architecture.md' -Text ((Read-BankFile -Bank $bankRoot -Name 'architecture.md') + "`r`nFontes: Api/Demo.Api/Program.cs (000000000000)`r`n")
    }
    Invoke-PartialCase -Name 'Should_Block_When_RunMissing' -Snapshot $snapshotPass -Folder 'b-run' -Codes @('run_unreadable') -Verdict 'blocked' -Mutate {
        param($root, $bankRoot)
        Remove-Item -LiteralPath (Join-Path $bankRoot '.inventory\run.json') -Force
    }
    Invoke-PartialCase -Name 'Should_Block_When_ModulesMissing' -Snapshot $snapshotPass -Folder 'b-modules' -Codes @('modules_unreadable') -Verdict 'blocked' -Mutate {
        param($root, $bankRoot)
        Remove-Item -LiteralPath (Join-Path $bankRoot '.inventory\modules.json') -Force
    }
    Invoke-PartialCase -Name 'Should_Block_When_CoverageMissing' -Snapshot $snapshotPass -Folder 'b-coverage' -Codes @('coverage_unreadable') -Verdict 'blocked' -Mutate {
        param($root, $bankRoot)
        Remove-Item -LiteralPath (Join-Path $bankRoot '.inventory\coverage.json') -Force
    }
    Invoke-PartialCase -Name 'Should_Block_When_BlockingGapUnchecked' -Snapshot $snapshotPass -Folder 'b-blocking' -Codes @('blocking_gap') -Verdict 'blocked' -Mutate {
        param($root, $bankRoot)
        Write-BankFile -Bank $bankRoot -Name '.inventory/gaps.md' -Text ((Read-BankFile -Bank $bankRoot -Name '.inventory/gaps.md') + "`r`n- [ ] BLOCKING: manual review of the release notes`r`n")
    }

    $n = 'Should_NotBlock_When_Phase2MachineLineUnchecked'
    $p2 = Join-Path $work 'phase2-machine'
    $p2Bank = Join-Path $p2 'memory-bank'
    Copy-Fixture -From $snapshotPass -To $p2
    Write-BankFile -Bank $p2Bank -Name '.inventory/gaps.md' -Text ((Read-BankFile -Bank $p2Bank -Name '.inventory/gaps.md') + "`r`n- [ ] BLOCKING: api-contracts.md required (signal: Api/Demo.Api/openapi.yaml)`r`n")
    $p2First = Invoke-Gate -Repo $p2 -Bank $p2Bank -Mode 'refresh'
    if ($p2First.Code -ne 2 -or $p2First.Output -notmatch '(?m)^verdict: partial\s*$' -or $p2First.Output -notmatch '(?m)^phase2_missing:') { Write-Fail $n ("exit {0}; {1}" -f $p2First.Code, $p2First.Output.Trim()) }
    Write-BankFile -Bank $p2Bank -Name 'api-contracts.md' -Text (New-FixtureDocumentText -Repo $p2 -Name 'api-contracts.md')
    Write-BankFile -Bank $p2Bank -Name 'README.md' -Text ((Read-BankFile -Bank $p2Bank -Name 'README.md') + "- [api-contracts.md](api-contracts.md)`r`n")
    Edit-FixtureJson -Path (Join-Path $p2Bank '.inventory\coverage.json') -Mutate { param($d) $d.documents = @($d.documents) + @([pscustomobject]@{ path = 'api-contracts.md'; state = 'reviewed'; reason = ''; modules = @('.'); sources = @(New-FixtureSources -Repo $p2) }) }
    Assert-GateComplete -Name $n -Repo $p2 -Bank $p2Bank -Mode 'refresh'

    $n = 'Should_Pass_When_RefreshLightCoversChange'
    $rlPass = Join-Path $work 'rl-pass'
    Copy-Fixture -From $snapshotPass -To $rlPass
    Add-Content -LiteralPath (Join-Path $rlPass 'Api\Demo.Api\Program.cs') -Value '// fixture change'
    Invoke-Inventory -Repo $rlPass -Bank (Join-Path $rlPass 'memory-bank') -Action 'refresh-light' | Out-Null
    Write-BankFile -Bank (Join-Path $rlPass 'memory-bank') -Name 'architecture.md' -Text (New-FixtureDocumentText -Repo $rlPass -Name 'architecture.md')
    Write-FixtureCoverage -Bank (Join-Path $rlPass 'memory-bank') -Mode 'refresh-light' -Entries @((New-FixtureEntries -Repo $rlPass)[3]) -Excluded (New-FixtureExcluded)
    Assert-GateComplete -Name $n -Repo $rlPass -Bank (Join-Path $rlPass 'memory-bank') -Mode 'refresh-light'

    $n = 'Should_Fail_When_RefreshLightChangeUnmapped'
    $rlUnmapped = Join-Path $work 'rl-unmapped'
    Copy-Fixture -From $snapshotPass -To $rlUnmapped
    Add-Content -LiteralPath (Join-Path $rlUnmapped 'Tools\Other\Other.cs') -Value '// fixture change'
    Invoke-Inventory -Repo $rlUnmapped -Bank (Join-Path $rlUnmapped 'memory-bank') -Action 'refresh-light' | Out-Null
    Write-FixtureCoverage -Bank (Join-Path $rlUnmapped 'memory-bank') -Mode 'refresh-light' -Entries @((New-FixtureEntries -Repo $rlUnmapped)[3]) -Excluded (New-FixtureExcluded)
    Assert-GateNotComplete -Name $n -Repo $rlUnmapped -Bank (Join-Path $rlUnmapped 'memory-bank') -Mode 'refresh-light' -Verdict 'partial' -Codes @('unmapped_change')

    $n = 'Should_Fail_When_RefreshLightDocumentNotReviewed'
    $rlNotReviewed = Join-Path $work 'rl-not-reviewed'
    Copy-Fixture -From $snapshotPass -To $rlNotReviewed
    Add-Content -LiteralPath (Join-Path $rlNotReviewed 'Api\Demo.Api\Program.cs') -Value '// fixture change'
    Invoke-Inventory -Repo $rlNotReviewed -Bank (Join-Path $rlNotReviewed 'memory-bank') -Action 'refresh-light' | Out-Null
    $rlEntry = New-FixtureEntries -Repo $rlNotReviewed
    $rlEntry[3].state = 'not-applicable'
    $rlEntry[3].reason = 'fixture'
    Write-FixtureCoverage -Bank (Join-Path $rlNotReviewed 'memory-bank') -Mode 'refresh-light' -Entries @($rlEntry[3]) -Excluded (New-FixtureExcluded)
    Assert-GateNotComplete -Name $n -Repo $rlNotReviewed -Bank (Join-Path $rlNotReviewed 'memory-bank') -Mode 'refresh-light' -Verdict 'partial' -Codes @('mapped_not_reviewed')

    $n = 'Should_Fail_When_RefreshLightSourceStale'
    $rlStale = Join-Path $work 'rl-stale'
    Copy-Fixture -From $snapshotPass -To $rlStale
    Add-Content -LiteralPath (Join-Path $rlStale 'Api\Demo.Api\Program.cs') -Value '// fixture change'
    Invoke-Inventory -Repo $rlStale -Bank (Join-Path $rlStale 'memory-bank') -Action 'refresh-light' | Out-Null
    $rlEntry = New-FixtureEntries -Repo $rlStale
    $rlEntry[3].sources = @(@{ path = 'Api/Demo.Api/Program.cs'; hash12 = '000000000000' })
    Write-FixtureCoverage -Bank (Join-Path $rlStale 'memory-bank') -Mode 'refresh-light' -Entries @($rlEntry[3]) -Excluded (New-FixtureExcluded)
    Assert-GateNotComplete -Name $n -Repo $rlStale -Bank (Join-Path $rlStale 'memory-bank') -Mode 'refresh-light' -Verdict 'partial' -Codes @('source_hash_mismatch')

    $n = 'Should_Fail_When_RefreshLightHasNoBaseline'
    $rlNoBase = Join-Path $work 'rl-no-baseline'
    Copy-Fixture -From $snapshotNoBaseline -To $rlNoBase
    Invoke-Inventory -Repo $rlNoBase -Bank (Join-Path $rlNoBase 'memory-bank') -Action 'refresh-light' | Out-Null
    Write-FixtureCoverage -Bank (Join-Path $rlNoBase 'memory-bank') -Mode 'refresh-light' -Entries @((New-FixtureEntries -Repo $rlNoBase)[3]) -Excluded (New-FixtureExcluded)
    Assert-GateNotComplete -Name $n -Repo $rlNoBase -Bank (Join-Path $rlNoBase 'memory-bank') -Mode 'refresh-light' -Verdict 'partial' -Codes @('no_baseline')
}
finally {
    Remove-ToolkitWorkRoot -RepoRoot $repoRoot -Path $work
}

exit 0
