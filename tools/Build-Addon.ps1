param(
    [string]$OutputZip,
    [switch]$SkipSync
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
if (-not $SkipSync) {
    & (Join-Path $PSScriptRoot "Sync-LycheeUI.ps1")
}

$distDir = Join-Path $repoRoot "dist"
New-Item -ItemType Directory -Force -Path $distDir | Out-Null
if ([string]::IsNullOrWhiteSpace($OutputZip)) {
    $OutputZip = Join-Path $distDir "LycheeGroupForever.zip"
}
if (Test-Path $OutputZip) { Remove-Item -Force $OutputZip }

$addonDir = Join-Path $repoRoot "addon"
$packages = Import-PowerShellDataFile -LiteralPath (Join-Path $repoRoot 'AddonPackages.psd1')
$folders = foreach ($package in $packages.Release) {
    Join-Path $addonDir $package
}

Compress-Archive -LiteralPath $folders -DestinationPath $OutputZip
Write-Output "Built $OutputZip ($($folders.Count) addon packages)"
