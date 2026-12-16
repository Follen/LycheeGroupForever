param(
    [string]$TlaJar = $env:TLA2TOOLS,
    [string[]]$Specs = @()
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

if (-not $TlaJar -and $env:LOCALAPPDATA) {
    $TlaJar = Join-Path $env:LOCALAPPDATA 'wewe/tools/tla2tools.jar'
}
if (-not $TlaJar -or -not (Test-Path -LiteralPath $TlaJar -PathType Leaf)) {
    throw 'TLC jar is missing. Pass -TlaJar or set TLA2TOOLS to tla2tools.jar.'
}
$jar = (Resolve-Path -LiteralPath $TlaJar).Path
$java = (Get-Command java -CommandType Application).Source | Select-Object -First 1
$formal = Join-Path (Split-Path -Parent $PSScriptRoot) 'formal'

$mutations = [ordered]@{
    AutoWhisperFsm = [ordered]@{
        'send-locked' = 'SafeSend'
        'skip-cooldown' = 'OncePerKindAndCooldown'
        'repeat-kind' = 'OncePerKindAndCooldown'
        'ask-when-full' = 'FullTakesPriority'
        'leak-timer' = 'SingleDeadline'
        'ignore-manual' = 'Cancelled'
    }
    LoaderLifecycle = [ordered]@{
        'skip-loading-guard' = 'NoDuplicateLoad'
        'skip-ready-emit' = 'NoStrandedWaiters'
        'skip-ready-owner-cleanup' = 'NoStrandedWaiters'
        'skip-failed-owner-cleanup' = 'NoStrandedWaiters'
        'skip-wake-prune' = 'WakePrunedAfterDispatch'
        'unregister-active-event' = 'WakePrunedAfterDispatch'
    }
    NativeCommentLease = [ordered]@{
        'leave-reply-focus' = 'NoDetachedFocus'
        'omit-parent-restore' = 'ReleasedResources'
        'omit-anchor-restore' = 'ReleasedResources'
        'omit-font-restore' = 'ReleasedResources'
        'omit-script-restore' = 'ReleasedResources'
        'omit-appearance-restore' = 'ReleasedResources'
        'omit-focus-restore' = 'ReleasedResources'
        'clear-focus-on-empty-release' = 'ReleaseIsIdempotent'
        'omit-auth-popup' = 'UnauthenticatedClickOpensPopup'
        'skip-parent-watch' = 'LeasedParentOwned'
    }
    ForeverIdentity = [ordered]@{
        'drop-surname-key' = 'DistinctSurnameKeys'
        'alias-incomplete' = 'IncompleteDoesNotAlias'
        'compare-first-only' = 'ExactSelf'
        'reject-regional-hyphen' = 'SeparatorAliases'
    }
    SearchListingFsm = [ordered]@{
        'self-beacon' = 'RecruitBeacon'
        'skip-search-inflight-guard' = 'SearchQueueBound'
        'append-pending-search' = 'SearchQueueBound'
        'keep-pending-on-exit' = 'BrowseExitDropsPending'
        'keep-backoff-on-exit' = 'BrowseExitClearsBackoff'
        'keep-results-watching-on-exit' = 'DetachedSearchIdle'
        'keep-results-on-category-switch' = 'RetainedResultsMatchDone'
        'drop-flush-on-suspend-without-resume' = 'DoneAttachedHasResultsOrFlush'
        'flash-empty-before-flush' = 'NoFalseEmptyFlash'
        'omit-lockdown-notify' = 'LockdownFlushSettled'
        'keep-rows-on-lockdown' = 'LockdownFlushSettled'
        'keep-pending-on-lockdown' = 'LockdownFlushSettled'
        'skip-voice-rollback' = 'VoiceRolledBackOnRejection'
        'omit-listing-timer-cancel' = 'ListingTimeoutCleared'
    }
    P2PApplyFsm = [ordered]@{
        'invite-without-app' = 'NoStaleInvite'
        'retain-replaced-invite' = 'AcceptOnlyLatest'
        'skip-app-limit' = 'AppSlotBound'
        'send-ack-on-apply' = 'LeaderZeroAckOnApply'
        'keep-applicants-on-delist' = 'LeaderQueueRequiresActiveManagedListing'
        'accept-partial-beacon' = 'BeaconExactMatch'
        'trust-cached-beacon' = 'BeaconExactMatch'
        'send-before-app-limit' = 'NoRejectedWhisper'
        'skip-detached-delist' = 'DetachedDelistClosesApplication'
        'cancel-wrong-party' = 'PartyIdentityExact'
        'apply-wrong-party' = 'PartyIdentityExact'
        'keep-previous-party' = 'PartyIdentityExact'
        'keep-role-on-cancel' = 'InvitedRolesOwned'
        'keep-role-on-decline' = 'InvitedRolesOwned'
        'keep-role-on-eviction' = 'InvitedRolesOwned'
        'ignore-decline-sender' = 'DeclineOnlyMatchingLeader'
        'skip-applicant-cap' = 'ApplicantCapBound'
    }
    ResultsPoolFsm = [ordered]@{
        'skip-advertised-role-read' = 'NoSoloRosterReuse'
        'double-free-aliased-counts' = 'NoDoubleFree'
        'double-free-party-classes' = 'NoDoubleFree'
        'keep-released-party-facts' = 'PartySetsOwned'
        'skip-party-spec-release' = 'PartySetsReturned'
        'recycle-without-clear' = 'NoAliasedOwnership'
        'ignore-pool-cap' = 'PoolCapsBounded'
        'leak-counts-on-reuse' = 'CountsPoolNoLeak'
        'skip-prev-leader-capture' = 'LeaderIndexExact'
        'reuse-stale-roster' = 'NoStaleRosterReuse'
        'reuse-across-capacity' = 'NoStaleRosterReuse'
        'reuse-solo-roster' = 'NoSoloRosterReuse'
        'notify-before-publish' = 'PublishedRowsOwned'
    }
    GuideSandboxFsm = [ordered]@{
        'live-contact-action' = 'NoSandboxLeakToLive'
        'leak-sandbox-write' = 'NoSandboxLeakToLive'
        'omit-timer-cancel-on-stop' = 'InactiveCleanResources'
        'omit-event-cleanup-on-stop' = 'InactiveCleanResources'
        'omit-provider-restore-on-stop' = 'InactiveCleanResources'
        'omit-finish-provider-restore' = 'ProvidersMatchSandbox'
        'skip-start-reentry-guard' = 'NoDoubleStartCorruption'
        'ignore-combat-stop' = 'CombatTerminatesGuide'
        'skip-host-onhide-stop' = 'ClosedHostTerminatesSandbox'
    }
    WhisperMonitorFsm = [ordered]@{
        'keep-whisper-events-when-inactive' = 'WhisperSubscriptionsExact'
        'omit-authority-watch' = 'AuthorityWatchedWhenUnmanagedActive'
        'keep-inbox-on-delist' = 'InactiveClearsCreateOnly'
        'skip-unread-decrement-on-evict' = 'UnreadCountExact'
        'skip-sender-cap' = 'OrderAndCapsValid'
        'reunread-invited-on-incoming' = 'JoinedAndInvitedMonotonic'
        'create-thread-on-outgoing' = 'ExcludedSendersNeverCaptured'
        'drop-applicant-whisper' = 'ExcludedSendersNeverCaptured'
    }
    StableResultsFsm = [ordered]@{
        'solo-beacon' = 'RecruitIsTeam'
        'remove-delisted-on-pending' = 'StableOrderOnLiveUpdates'
        'reorder-on-pending-update' = 'StableOrderOnLiveUpdates'
        'full-refresh-on-background-event' = 'StableOrderOnLiveUpdates'
        'rebuild-on-social-event' = 'StableOrderOnLiveUpdates'
        'remove-mismatch-on-role-update' = 'StableOrderOnLiveUpdates'
        'prepend-append-row' = 'StableOrderOnLiveUpdates'
        'duplicate-append-row' = 'NoOrphanOrDuplicateVisible'
        'append-blocked-row' = 'OnlyEligibleAppends'
        'append-delisted-row' = 'OnlyEligibleAppends'
        'ignore-blocked-case' = 'OnlyEligibleAppends'
        'omit-eligible-row' = 'EligibleRowsVisible'
        'skip-mismatch-update' = 'MismatchExact'
        'skip-members-mismatch' = 'MismatchExact'
        'drop-bg-read-on-combined-flush' = 'CombinedReadsNativeResults'
        'drop-bg-read-on-rebuild' = 'CombinedReadsNativeResults'
        'leak-party-facts-on-delist' = 'DelistedReleasesPartyFacts'
        'resurrect-delisted-row' = 'DelistedMonotonicUntilRefresh'
        'allow-click-delisted-row' = 'NoDelistedInteraction'
        'whisper-relisted-placeholder' = 'NoDelistedInteraction'
        'skip-dim-reset-on-refresh' = 'VisibleMatchesDimmedState'
        'leave-orphan-delisted-on-redraw' = 'NoOrphanOrDuplicateVisible'
        'ignore-level-direction' = 'LevelSortReverses'
    }
    CreateRoleSyncFsm = [ordered]@{
        'group-self' = 'NoGroupedSelf'
        'allow-empty-solo-role' = 'SoloExactlyOne'
        'allow-multi-solo-role' = 'SoloExactlyOne'
        'allow-unavailable-class-role' = 'RolesWithinClass'
        'omit-player-roles-assigned-event' = 'GroupFollowsAssignedRole'
        'highlight-solo-when-unassigned' = 'GroupFollowsAssignedRole'
        'allow-unavailable-self-menu' = 'SelfMenuWithinClass'
        'write-shifted-slot' = 'RoleWriteMatchesMember'
        'read-stale-native-after-toggle' = 'PendingToggleImmediate'
        'ignore-native-solo-update' = 'SoloMatchesNativeWhenPresent'
        'omit-payload-roles' = 'PublishContractExact'
        'publish-solo-roles-when-grouped' = 'PublishContractExact'
        'allow-combat-set-role' = 'NoCombatGroupRoleWrite'
    }
    OverlayTooltipFsm = [ordered]@{
        'host-before-dock' = 'EscapePrecedence'
        'keep-blocker-on-reopen' = 'HostLifecycle'
        'reenter-active-tab' = 'ActiveTabStable'
        'stack-modals' = 'ModalExclusive'
        'tooltip-before-modal' = 'EscapePrecedence'
        'save-cancelled-size' = 'ResizeSavePolicy'
        'keep-old-member' = 'MemberCurrent'
        'retain-pin-on-reuse' = 'PinBoundToParty'
    }
    NotesReminderFsm = [ordered]@{
        'skip-record-flag' = 'RecordsFlagExact'
        'reenter-notes' = 'DraftPreserved'
        'ignore-unknown-class' = 'UnknownClearsClass'
        'copy-profile-on-rename' = 'ClassFollowsIdentity'
        'acquire-for-invites' = 'RosterSubscriptionExact'
        'listen-for-party-only' = 'InviteSubscriptionExact'
        'repeat-active-invite' = 'InviteOncePerCycle'
        'retain-invite-on-disable' = 'InviteReset'
        'omit-lowercase-alias' = 'BlockedCaseEquivalent'
    }
    FloatingApiFsm = [ordered]@{
        'double-count-followup' = 'IncomingCountExact'
        'bypass-explicit-anchor' = 'ExternalPopupAvailable'
        'steal-active-mount' = 'MountOwnerExclusive'
        'detach-foreign-mount' = 'MountOwnerExclusive'
        'hide-foreign-popup' = 'PopupOwnerExclusive'
        'leak-fade-driver' = 'HiddenPanelClean'
        'click-after-drag' = 'DragSuppressesClick'
    }
    ConfigPrefsFsm = [ordered]@{
        'allow-empty-template' = 'EnabledHasTemplate'
        'partial-invalid-batch' = 'BatchAtomic'
        'persist-session-filter' = 'SessionIsolated'
        'ignore-reload-sort' = 'SessionDefaultSort'
        'duplicate-favorite' = 'FavoritesUnique'
        'skip-favorite-eviction' = 'FavoritesBounded'
        'accept-old-revision' = 'RevisionIncreases'
        'report-failed-main' = 'MainFallbackReported'
    }
    WhisperCatalogFsm = [ordered]@{
        'report-stale' = 'ReportLive'
        'allow-stale-target' = 'TargetMatches'
        'ignore-chat-lockdown' = 'ChatUnlocked'
        'ignore-delisted-row' = 'ListingLive'
        'invite-without-authority' = 'InviteAuthorized'
        'skip-picker-refresh' = 'OpenCatalogCurrent'
        'drop-namesake-child' = 'AllVariantsVisible'
        'submit-stale-selection' = 'CommittedSelectionExact'
        'keep-recycled-slot' = 'RosterSlotsExact'
        'retain-last-subscription' = 'RelationsReleased'
    }
    RosterInspectFsm = [ordered]@{
        'read-original-slot' = 'SpecMatchesGuid'
        'drop-shifted-ready' = 'ReadableReadyApplied'
        'consume-unrelated-ready' = 'LateReadyIgnored'
        'keep-attempt-after-drop' = 'RetryRemainsPossible'
        'retry-first-slot' = 'NoRetryStarvation'
    }
}
$knownFindings = [ordered]@{
    SearchListingFsm = @('BrowseExitClearsBackoff')
    ResultsPoolFsm = @('CountsPoolNoLeak', 'LeaderIndexExact')
}

function Invoke-Tlc {
    param([string]$Spec, [string]$Configuration, [string]$Label)

    Set-Content -LiteralPath "$Spec.cfg" -Value $Configuration -Encoding ascii
    $output = & $java "-Djava.io.tmpdir=$scratch" -XX:+UseParallelGC -Xmx512m -cp $jar tlc2.TLC -workers 1 -fp 0 -metadir $Label -config "$Spec.cfg" $Spec 2>&1
    $code = $LASTEXITCODE
    $log = $output -join [Environment]::NewLine
    $verdict = [regex]::Match($log, '(?m)^Error: Invariant (\w+) is violated\b')
    [pscustomobject]@{
        ExitCode = $code
        Log = $log
        Invariant = $verdict.Groups[1].Value
        Passed = $code -eq 0 -and $log.Contains('Model checking completed. No error has been found.')
        Counts = [regex]::Match($log, '(?m)^[\d,]+ states generated, [\d,]+ distinct states found, [\d,]+ states left on queue\.').Value
    }
}

function Set-Mutation {
    param([string]$Configuration, [string]$Mutation)

    $Configuration -replace '(?m)^CONSTANT Mutation = "none"\r?$', ('CONSTANT Mutation = "{0}"' -f $Mutation)
}

$scratch = [IO.Directory]::CreateTempSubdirectory('lgf-tlc-').FullName
$errors = 0
$findings = 0
$kills = 0
Push-Location -LiteralPath $scratch
try {
    $selectedSpecs = if ($Specs.Count -gt 0) { @($Specs) } else { @($mutations.Keys) }
    foreach ($spec in $selectedSpecs) {
        if (-not $mutations.Contains($spec)) { throw "Unknown formal spec: $spec" }
        Copy-Item -LiteralPath (Join-Path $formal "$spec.tla") -Destination $scratch
        $config = Get-Content -Raw -LiteralPath (Join-Path $formal "$spec.cfg")
        $rules = [regex]::Matches($config, '(?m)^INVARIANT (\w+)\r?$') |
            ForEach-Object { $_.Groups[1].Value }
        $covered = @($mutations[$spec].Values)
        $uncovered = @($rules | Where-Object { $_ -notin $covered })
        if ($uncovered.Count -gt 0) {
            throw "$spec has invariants without a negative control. $uncovered"
        }

        $baseline = Invoke-Tlc $spec $config "$spec-baseline"
        if ($baseline.Passed) {
            Write-Output "PASS $spec $($baseline.Counts)"
        } elseif ($knownFindings.Contains($spec) -and $baseline.ExitCode -eq 12 -and ($baseline.Invariant -in $knownFindings[$spec])) {
            $specFindings = $knownFindings[$spec]
            $baseNoInv = $config -replace '(?m)^INVARIANT \w+\r?\n?', ''
            foreach ($findingName in $specFindings) {
                $singleCfg = $baseNoInv.TrimEnd() + "$([Environment]::NewLine)INVARIANT $findingName"
                $singleRes = Invoke-Tlc $spec $singleCfg "$spec-finding-$findingName"
                if ($singleRes.ExitCode -eq 12 -and $singleRes.Invariant -eq $findingName) {
                    $findings++
                    Write-Output "FINDING $spec $findingName $($singleRes.Counts)"
                } else {
                    $errors++
                    Write-Output "FAIL $spec expected finding $findingName, got exit $($singleRes.ExitCode)"
                }
            }
            $repaired = $config -replace 'CONSTANT ResetBrowseBackoff = FALSE', 'CONSTANT ResetBrowseBackoff = TRUE'
            $repaired = $repaired -replace 'CONSTANT RecycleMemberCountsOnReuse = FALSE', 'CONSTANT RecycleMemberCountsOnReuse = TRUE'
            $repaired = $repaired -replace 'CONSTANT SavePrevLeaderBeforeCapture = FALSE', 'CONSTANT SavePrevLeaderBeforeCapture = TRUE'
            $control = Invoke-Tlc $spec $repaired "$spec-repair-control"
            if ($control.Passed) {
                Write-Output "PASS $spec repair control (model only) $($control.Counts)"
            } else {
                $errors++
                Write-Output "FAIL $spec repair control $($control.Log)"
            }
            $otherRules = $config
            foreach ($findingName in $specFindings) {
                $otherRules = $otherRules -replace "(?m)^INVARIANT $findingName\r?\n?", ''
            }
            $rest = Invoke-Tlc $spec $otherRules "$spec-other-invariants"
            if ($rest.Passed) {
                Write-Output "PASS $spec remaining invariants on current code $($rest.Counts)"
            } else {
                $errors++
                Write-Output "FAIL $spec remaining invariants $($rest.Log)"
            }
        } else {
            $errors++
            Write-Output "FAIL $spec baseline $($baseline.Log)"
        }

        $mutationBase = $config -replace '(?m)^INVARIANT \w+\r?\n?', ''
        foreach ($mutation in $mutations[$spec].Keys) {
            $rule = $mutations[$spec][$mutation]
            if ($rule -notin $rules) { throw "$spec mutation $mutation targets an unconfigured invariant $rule" }

            $mutant = Set-Mutation $mutationBase $mutation
            if ($mutation -eq 'keep-backoff-on-exit') {
                $mutant = $mutant -replace 'CONSTANT ResetBrowseBackoff = FALSE', 'CONSTANT ResetBrowseBackoff = TRUE'
            }
            if ($spec -eq 'ResultsPoolFsm') {
                $mutant = $mutant -replace 'CONSTANT RecycleMemberCountsOnReuse = FALSE', 'CONSTANT RecycleMemberCountsOnReuse = TRUE'
                $mutant = $mutant -replace 'CONSTANT SavePrevLeaderBeforeCapture = FALSE', 'CONSTANT SavePrevLeaderBeforeCapture = TRUE'
            }
            $mutant = $mutant.TrimEnd() + "$([Environment]::NewLine)INVARIANT $rule"
            $result = Invoke-Tlc $spec $mutant "$spec-$mutation"
            if ($result.ExitCode -eq 12 -and $result.Invariant -eq $rule) {
                $kills++
                Write-Output "CAUGHT $spec $mutation -> $rule"
            } else {
                $errors++
                Write-Output "FAIL $spec $mutation expected $rule, got exit $($result.ExitCode)"
                Write-Output $result.Log
            }
        }
    }
} finally {
    Pop-Location
    $scratchParent = Split-Path -Parent (Resolve-Path -LiteralPath $scratch).Path
    if ($scratchParent -eq [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath())) {
        Remove-Item -LiteralPath $scratch -Recurse -Force
    }
}

Write-Output "FORMAL mutations caught=$kills, baseline findings=$findings, unexpected results=$errors"
if ($errors -gt 0 -or $findings -gt 0) { exit 1 }
exit 0
