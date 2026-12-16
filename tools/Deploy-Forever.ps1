param(
    [string]$Installation = 'D:\Game\World of Warcraft\_forever_',
    [switch]$IncludeTest
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$repoRoot = Split-Path -Parent $PSScriptRoot
$sourceRoot = Join-Path $repoRoot 'addon'
$installationRoot = Get-Item -LiteralPath $Installation
if ($installationRoot.Name -ne '_forever_' -or
    -not (Test-Path -LiteralPath (Join-Path $installationRoot.FullName 'Wow.exe') -PathType Leaf) -or
    (Get-Content -LiteralPath (Join-Path $installationRoot.FullName '.flavor.info') -Tail 1).Trim() -ne 'wowf') {
    throw "Expected a WoW Forever installation at $Installation"
}
$targetRoot = Join-Path $installationRoot.FullName 'Interface\AddOns'
$manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $repoRoot 'AddonPackages.psd1')
$packages = $manifest.Release
if ($IncludeTest) { $packages += $manifest.Dev }

function Assert-PlainDirectory([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected a regular directory at $Path"
    }
}

Assert-PlainDirectory $installationRoot.FullName
Assert-PlainDirectory (Split-Path -Parent $targetRoot)
Assert-PlainDirectory $targetRoot
foreach ($package in $packages) {
    $source = Join-Path $sourceRoot $package
    $target = Join-Path $targetRoot $package
    Assert-PlainDirectory $source
    if (-not (Test-Path -LiteralPath (Join-Path $source "$package.toc") -PathType Leaf)) {
        throw "Missing manifest for $package"
    }
    $directories = @($source)
    if (Test-Path -LiteralPath $target) {
        Assert-PlainDirectory $target
        $directories += $target
    }
    foreach ($directory in $directories) {
        $link = Get-ChildItem -LiteralPath $directory -Recurse -Force -Attributes ReparsePoint | Select-Object -First 1
        if ($link) { throw "Unexpected link in mirror tree at $($link.FullName)" }
    }
}

$library = Join-Path $sourceRoot 'LycheeGroupForever\Libs\LycheeUI'
$lock = Get-Content -Raw -LiteralPath (Join-Path $library '.lock') | ConvertFrom-Json
if ($lock.library -ne 'LycheeUI' -or $lock.status -ne 'frozen' -or [int]$lock.loadVersion -lt 10002) {
    throw 'LycheeUI requires a frozen lock with loadVersion 10002 or later'
}
[xml]$embeds = Get-Content -Raw -LiteralPath (Join-Path $library 'embeds.xml')
$expected = @('embeds.xml') + @($embeds.Ui.Script | ForEach-Object { $_.file }) + @(
    Get-ChildItem -LiteralPath (Join-Path $library 'Media') -File | ForEach-Object { "Media/$($_.Name)" }
)
$locked = @($lock.runtimeFiles | ForEach-Object { $_.path })
if ((($expected | Sort-Object) -join "`n") -cne (($locked | Sort-Object) -join "`n")) {
    throw 'LycheeUI runtime files differ from the frozen lock'
}
foreach ($entry in $lock.runtimeFiles) {
    $actual = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $library $entry.path)).Hash
    if ($actual -ne $entry.sha256) { throw "LycheeUI SHA-256 mismatch for $($entry.path)" }
}

foreach ($package in $packages) {
    $source = Join-Path $sourceRoot $package
    $target = Join-Path $targetRoot $package
    if (-not ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($target)) -eq $targetRoot)) {
        throw "Mirror target escaped AddOns at $target"
    }
    $output = & robocopy.exe $source $target /MIR /XJ /IS /IT /R:1 /W:1 /NJH /NJS /NDL /NFL /NP 2>&1
    $code = $LASTEXITCODE
    if ($code -ge 8) { throw "Robocopy failed for $package with exit $code`n$($output -join "`n")" }
    [pscustomobject]@{ package = $package; destination = $target; robocopyExit = $code }
}

foreach ($package in $manifest.Retired) {
    if ($package -notmatch '^LycheeGroupForever_[a-zA-Z0-9]+$' -or $package -in $packages) {
        throw "Invalid retired package: $package"
    }
    $target = Join-Path $targetRoot $package
    if (-not (Test-Path -LiteralPath $target)) { continue }
    Assert-PlainDirectory $target
    $link = Get-ChildItem -LiteralPath $target -Recurse -Force -Attributes ReparsePoint | Select-Object -First 1
    if ($link) { throw "Unexpected link in retired package at $($link.FullName)" }
    Remove-Item -LiteralPath $target -Recurse -Force
}
