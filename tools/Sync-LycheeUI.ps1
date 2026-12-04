param(
    [string]$LibraryPath
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($LibraryPath)) {
    $gitCommonDir = & git -C $repoRoot rev-parse --git-common-dir 2>$null
    if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($gitCommonDir)) {
        $resolvedCommonDir = if ([System.IO.Path]::IsPathRooted($gitCommonDir)) {
            $gitCommonDir
        } else {
            Join-Path $repoRoot $gitCommonDir
        }
        $mainRepoRoot = Split-Path -Parent (Resolve-Path $resolvedCommonDir).Path
    } else {
        $mainRepoRoot = $repoRoot
    }
    $LibraryPath = Join-Path (Split-Path -Parent $mainRepoRoot) "LycheeUI"
}
$sourceRoot = (Resolve-Path $LibraryPath).Path
$targetRoot = Join-Path $repoRoot "addon\LycheeGroupForever\Libs\LycheeUI"
$sourceEmbeds = Join-Path $sourceRoot "embeds.xml"
$sourceMedia = Join-Path $sourceRoot "Media"
$sourceLock = Join-Path $sourceRoot ".lock"

if (-not (Test-Path $sourceEmbeds)) { throw "Missing LycheeUI embeds.xml at $sourceEmbeds" }
if (-not (Test-Path $sourceLock)) { throw "Missing LycheeUI .lock at $sourceLock" }

[xml]$embedsXml = Get-Content -Raw $sourceEmbeds
$runtimeFiles = New-Object System.Collections.Generic.List[string]
$runtimeFiles.Add("embeds.xml")
foreach ($script in $embedsXml.Ui.Script) {
    if (-not [string]::IsNullOrWhiteSpace($script.file)) {
        $runtimeFiles.Add($script.file)
    }
}

$lockData = Get-Content -Raw $sourceLock | ConvertFrom-Json
if ($lockData.status -ne "frozen") {
    throw "LycheeUI .lock status must be 'frozen' (found '$($lockData.status)')"
}
if ([int]$lockData.loadVersion -lt 10002) {
    throw "LycheeUI .lock loadVersion must be >= 10002 (found '$($lockData.loadVersion)')"
}

$expectedFiles = New-Object System.Collections.Generic.List[string]
foreach ($file in $runtimeFiles) { $expectedFiles.Add($file) }
Get-ChildItem -Path $sourceMedia -File | ForEach-Object {
    $expectedFiles.Add("Media/$($_.Name)")
}

$lockedMap = @{}
foreach ($entry in $lockData.runtimeFiles) {
    $lockedMap[$entry.path] = $entry.sha256.ToLowerInvariant()
}
$lockedNames = @($lockData.runtimeFiles | ForEach-Object { $_.path })
$actualNames = @($expectedFiles | ForEach-Object { $_ })
$lockedJoined = ($lockedNames | Sort-Object) -join "`n"
$actualJoined = ($actualNames | Sort-Object) -join "`n"
if ($lockedJoined -ne $actualJoined) {
    throw "LycheeUI .lock file list does not match runtime files at $sourceRoot"
}
foreach ($rel in $expectedFiles) {
    $full = Join-Path $sourceRoot ($rel.Replace('/', '\'))
    $hash = (Get-FileHash -Algorithm SHA256 -Path $full).Hash.ToLowerInvariant()
    if ($hash -ne $lockedMap[$rel]) {
        throw "Frozen LycheeUI checksum mismatch for $rel"
    }
}

$targetMedia = Join-Path $targetRoot "Media"
New-Item -ItemType Directory -Force -Path $targetRoot | Out-Null
New-Item -ItemType Directory -Force -Path $targetMedia | Out-Null

foreach ($file in $runtimeFiles) {
    Copy-Item -Force (Join-Path $sourceRoot $file) (Join-Path $targetRoot $file)
}
Copy-Item -Force $sourceLock (Join-Path $targetRoot ".lock")

Get-ChildItem -Path $targetRoot -File | Where-Object {
    $_.Name -ne ".lock" -and ($runtimeFiles -notcontains $_.Name)
} | Remove-Item -Force

$sourceMediaNames = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
Get-ChildItem -Path $sourceMedia -File | ForEach-Object {
    [void]$sourceMediaNames.Add($_.Name)
    Copy-Item -Force $_.FullName (Join-Path $targetMedia $_.Name)
}
Get-ChildItem -Path $targetMedia -File | Where-Object {
    -not $sourceMediaNames.Contains($_.Name)
} | Remove-Item -Force

Write-Output "Synced LycheeUI $($lockData.version) (loadVersion=$($lockData.loadVersion), $($runtimeFiles.Count) runtime files, $($sourceMediaNames.Count) media files) -> $targetRoot"
