param(
    [switch]$SkipValidate,
    [switch]$SkipTests,
    [switch]$SkipLock
)

$ErrorActionPreference = "Stop"
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$failures = New-Object System.Collections.Generic.List[string]

function Add-Failure([string]$msg) {
    $failures.Add($msg)
}

$allowedRootMd = @("AGENTS.md")
Get-ChildItem -Path $repoRoot -Recurse -File -Filter "*.md" -ErrorAction SilentlyContinue | ForEach-Object {
    $rel = $_.FullName.Substring($repoRoot.Length + 1).Replace('\', '/')
    if ($rel -like ".git/*" -or $rel -like "analyze/*" -or $rel -like "dist/*" -or $rel -like ".agents/*") { return }
    if ($allowedRootMd -notcontains $rel) {
        Add-Failure "Disallowed markdown file: $rel"
    }
}

function Test-LuaHasComment([string]$text) {
    $len = $text.Length
    $i = 0
    $line = 1
    while ($i -lt $len) {
        $ch = $text[$i]
        if ($ch -eq "`n") { $line++; $i++; continue }
        if ($ch -eq "'" -or $ch -eq '"') {
            $quote = $ch
            $i++
            while ($i -lt $len) {
                $c = $text[$i]
                if ($c -eq '\') { $i += 2; continue }
                if ($c -eq "`n") { $line++ }
                if ($c -eq $quote) { $i++; break }
                $i++
            }
            continue
        }
        if ($ch -eq '[') {
            $j = $i + 1
            while ($j -lt $len -and $text[$j] -eq '=') { $j++ }
            if ($j -lt $len -and $text[$j] -eq '[') {
                $eq = $j - $i - 1
                $close = "]" + ("=" * $eq) + "]"
                $idx = $text.IndexOf($close, $j + 1, [System.StringComparison]::Ordinal)
                if ($idx -lt 0) { break }
                for ($k = $i; $k -lt $idx + $close.Length; $k++) {
                    if ($text[$k] -eq "`n") { $line++ }
                }
                $i = $idx + $close.Length
                continue
            }
        }
        if ($ch -eq '-' -and ($i + 1) -lt $len -and $text[$i + 1] -eq '-') {
            return $line
        }
        $i++
    }
    return 0
}

$ownedDirs = @("addon", "tools", "tests")
foreach ($dirName in $ownedDirs) {
    $dirPath = Join-Path $repoRoot $dirName
    if (-not (Test-Path $dirPath)) { continue }
    Get-ChildItem -Path $dirPath -Recurse -File | ForEach-Object {
        $rel = $_.FullName.Substring($repoRoot.Length + 1).Replace('\', '/')
        if ($rel -match '^addon/[^/]+/Libs/') { return }
        $ext = $_.Extension.ToLowerInvariant()
        if ($ext -eq ".lua") {
            $content = [System.IO.File]::ReadAllText($_.FullName)
            $commentLine = Test-LuaHasComment $content
            if ($commentLine -gt 0) {
                Add-Failure "Comment found in ${rel}:${commentLine}"
            }
            if ($rel -like "addon/*") {
                foreach ($banned in @("isForever", "seasonDungeon", "seasonRaid", "delveAtlases", "C_ChallengeMode", "LFGListFrame", "LycheeGroupCharacterDB")) {
                    if ($content -match "\b$([regex]::Escape($banned))\b") {
                        Add-Failure "Banned Retail/fork symbol '$banned' found in $rel"
                    }
                }
                if ($content -match 'groupfinder-icon-class-') {
                    Add-Failure "Forever 16001 blank atlas 'groupfinder-icon-class-*' found in ${rel}; use verified classicon_*.blp FileDataIDs (625999-626008)"
                }
                if ($content -match 'C_LFGList\.GetAvailableRoles') {
                    Add-Failure "C_LFGList.GetAvailableRoles does not exist in Forever 16001 (${rel}); use UnitGetAvailableRoles('player')"
                }
                if ($rel -eq "addon/LycheeGroupForever_Group/Group.lua" -and $content -match '\bF\.Copy\(') {
                    Add-Failure "Hot-path deep clone 'F.Copy(' forbidden in ${rel}; return read-only cached catalog/filter tables instead"
                }
                if ($rel -eq "addon/LycheeGroupForever_UI/Find/Page.lua" -and $content -match ':(GetSnapshot|GetResults)\(') {
                    Add-Failure "Full result array copy via GetSnapshot/GetResults forbidden in ${rel}; use page.group:GetResultsView() instead"
                }
                if ($rel -eq "addon/LycheeGroupForever_Group/Domain/FilterSort.lua" -and $content -match 'table\.sort\([^,]+,\s*function\(') {
                    Add-Failure "Per-sort closure inside table.sort forbidden in ${rel}; use static comparator upvalues instead"
                }
                if ($rel -eq "addon/LycheeGroupForever_Group/Domain/FilterSort.lua" -and $content -match 'row\.\w+\s+or\s*\{\s*\}') {
                    Add-Failure "Per-row empty table fallback 'row.<field> or {}' forbidden in ${rel}; guard nil or reuse emptyTable instead"
                }
            }
        } elseif ($ext -eq ".ps1") {
            $tokens = $null
            $parseErrors = $null
            [void][System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$tokens, [ref]$parseErrors)
            if ($parseErrors -and $parseErrors.Count -gt 0) {
                Add-Failure "PowerShell parse error in $rel"
            }
            foreach ($tok in $tokens) {
                if ($tok.Kind -eq [System.Management.Automation.Language.TokenKind]::Comment) {
                    Add-Failure "Comment found in ${rel}:$($tok.Extent.StartLineNumber)"
                    break
                }
            }
        } elseif ($ext -eq ".xml") {
            $content = [System.IO.File]::ReadAllText($_.FullName)
            if ($content.Contains("<!--")) {
                Add-Failure "XML comment found in $rel"
            }
        }
    }
}

$lockPath = Join-Path $repoRoot "addon\LycheeGroupForever\Libs\LycheeUI\.lock"
if (-not $SkipLock -and (Test-Path $lockPath)) {
    $lock = Get-Content -Raw -Path $lockPath | ConvertFrom-Json
    if ($lock.status -ne "frozen") {
        Add-Failure "LycheeUI .lock status must be 'frozen' (found $($lock.status))"
    }
    if ([int]$lock.loadVersion -lt 10002) {
        Add-Failure "LycheeUI .lock loadVersion must be >= 10002 (found $($lock.loadVersion))"
    }
    $libRoot = Split-Path -Parent $lockPath
    foreach ($entry in $lock.runtimeFiles) {
        $filePath = Join-Path $libRoot ($entry.path.Replace('/', '\'))
        if (-not (Test-Path $filePath)) {
            Add-Failure "Missing locked LycheeUI file: $($entry.path)"
            continue
        }
        $actual = (Get-FileHash -Algorithm SHA256 -Path $filePath).Hash.ToLowerInvariant()
        if ($actual -ne $entry.sha256.ToLowerInvariant()) {
            Add-Failure "LycheeUI SHA-256 mismatch for $($entry.path)"
        }
    }
}

$luaExe = Get-Command lua -ErrorAction SilentlyContinue
$addonDir = Join-Path $repoRoot "addon"
if (-not $luaExe) {
    Add-Failure "Required tool 'lua' (Lua 5.1) was not found on PATH"
} elseif (Test-Path $addonDir) {
    $luaFiles = Get-ChildItem -Path $addonDir -Recurse -File -Filter "*.lua"
    foreach ($lf in $luaFiles) {
        $rel = $lf.FullName.Substring($repoRoot.Length + 1).Replace('\', '/')
        $env:LGF_CHECK_FILE = $lf.FullName
        $checkOut = & $luaExe.Source -e "local f,e=loadfile(os.getenv('LGF_CHECK_FILE')); if not f then io.stderr:write(tostring(e)..'\n'); os.exit(1) end" 2>&1
        if ($LASTEXITCODE -ne 0) {
            Add-Failure "Lua 5.1 syntax error in ${rel}: $checkOut"
        }
    }
    Remove-Item Env:LGF_CHECK_FILE -ErrorAction SilentlyContinue
}

$runner = Join-Path $repoRoot "tests\runner.lua"
if (-not $SkipTests) {
    if (-not $luaExe) {
        Add-Failure "Cannot run tests/runner.lua without 'lua' on PATH"
    } elseif (Test-Path $runner) {
        Push-Location $repoRoot
        try {
            & $luaExe.Source $runner
            if ($LASTEXITCODE -ne 0) {
                Add-Failure "Offline Lua 5.1 test runner failed with exit code $LASTEXITCODE"
            }
        } finally {
            Pop-Location
        }
    }
}

$lycheedev = Get-Command lycheedev -ErrorAction SilentlyContinue
if (-not $SkipValidate -and (Test-Path $addonDir)) {
    if (-not $lycheedev) {
        Add-Failure "Required tool 'lycheedev' was not found on PATH"
    } else {
        $addonFolders = Get-ChildItem -Path $addonDir -Directory | Sort-Object Name
        foreach ($af in $addonFolders) {
            $valOut = & $lycheedev.Source source validate --product forever --addon $af.FullName 2>&1 | Out-String
            if ($LASTEXITCODE -ne 0) {
                Add-Failure "lycheedev source validate failed for $($af.Name): $valOut"
            } else {
                try {
                    $parsed = $valOut | ConvertFrom-Json
                    if (-not $parsed.ok) {
                        Add-Failure "lycheedev source validate reported ok=false for $($af.Name)"
                    } else {
                        Write-Output "lycheedev source validate: PASS $($af.Name)"
                    }
                } catch {
                    Add-Failure "lycheedev source validate non-JSON output for $($af.Name)"
                }
            }
        }
    }
}

if ($failures.Count -gt 0) {
    Write-Output "CHECK_REPO: FAILED ($($failures.Count) issues)"
    foreach ($f in $failures) {
        Write-Output " - $f"
    }
    exit 1
}

Write-Output "CHECK_REPO: PASSED"
exit 0
