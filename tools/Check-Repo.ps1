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

$manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $repoRoot 'AddonPackages.psd1')
$testPackage = 'LycheeGroupForever_Test'
if ($manifest.Release.Count -ne 4 -or $testPackage -in $manifest.Release -or $testPackage -notin $manifest.Dev) {
    Add-Failure 'Expected four release packages and a separate development test package'
}
if (-not (Test-Path -LiteralPath (Join-Path $repoRoot "addon/$testPackage/$testPackage.toc"))) {
    Add-Failure "Missing development package $testPackage"
}
$build = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'Build-Addon.ps1')
$releaseInput = '\$folders\s*=\s*foreach\s*\(\$package\s+in\s+\$packages\.Release\)\s*\{\s*Join-Path\s+\$addonDir\s+\$package\s*\}\s*Compress-Archive\s+-LiteralPath\s+\$folders\s+-DestinationPath\s+\$OutputZip\s*[\r\n]'
if ($build -notmatch $releaseInput -or $build -match 'LycheeGroupForever_Test|\$packages\.Dev|\$packages\.Release\s*[+]?=' -or
    ([regex]::Matches($build, '(?i)Compress-Archive')).Count -ne 1) {
    Add-Failure 'Build-Addon must archive only the folders from packages.Release'
}

$allowedRootMd = @("AGENTS.md")
Get-ChildItem -Path $repoRoot -Recurse -File -Filter "*.md" -ErrorAction SilentlyContinue | ForEach-Object {
    $rel = $_.FullName.Substring($repoRoot.Length + 1).Replace('\', '/')
    if ($rel -like ".git/*" -or $rel -like "analyze/*" -or $rel -like "dist/*" -or $rel -like ".agents/*" -or $rel -like ".tmp/*") { return }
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

$themeTokens = New-Object System.Collections.Generic.HashSet[string]
$uiThemePath = Join-Path $repoRoot "addon\LycheeGroupForever\Libs\LycheeUI\Theme.lua"
if (Test-Path $uiThemePath) {
    $uiThemeText = [System.IO.File]::ReadAllText($uiThemePath)
    foreach ($m in [regex]::Matches($uiThemeText, '"((?:font|line)\d+)"')) {
        [void]$themeTokens.Add($m.Groups[1].Value)
    }
}
if ($themeTokens.Count -eq 0) {
    Add-Failure "Failed to parse LycheeUI font/line tokens from addon/LycheeGroupForever/Libs/LycheeUI/Theme.lua"
}

$motionMethods = New-Object System.Collections.Generic.HashSet[string]
$uiMotionPath = Join-Path $repoRoot "addon\LycheeGroupForever\Libs\LycheeUI\Motion.lua"
if (Test-Path $uiMotionPath) {
    $uiMotionText = [System.IO.File]::ReadAllText($uiMotionPath)
    foreach ($m in [regex]::Matches($uiMotionText, '(?m)^\s*function\s+M:(\w+)\s*\(')) {
        [void]$motionMethods.Add($m.Groups[1].Value)
    }
}
if ($motionMethods.Count -eq 0) {
    Add-Failure "Failed to parse LycheeUI Motion methods from addon/LycheeGroupForever/Libs/LycheeUI/Motion.lua"
}

$styleControllerMethods = New-Object System.Collections.Generic.HashSet[string]
$uiStylesPath = Join-Path $repoRoot "addon\LycheeGroupForever\Libs\LycheeUI\Styles.lua"
if (Test-Path $uiStylesPath) {
    $uiStylesText = [System.IO.File]::ReadAllText($uiStylesPath)
    foreach ($m in [regex]::Matches($uiStylesText, '(?m)^\s*function\s+Controller:(\w+)\s*\(')) {
        [void]$styleControllerMethods.Add($m.Groups[1].Value)
    }
}
if ($styleControllerMethods.Count -eq 0) {
    Add-Failure "Failed to parse LycheeUI StyleController methods from addon/LycheeGroupForever/Libs/LycheeUI/Styles.lua"
}

$componentFns = New-Object System.Collections.Generic.HashSet[string]
$uiLibDir = Join-Path $repoRoot "addon\LycheeGroupForever\Libs\LycheeUI"
if (Test-Path $uiLibDir) {
    Get-ChildItem -Path $uiLibDir -File -Filter "*.lua" | ForEach-Object {
        $libText = [System.IO.File]::ReadAllText($_.FullName)
        foreach ($m in [regex]::Matches($libText, '(?:function\s+C\.(\w+)|\bC\.(\w+)\s*=)')) {
            $name = if ($m.Groups[1].Success) { $m.Groups[1].Value } else { $m.Groups[2].Value }
            [void]$componentFns.Add($name)
        }
    }
}
if ($componentFns.Count -eq 0) {
    Add-Failure "Failed to parse LycheeUI Component functions from addon/LycheeGroupForever/Libs/LycheeUI/*.lua"
}

$moduleExports = @{}
$moduleSources = @{}
$addonScanRoot = Join-Path $repoRoot "addon"
if (Test-Path $addonScanRoot) {
    Get-ChildItem -Path $addonScanRoot -Recurse -File -Filter "*.lua" | ForEach-Object {
        $mRel = $_.FullName.Substring($repoRoot.Length + 1).Replace('\', '/')
        if ($mRel -match '^addon/[^/]+/Libs/') { return }
        $mText = [System.IO.File]::ReadAllText($_.FullName)
        $aliases = @()
        foreach ($am in [regex]::Matches($mText, '(?m)^\s*A\.([A-Z]\w*)\.([A-Z]\w*)\s*=\s*([A-Za-z_]\w*)\b')) {
            $key = "$($am.Groups[1].Value).$($am.Groups[2].Value)"
            $alias = $am.Groups[3].Value
            if ($alias -ne "A" -and $alias -ne "setmetatable") {
                $aliases += @{ Key = $key; Alias = $alias }
            }
        }
        foreach ($am in [regex]::Matches($mText, '(?m)^\s*A\.([A-Z]\w*)\s*=\s*([A-Za-z_]\w*)\b')) {
            $key = $am.Groups[1].Value
            $alias = $am.Groups[2].Value
            if ($alias -ne "A" -and $alias -ne "setmetatable" -and $alias -ne "definition") {
                $aliases += @{ Key = $key; Alias = $alias }
            }
        }
        foreach ($entry in $aliases) {
            $k = $entry.Key
            $al = $entry.Alias
            if (-not $moduleExports.ContainsKey($k)) {
                $moduleExports[$k] = New-Object System.Collections.Generic.HashSet[string]
                $moduleSources[$k] = $mRel
            }
            $patFn = "(?m)^\s*function\s+$([regex]::Escape($al))[:.](\w+)\s*\("
            foreach ($fm in [regex]::Matches($mText, $patFn)) {
                [void]$moduleExports[$k].Add($fm.Groups[1].Value)
            }
            $patAssign = "(?m)^\s*$([regex]::Escape($al))\.(\w+)\s*="
            foreach ($fm in [regex]::Matches($mText, $patAssign)) {
                [void]$moduleExports[$k].Add($fm.Groups[1].Value)
            }
            foreach ($rm in [regex]::Matches($mText, 'RegisterPoint\([^,]+,\s*[''"](\w+)[''"]\s*,\s*[''"](\w+)[''"]\)')) {
                [void]$moduleExports[$k].Add($rm.Groups[1].Value)
                [void]$moduleExports[$k].Add($rm.Groups[2].Value)
            }
        }
        foreach ($dm in [regex]::Matches($mText, '(?m)^\s*function\s+A\.([A-Z]\w*(?:\.[A-Z]\w*)?)[:.](\w+)\s*\(')) {
            $k = $dm.Groups[1].Value
            if (-not $moduleExports.ContainsKey($k)) {
                $moduleExports[$k] = New-Object System.Collections.Generic.HashSet[string]
                $moduleSources[$k] = $mRel
            }
            [void]$moduleExports[$k].Add($dm.Groups[2].Value)
        }
        foreach ($dm in [regex]::Matches($mText, '(?m)^\s*A\.([A-Z]\w*(?:\.[A-Z]\w*)?)\.(\w+)\s*=\s*function\b')) {
            $k = $dm.Groups[1].Value
            if (-not $moduleExports.ContainsKey($k)) {
                $moduleExports[$k] = New-Object System.Collections.Generic.HashSet[string]
                $moduleSources[$k] = $mRel
            }
            [void]$moduleExports[$k].Add($dm.Groups[2].Value)
        }
    }
}

$allowedGlobals = [System.Collections.Generic.HashSet[string]]::new([string[]]@(
    "_G", "assert", "BNET_CLIENT_WOW", "BNGetNumFriends", "C_AddOns", "C_BattleNet",
    "C_ChatInfo", "C_Club", "C_Discord", "C_EncodingUtil", "C_FriendList", "C_Item",
    "C_KeyBindings", "C_LFGInfo", "C_LFGList", "C_LFGListRoles", "C_PartyInfo",
    "C_SpecializationInfo", "C_Timer", "C_VoiceChat", "CanInspect", "ChatFontNormal",
    "ChatFrameUtil", "Constants", "CreateFont", "CreateFrame", "DAMAGE_TEXT_FONT",
    "date", "DEFAULT_CHAT_FRAME", "EditModeManagerFrame", "Enum", "error", "EventRegistry",
    "GameTooltip", "GetBattlefieldStatus", "GetBindingAction", "GetBindingKey",
    "GetBindingName", "GetBindingText", "GetCurrentBindingSet", "GetCursorPosition",
    "GetCVar", "geterrorhandler", "GetLFGMode", "GetLFGReadyCheckUpdate",
    "GetLFGRoleUpdate", "GetLocale", "GetMaxBattlefieldID", "getmetatable",
    "GetMinimapShape", "GetNumGroupMembers", "GetNumSubgroupMembers",
    "GetPlayerInfoByGUID", "GetRaidRosterInfo", "GetSpecializationInfoForClassID",
    "GetSpecializationInfoForSpecID", "GetTime", "GetWorldPVPQueueStatus",
    "hooksecurefunc", "InCombatLockdown", "InitiateRolePoll", "InspectFrame", "ipairs",
    "IsActiveBattlefieldArena", "IsAltKeyDown", "IsControlKeyDown", "IsInGroup",
    "IsInLFDBattlefield", "IsInRaid", "IsLoggedIn", "IsMouseButtonDown",
    "issecretvalue", "IsShiftKeyDown", "ItemLocation", "LE_PARTY_CATEGORY_HOME",
    "LFGListingActivityView_OnShow", "LFGListingFrame", "LFGUtil_GetFilteredActivities",
    "LibStub", "math", "MAX_WORLD_PVP_QUEUES", "MenuUtil", "Minimap", "NameUtil",
    "next", "NotifyInspect", "NUM_LE_LFG_CATEGORYS", "pairs", "pcall",
    "PLAYER_FACTION_GROUP", "QueueStatusButton", "QueueStatusFrame", "RAID_CLASS_COLORS",
    "RegionalUniqueNamesEnabled", "ReloadUI", "SaveBindings",
    "ScrollingEdit_OnTextChanged", "select", "SetBinding", "SetCVar", "setmetatable",
    "SlashCmdList", "STANDARD_TEXT_FONT", "StaticPopup_Show", "string", "table", "time",
    "tonumber", "tostring", "type", "UIParent", "UISpecialFrames", "UNIT_NAME_FONT",
    "UnitClass", "UnitExists", "UnitGetAvailableRoles", "UnitGroupRolesAssigned",
    "UnitGUID", "UnitIsConnected", "UnitIsGroupAssistant", "UnitIsGroupLeader", "UnitIsPlayer", "UnitIsUnit",
    "UnitLevel", "UnitName", "UnitNameUnmodified", "UnitSetRole", "unpack", "wipe", "WOW_PROJECT_ID"
))

$luacExe = Get-Command luac -ErrorAction SilentlyContinue
if (-not $luacExe) {
    Add-Failure "Required tool 'luac' (Lua 5.1 compiler) was not found on PATH"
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
                if ($rel -ne "addon/LycheeGroupForever/Platform/Compat.lua" -and $content -match '(?<!\.)\bSaveBindings\(') {
                    Add-Failure "Direct SaveBindings() call forbidden in ${rel}; use A.Platform.Compat.SaveBindings() which guards GetCurrentBindingSet() == 0"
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
                if ($rel -eq "addon/LycheeGroupForever_UI/Host.lua" -and ($content -notmatch 'frame:SetFrameStrata\([''"]HIGH[''"]\)' -or $content -notmatch 'frame:SetToplevel\(true\)' -or $content -notmatch 'frame:SetFrameLevel\(\d+\)')) {
                    Add-Failure "Main Host window must use HIGH strata with elevated frameLevel and SetToplevel(true) in ${rel} so it stays above HUD/castbars while never covering DIALOG-strata native StaticPopup party invites"
                }
                if ($themeTokens.Count -gt 0) {
                    foreach ($tm in [regex]::Matches($content, '[''"]((?:font|line)\d+)[''"]')) {
                        $tok = $tm.Groups[1].Value
                        if (-not $themeTokens.Contains($tok)) {
                            $validList = (($themeTokens | Sort-Object) -join ", ")
                            Add-Failure "Unknown LycheeUI typography token '$tok' in ${rel}; valid tokens from Libs/LycheeUI/Theme.lua: $validList"
                        }
                    }
                }
                if ($motionMethods.Count -gt 0) {
                    foreach ($mm in [regex]::Matches($content, '\.Motion:(\w+)\s*\(')) {
                        $mName = $mm.Groups[1].Value
                        if (-not $motionMethods.Contains($mName)) {
                            $validMotion = (($motionMethods | Sort-Object) -join ", ")
                            Add-Failure "Unknown LycheeUI Motion method '$mName' in ${rel}; valid methods from Libs/LycheeUI/Motion.lua: $validMotion"
                        }
                    }
                    $motionVars = New-Object System.Collections.Generic.HashSet[string]
                    foreach ($mv in [regex]::Matches($content, '\blocal\s+(\w+)\s*=\s*[^\r\n]*\.Motion\b')) {
                        [void]$motionVars.Add($mv.Groups[1].Value)
                    }
                    foreach ($mvName in $motionVars) {
                        $patMv = "\b" + [regex]::Escape($mvName) + ":(\w+)\s*\("
                        foreach ($mm in [regex]::Matches($content, $patMv)) {
                            $mName = $mm.Groups[1].Value
                            if (-not $motionMethods.Contains($mName)) {
                                $validMotion = (($motionMethods | Sort-Object) -join ", ")
                                Add-Failure "Unknown LycheeUI Motion method '$mName' on '$mvName' in ${rel}; valid methods from Libs/LycheeUI/Motion.lua: $validMotion"
                            }
                        }
                    }
                }
                if ($styleControllerMethods.Count -gt 0) {
                    $styleVars = New-Object System.Collections.Generic.HashSet[string]
                    [void]$styleVars.Add("navigationStyle")
                    [void]$styleVars.Add("styleController")
                    [void]$styleVars.Add("_lycheeStyleController")
                    foreach ($sm in [regex]::Matches($content, '([A-Za-z_][A-Za-z0-9_.]*)\s*=\s*C\.Style\(')) {
                        $sv = $sm.Groups[1].Value
                        [void]$styleVars.Add($sv)
                        if ($sv.Contains('.')) {
                            [void]$styleVars.Add($sv.Substring($sv.LastIndexOf('.') + 1))
                        }
                    }
                    foreach ($sv in $styleVars) {
                        $patStyle = "(?:(?:\b|\.)" + [regex]::Escape($sv) + "):(\w+)\s*\("
                        foreach ($cm in [regex]::Matches($content, $patStyle)) {
                            $mName = $cm.Groups[1].Value
                            if (-not $styleControllerMethods.Contains($mName)) {
                                $validCtrl = (($styleControllerMethods | Sort-Object) -join ", ")
                                Add-Failure "Unknown LycheeUI StyleController method '$mName' on '$sv' in ${rel}; valid methods from Libs/LycheeUI/Styles.lua: $validCtrl"
                            }
                        }
                    }
                }
                if ($componentFns.Count -gt 0) {
                    foreach ($cf in [regex]::Matches($content, '(?:\bctx|\bself|\bhost|\bcontext|GetContext\(\))\.C\.(\w+)\s*\(')) {
                        $cName = $cf.Groups[1].Value
                        if (-not $componentFns.Contains($cName)) {
                            Add-Failure "Unknown LycheeUI Component function 'C.$cName' in ${rel}; verify export in Libs/LycheeUI/Components.lua"
                        }
                    }
                    if ($content -match '\.C\b' -and $content -notmatch '\blocal\s+C\s*=\s*\{') {
                        foreach ($cf in [regex]::Matches($content, '(?<!\.)\bC\.(\w+)\s*\(')) {
                            $cName = $cf.Groups[1].Value
                            if (-not $componentFns.Contains($cName)) {
                                Add-Failure "Unknown LycheeUI Component function 'C.$cName' in ${rel}; verify export in Libs/LycheeUI/Components.lua"
                            }
                        }
                    }
                }
                foreach ($mc in [regex]::Matches($content, '\bA\.([A-Z]\w*)\.([A-Z]\w*)[:.](\w+)\s*\(')) {
                    $modKey = "$($mc.Groups[1].Value).$($mc.Groups[2].Value)"
                    $mName = $mc.Groups[3].Value
                    if ($moduleExports.ContainsKey($modKey) -and $moduleExports[$modKey].Count -gt 0 -and -not $moduleExports[$modKey].Contains($mName)) {
                        Add-Failure "Unknown cross-module call 'A.${modKey}.${mName}()' in ${rel}; not exported by $($moduleSources[$modKey])"
                    }
                }
                foreach ($mc in [regex]::Matches($content, '\bA\.([A-Z]\w*)[:.](\w+)\s*\(')) {
                    $modKey = $mc.Groups[1].Value
                    $mName = $mc.Groups[2].Value
                    if ($moduleExports.ContainsKey($modKey) -and $moduleExports[$modKey].Count -gt 0 -and -not $moduleExports[$modKey].Contains($mName)) {
                        Add-Failure "Unknown cross-module call 'A.${modKey}:${mName}()' in ${rel}; not exported by $($moduleSources[$modKey])"
                    }
                }
                $lines = $content -split "`r?`n"
                $boundTargets = @{}
                for ($li = 0; $li -lt $lines.Length; $li++) {
                    $lineText = $lines[$li]
                    if ($lineText -match '^(?:local\s+)?function\b') {
                        $boundTargets.Clear()
                    }
                    if ($lineText -match ':Bind\(\s*([A-Za-z_][A-Za-z0-9_.]*)\s*,') {
                        $boundTargets[$matches[1]] = $li + 1
                    }
                    if ($boundTargets.Count -gt 0 -and $lineText -match '([A-Za-z_][A-Za-z0-9_.]*):SetScript\(\s*[''"](OnEnter|OnLeave|OnMouseDown|OnMouseUp)[''"]') {
                        $tgt = $matches[1]
                        $evt = $matches[2]
                        if ($boundTargets.ContainsKey($tgt)) {
                            Add-Failure "${tgt}:SetScript('$evt', ...) at ${rel}:$($li + 1) runs after :Bind($tgt, ...) at line $($boundTargets[$tgt]) and clobbers LycheeUI style handlers; set scripts before :Bind() or use :HookScript()"
                        }
                    }
                }
                if ($rel -match '^addon/LycheeGroupForever/Adapters/.*\.lua$') {
                    $inViewFn = $false
                    $viewGuarded = $false
                    $viewFnName = ""
                    for ($li = 0; $li -lt $lines.Length; $li++) {
                        $lineText = $lines[$li]
                        if ($lineText -match '^(?:local\s+)?function\s+([^\(\s]+)\s*\(([^\)]*)\)') {
                            $fnSig = $matches[1]
                            $fnArgs = $matches[2]
                            if ($fnArgs -match '\bview\b') {
                                $inViewFn = $true
                                $viewGuarded = $false
                                $viewFnName = $fnSig
                            } else {
                                $inViewFn = $false
                            }
                            continue
                        }
                        if ($inViewFn -and $lineText -match '^end\b') {
                            $inViewFn = $false
                            continue
                        }
                        if ($inViewFn -and -not $viewGuarded) {
                            if ($lineText -match '\bview\s*=\s*view\s+or\b' -or $lineText -match '\bif\b[^\r\n]*\bnot\b[^\r\n]*\bview\b[^\r\n]*\breturn\b') {
                                $viewGuarded = $true
                                continue
                            }
                            if ($lineText -match '(?<!and\s)\bview[\.:](\w+)' -and $lineText -notmatch '\bview\s+and\s+view[\.:]') {
                                Add-Failure "Unguarded external adapter parameter 'view.$($matches[1])' in ${rel}:$($li + 1) ($viewFnName) before nil check; guard 'if not view then return end' or 'view and view.<field>' first"
                                $inViewFn = $false
                            }
                        }
                    }
                }
                if ($luacExe) {
                    $disasm = & $luacExe.Source -p -l $_.FullName 2>&1
                    if ($LASTEXITCODE -eq 0) {
                        $badGlobals = New-Object System.Collections.Generic.HashSet[string]
                        foreach ($dline in $disasm) {
                            if ($dline -match 'GETGLOBAL\s+.*;\s+([A-Za-z_][A-Za-z0-9_]*)') {
                                $sym = $matches[1]
                                if (-not $allowedGlobals.Contains($sym)) {
                                    [void]$badGlobals.Add($sym)
                                }
                            }
                        }
                        foreach ($sym in ($badGlobals | Sort-Object)) {
                            Add-Failure "Undefined or unapproved Lua global '$sym' in ${rel}; declare local before use, access via _G, or allowlist a verified Forever 16001 API in tools/Check-Repo.ps1"
                        }
                    }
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
$addonDir = Join-Path $repoRoot "addon"
if (Test-Path $addonDir) {
    $coreTocPath = Join-Path $addonDir "LycheeGroupForever\LycheeGroupForever.toc"
    $expectedVersion = $null
    if (Test-Path $coreTocPath) {
        $vm = [regex]::Match([System.IO.File]::ReadAllText($coreTocPath), '(?m)^##\s*Version:\s*(\S+)')
        if ($vm.Success) { $expectedVersion = $vm.Groups[1].Value.Trim() }
    }
    Get-ChildItem -Path $addonDir -Directory | ForEach-Object {
        $pkgDir = $_.FullName
        $tocPath = Join-Path $pkgDir ($_.Name + ".toc")
        $tocRel = $tocPath.Substring($repoRoot.Length + 1).Replace('\', '/')
        if (-not (Test-Path $tocPath)) {
            Add-Failure "Missing package TOC: $tocRel"
            return
        }
        $tocLines = Get-Content -Path $tocPath
        $tocText = $tocLines -join "`n"
        if ($tocText -notmatch '(?m)^##\s*Interface:\s*16001\b') {
            Add-Failure "TOC Interface must be 16001 in $tocRel"
        }
        if ($tocText -notmatch '(?m)^##\s*AllowLoadGameType:\s*camelot\b') {
            Add-Failure "TOC AllowLoadGameType must be camelot in $tocRel"
        }
        $pvm = [regex]::Match($tocText, '(?m)^##\s*Version:\s*(\S+)')
        if (-not $pvm.Success) {
            Add-Failure "Missing ## Version header in $tocRel"
        } elseif ($expectedVersion -and $pvm.Groups[1].Value.Trim() -ne $expectedVersion) {
            Add-Failure "TOC Version mismatch in ${tocRel}: expected '$expectedVersion' (from LycheeGroupForever.toc), found '$($pvm.Groups[1].Value.Trim())'"
        }
        foreach ($rawLine in $tocLines) {
            $trimmed = $rawLine.Trim()
            if ($trimmed -eq "" -or $trimmed.StartsWith("#")) { continue }
            $targetPath = Join-Path $pkgDir $trimmed
            if (-not (Test-Path $targetPath)) {
                Add-Failure "Missing file '$trimmed' listed in $tocRel"
            }
        }
    }
}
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
