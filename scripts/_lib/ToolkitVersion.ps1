#Requires -Version 5.1

function Get-ToolkitVersionIdentity {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string] $RepoRoot)

    $unknown = [PSCustomObject]@{ version = $null; commit = $null; source = 'unknown'; dirty = $null }
    $releasePath = Join-Path $RepoRoot '.toolkit-release.json'
    if (Test-Path -LiteralPath $releasePath -PathType Leaf) {
        try {
            $release = Get-Content -LiteralPath $releasePath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ([string]$release.version -match '^\d+\.\d+\.\d+$' -and [string]$release.commit -match '^[0-9a-fA-F]{40,64}$') {
                return [PSCustomObject]@{ version = [string]$release.version; commit = [string]$release.commit; source = 'release'; dirty = $false }
            }
        } catch { }
        return $unknown
    }
    try {
        if (-not (Get-Command git -ErrorAction SilentlyContinue)) { return $unknown }
        $top = & git -C $RepoRoot rev-parse --show-toplevel 2>$null
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($top)) { return $unknown }
        $rootPath = [IO.Path]::GetFullPath($RepoRoot).TrimEnd('\','/')
        $topPath = [IO.Path]::GetFullPath($top).TrimEnd('\','/')
        if (-not $rootPath.Equals($topPath, [StringComparison]::OrdinalIgnoreCase)) { return $unknown }
        $commit = & git -C $RepoRoot rev-parse HEAD 2>$null
        if ($LASTEXITCODE -ne 0 -or $commit -notmatch '^[0-9a-fA-F]{40,64}$') { return $unknown }
        $status = @(& git -C $RepoRoot status --porcelain --untracked-files=normal 2>$null)
        if ($LASTEXITCODE -ne 0) { return $unknown }
        $dirty = $status.Count -gt 0
        $version = $null
        if (-not $dirty) {
            $tags = @(& git -C $RepoRoot tag --points-at HEAD --list 'v[0-9]*' 2>$null | Where-Object { $_ -match '^v\d+\.\d+\.\d+$' })
            if ($LASTEXITCODE -eq 0 -and $tags.Count -eq 1) { $version = $tags[0].Substring(1) }
        }
        return [PSCustomObject]@{ version = $version; commit = [string]$commit; source = 'repository'; dirty = $dirty }
    } catch { return $unknown }
}

function Write-ToolkitInstallationRecord {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string] $InstallRoot,
        [Parameter(Mandatory = $true)][string] $Agent,
        [Parameter(Mandatory = $true)] $Identity,
        [Parameter(Mandatory = $true)][ValidateSet('completed','partial','failed')][string] $Result,
        [ValidateSet('install','uninstall')][string] $Operation = 'install',
        [string[]] $Issues = @()
    )
    $path = Join-Path $InstallRoot '.agent-dev-toolkit-installation.json'
    Enter-ToolkitFilesystemGate -RootPath $InstallRoot -LockFileName '.toolkit-managed-publish.lock'
    $tempPath = $null
    try {
        $history = @()
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            $old = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($null -eq $old -or $old.schemaVersion -ne 1 -or $null -eq $old.history) {
                throw "Installation record is invalid: $path"
            }
            $history = @($old.history)
        }
        $event = [PSCustomObject]@{
            agent = $Agent; installRoot = $InstallRoot; version = $Identity.version
            commit = $Identity.commit; source = $Identity.source; dirty = $Identity.dirty
            installedAt = [DateTime]::UtcNow.ToString('o'); result = $Result; operation = $Operation; issues = @($Issues)
        }
        # A partial or failed operation may have already changed files. The last
        # completed installation is historical evidence, not the current state.
        $current = if ($Operation -eq 'install' -and $Result -eq 'completed') { $event } else { $null }
        $document = [PSCustomObject]@{ schemaVersion = 1; current = $current; lastAttempt = $event; history = @($history) + @($event) }
        $tempPath = Join-Path $InstallRoot ('.toolkit-installation-' + [Guid]::NewGuid().ToString('N') + '.tmp')
        [IO.File]::WriteAllText($tempPath, ($document | ConvertTo-Json -Depth 10), (New-Object Text.UTF8Encoding($false)))
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            $backupPath = $tempPath + '.backup'
            [IO.File]::Replace($tempPath, $path, $backupPath)
            Remove-Item -LiteralPath $backupPath -Force
        } else { [IO.File]::Move($tempPath, $path) }
        $tempPath = $null
    } finally {
        if ($null -ne $tempPath -and (Test-Path -LiteralPath $tempPath -PathType Leaf)) { Remove-Item -LiteralPath $tempPath -Force }
        Exit-ToolkitFilesystemGate -RootPath $InstallRoot -LockFileName '.toolkit-managed-publish.lock'
    }
}
