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
$folders = Get-ChildItem -Path $addonDir -Directory | Where-Object { $_.Name -like "LycheeGroupForever*" } | Sort-Object Name
if ($folders.Count -eq 0) {
    throw "No LycheeGroupForever* addon folders found under $addonDir"
}

Compress-Archive -Path ($folders | ForEach-Object { $_.FullName }) -DestinationPath $OutputZip
Write-Output "Built $OutputZip ($($folders.Count) addon packages)"
