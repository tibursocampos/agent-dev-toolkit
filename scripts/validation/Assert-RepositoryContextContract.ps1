$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$skills = Join-Path $root 'core/skills'
$contract = Get-Content -Raw -LiteralPath (Join-Path $skills '_shared/skill-boilerplate.md')
foreach ($required in @('AGENTS.md', 'STORAGE-RESOLUTION.md', 'delegated specialists', 'absence never blocks', 'higher-priority instructions')) {
    if (-not $contract.Contains($required)) { throw "Missing repository context requirement: $required" }
}
$entries = @(Get-ChildItem -LiteralPath $skills -Directory | Where-Object { $_.Name -match '^adt-(.*developer|sdd-|orchestrate-|delivery-|code-review|document-)' })
foreach ($entry in $entries) {
    $skill = Join-Path $entry.FullName 'SKILL.md'
    if (-not (Test-Path -LiteralPath $skill) -or -not (Select-String -Quiet -LiteralPath $skill -SimpleMatch 'skill-boilerplate.md')) {
        throw "Repository context contract is not loaded by $($entry.Name)"
    }
}
Write-Output "Repository context contract: PASS ($($entries.Count) entry points)"
$deliveryRequirements = @{
    'adt-delivery-refine/SKILL.md' = @('Identify documentary impact', 'docs/` as read-only')
    'adt-delivery-plan/SKILL.md' = @('resolved `bank_root`', 'after all development steps', 'reason for no impact', 'one `refresh` update')
    'adt-delivery-implement/SKILL.md' = @('Never create or refresh the bank between development steps', 'avoid repeating a completed update', 'failed update blocks closeout', 'Do not offer a redundant bank refresh', 'in mode `refresh`')
    '_shared/adt-delivery/STORAGE-FEATURE.md' = @('Do not fall back to local storage for a global root')
    '_shared/adt-delivery/PLAN-TEMPLATE.md' = @('Documentary impact:', 'resolved bank_root', 'approved bank paths and validation', 'reason for no impact', 'mode `refresh`')
}
foreach ($path in $deliveryRequirements.Keys) {
    $content = Get-Content -Raw -LiteralPath (Join-Path $skills $path)
    foreach ($required in $deliveryRequirements[$path]) {
        if (-not $content.Contains($required)) { throw "Missing delivery documentation requirement in ${path}: $required" }
    }
}
Write-Output 'Delivery documentation contract: PASS'
