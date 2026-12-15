---
name: verify-lgf-formal
description: "Model-check all 16 LycheeGroupForever state machines across Core, Group, Notes, UI, and Guide (LoaderLifecycle, NativeCommentLease, ForeverIdentity, SearchListingFsm, P2PApplyFsm, ResultsPoolFsm, GuideSandboxFsm, WhisperMonitorFsm, StableResultsFsm, CreateRoleSyncFsm, OverlayTooltipFsm, NotesReminderFsm, FloatingApiFsm, ConfigPrefsFsm, WhisperCatalogFsm, and RosterInspectFsm). Run TLC, replay counterexamples in Lua, and keep every model synchronized with the addon."
---

# Verify LycheeGroupForever state machines

The models in `formal/` describe the Forever 16001 addon across all five packages. TLC checks every reachable state within the bounds below. Use the paired `.tla` and `.cfg` files to check one subsystem and the runner to verify all sixteen.

## Run

Use PowerShell 7, Java 21 on PATH, and [TLA+ Tools v1.7.4](https://github.com/tlaplus/tlaplus/releases/tag/v1.7.4), which reports TLC 2.19 revision `5a47802`. The verified JAR SHA-256 is `936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88`. The runner accepts `-TlaJar` or `TLA2TOOLS` and falls back to `$env:LOCALAPPDATA\wewe\tools\tla2tools.jar`.

```powershell
pwsh -NoProfile -File tools/Verify-Formal.ps1
```

The runner checks each baseline with one TLC worker and uses temporary configs to check each mutation against its named invariant. A mutation is caught only when TLC returns its invariant-violation exit code and names the expected rule. Exit 0 requires all sixteen baselines passing and every mutation caught. Exit 1 covers any active baseline finding, a missed mutation, or a verification error. Read each result with `/statechart` to see the explored transitions or the shortest violation path. Reproduce that path with the Lua 5.1 fixtures before treating a model violation as a source bug.

### Verified status

All **sixteen** baseline specifications pass TLC (`LoaderLifecycle` 144 distinct states, `NativeCommentLease` 78 distinct states, `ForeverIdentity` 2,880 distinct states, `SearchListingFsm` 13,008 distinct states, `P2PApplyFsm` 547,392 distinct states, `ResultsPoolFsm` 115,529 distinct states, `GuideSandboxFsm` 93 distinct states, `WhisperMonitorFsm` 57,600 distinct states, `StableResultsFsm` 8,536 distinct states, `CreateRoleSyncFsm` 6,384 distinct states, `OverlayTooltipFsm` 10,241 distinct states, `NotesReminderFsm` 2,988 distinct states, `FloatingApiFsm` 130 distinct states, `ConfigPrefsFsm` 99 distinct states, `WhisperCatalogFsm` 5,960 distinct states, `RosterInspectFsm` 162 distinct states) and all **152/152** negative mutation controls trigger their named safety invariant (`exit 0`, `baseline findings=0, unexpected results=0`).

The full-repository formal audit on `2460b2b` surfaced and fixed 23 real counterexamples across all five packages (all reproduced and locked with Lua 5.1 regression tests, `2,646` assertions passing):

- **`SearchListingFsm`**: False `"暂无招募"` flash during the 200 ms `QueueFull` / 1-frame `Resume` read window, plus missing `"search"` notification when `Results:Flush()` aborts on chat lockdown. Fixed via `Results:IsSyncing()`, `Group:IsResultsSyncing()`, `Find/Page.lua:UpdateStatus()`, and lockdown notification.
- **`P2PApplyFsm`**: Whisper sent before enforcing `MaxApps` (rejected apply leaked outbound whisper), cached beacon trusted instead of re-verifying live `info` beacon, detached `LFG_LIST_SEARCH_RESULT_UPDATED` delist dropped while applications were active, `CANCEL` / `SetListingState` missing `partyGUID` verification, and stale `invitedRoles` surviving cancel/decline/eviction.
- **`ResultsPoolFsm`**: Synchronous `OnListingDelisted` emitted before `Rebuild()` / `PublishStableUpdates()` could expose a recycled row under an old published key, plus missing capacity-mode (`<= 5` vs `> 5`) check in `canReuseRoster` and `Capture` mutation detection.
- **`StableResultsFsm`**: Live `filterMismatch` skipped `minMembers`/`maxMembers` filters, `Whisper:ValidateTarget` lacked `row.isDelisted` guard for relisted placeholders, `BlockedLeaders` / `FilterSort` missed case-insensitive matches, and `FilterSort` Level column failed to reverse on `sortDesc`.
- **`CreateRoleSyncFsm`**: Grouped `assignedRole == "NONE"` highlighted solo saved role, grouped self-row menu offered roles outside `UnitGetAvailableRoles("player")`, and teammate role menu wrote by stale party slot after roster reorder.
- **`OverlayTooltipFsm`**: Tooltip kept stale pinned `self.member` after that member departed on a same-listing refresh, and re-clicking the already-active tab re-entered the page and wiped unsaved drafts.
- **`NotesReminderFsm`**: Notes editor could not clear class back to `"unknown"` (`false`), renaming a new note inherited the previous player's prefilled class, `RosterReminder` acquired `Platform.Roster` when only `inviteReminder` was enabled, `inviteNotified` stuck after disable/cancel/join, and `BlockedLeaders` only indexed one casing.
- **`FloatingApiFsm`**: `API:ShowPopup` bypassed `IsAvailable()` when given an explicit DataBroker anchor and failed to dismiss an active external popup when disabled.
- **`ConfigPrefsFsm`**: `FindPreferences` ignored configured `defaultSort` after reload when `rememberFilters == false`; `Theme/Import.lua` reported custom theme active instead of built-in fallback and readable error when `main` compilation failed.
- **`WhisperCatalogFsm`**: Open `ActivityPicker` did not refresh on `"activities"` updates, could submit stale activity/group keys, and `Catalog:AddSubAreas` dropped sub-areas sharing the group's name.
- **`RosterInspectFsm`**: `Platform/Roster.lua` read the original `partyN` slot instead of resolving `INSPECT_READY(guid)` to the current unit, permanently skipped retries after a dropped inspect, and starved later slots behind repeated retries of slot 1.

## Covered paths and properties

### LoaderLifecycle

- `addon/LycheeGroupForever/Core/Loader.lua` (`RegisterManifest`, `EnsureModule`, `LoadAddon`, `MarkReady`, `Ready`, `Fail`, `OnModuleReady`), `Core/Events.lua` (`On`, `Emit`, `OffOwner`), and `Entrypoints.lua` (`Initialize`, `RegisterWake`, `Terminal`, `WakeModules`, `PruneWake`).
- `NoDuplicateLoad`, `NoStrandedWaiters`, and `WakePrunedAfterDispatch` (6 mutations).
- Bound: one manifest at a time (group/notes), two waiters, corresponding wake events, synchronous reentrant load callbacks.

### NativeCommentLease

- `addon/LycheeGroupForever_UI/Native.lua` (`AcquireComment`, `Configure`, `SyncFont`, `BindScripts`, `IsAuthenticated`, `ShowAuthenticatorPopup`, `ReleaseComment`, `GetLeaseState`, `WatchParent`, `WatchWindow`, `WatchShell`, `SaveRegion`, `RestoreRegion`, `Restore`), `Host.lua` `FinishHide`, and `Create/Page.lua` `Leave`.
- `ReleasedResources`, `ReleaseIsIdempotent`, `UnauthenticatedClickOpensPopup`, and `LeasedParentOwned` (9 mutations).
- Bound: one stock comment/edit-box pair, one shell, both auth outcomes, stock enabled/focus combinations.

### ForeverIdentity

- `addon/LycheeGroupForever/Platform/Identity.lua` (`GetSurnameSeparator`, `WhisperSeparator`, `IsRegionalUniqueNames`, `SplitParts`, `FromUnit`, `CanonicalKey`, `IsPlayerMe`) and `addon/LycheeGroupForever_Notes/Domain/Store.lua` (`Normalize`, `Index`, `Unindex`, `Save`, `Find`, `Remove`).
- `DistinctSurnameKeys`, `IncompleteDoesNotAlias`, `ExactSelf`, and `SeparatorAliases` (4 mutations).
- Bound: three first-name spellings, four surname spellings, both regional modes, six input forms, three native `NameUtil` outcomes.

### SearchListingFsm

- `addon/LycheeGroupForever_Group/Search.lua`, `Results.lua` (`Suspend`, `Resume`, `IsSyncing`, `Flush`, `Reset`), `Game.lua` (`RefreshSubscriptions`, `work.groupRestriction`), `Listing.lua`, `Voice.lua`, and `addon/LycheeGroupForever_UI/Find/Page.lua` (`UpdateStatus`, `Leave`).
- `SearchQueueBound`, `BrowseExitDropsPending`, `BrowseExitClearsBackoff`, `DetachedSearchIdle`, `RetainedResultsMatchDone`, `DoneAttachedHasResultsOrFlush`, `NoFalseEmptyFlash`, `LockdownFlushSettled`, `VoiceRolledBackOnRejection`, and `ListingTimeoutCleared` (13 mutations).
- Bound: two categories, three search request IDs, two reusable listing request IDs, two voice providers, five throttling levels, chat-lockdown flush aborts, and Find UI status projection (`searching` vs `noListings` vs `rows`).

### P2PApplyFsm

- `addon/LycheeGroupForever_Group/Domain/ApplyProtocol.lua`, `Apply.lua`, `Game.lua` (`LFG_LIST_SEARCH_RESULT_UPDATED`), and `Listing.lua` (`partyGUID` preservation).
- `AppSlotBound`, `LeaderZeroAckOnApply`, `LeaderQueueRequiresActiveManagedListing`, `BeaconExactMatch`, `NoRejectedWhisper`, `DetachedDelistClosesApplication`, `PartyIdentityExact`, `InvitedRolesOwned`, `DeclineOnlyMatchingLeader`, and `ApplicantCapBound` (15 mutations).
- Bound: two applicants, two listings/party GUIDs, `MaxApps = 2`, `MaxApplicants = 2`, live vs cached beacon drift, detached Find delist events, and invite/cancel/decline/eviction auto-role lifecycle.

### ResultsPoolFsm

- `addon/LycheeGroupForever_Group/Results.lua` (`Pop`, `Push`, `RecycleMembers`, `RecycleRow`, `ReleaseLeaderIDs`, `ReadCounts`, `CaptureCompactRoster`, `Capture`, `TrackLeader`, `RemoveRecord`, `Delist`, `DecorateRow`, `Reset`, `Flush`).
- `NoDoubleFree`, `PartySetsOwned`, `PartySetsReturned`, `NoAliasedOwnership`, `PoolCapsBounded`, `CountsPoolNoLeak`, `LeaderIndexExact`, `NoStaleRosterReuse`, `NoSoloRosterReuse`, and `PublishedRowsOwned` (12 mutations).
- Bound: two listing IDs, two leaders, two party GUIDs, solo / 5-man compact / raid (>5) modes, two table tokens per pool, pool caps `1/1/1/2`, and deferred `OnListingDelisted` notification ordering after view publish.

### GuideSandboxFsm

- `addon/LycheeGroupForever_Guide/Guide.lua`, `Sandbox.lua`, and `addon/LycheeGroupForever_UI/Host.lua` (`SetGuideProviders`, `GetGroup`, `GetNotes`).
- `NoSandboxLeakToLive`, `InactiveCleanResources`, `ProvidersMatchSandbox`, `NoDoubleStartCorruption`, `CombatTerminatesGuide`, and `ClosedHostTerminatesSandbox` (8 mutations).
- Bound: one guide controller, one host window, three pages, six ordered steps, combat toggle, single timer-armed flag.

### WhisperMonitorFsm

- `addon/LycheeGroupForever_Group/Domain/WhisperInbox.lua`, `WhisperMonitor.lua`, `Game.lua` (`RefreshSubscriptions`, `CheckListingAuthority`), and `addon/LycheeGroupForever_UI/Create/Whispers.lua`.
- `WhisperEventsRequireActiveManagedListing`, `AuthorityWatchedWhenUnmanagedActive`, `InactiveListingClearsInbox`, `UnreadCountExact`, `OrderAndCapsValid`, `JoinedAndInvitedMonotonic`, and `ExcludedSendersNeverCaptured` (8 mutations).
- Bound: three senders, `MaxSenders = 2`, `MaxMessages = 2`, chat lockdown, roster/applicant membership, inline reply lifecycle.

### StableResultsFsm

- `addon/LycheeGroupForever_Group/Results.lua` (`Flush`, `SyncResults`, `Rebuild`, `PublishStableUpdates`), `Domain/FilterSort.lua` (`Matches`, `SortCompare`), `Whisper.lua` (`ValidateTarget`), `Game.lua`, `Group.lua`, `Find/Page.lua`, and `Tooltip.lua`.
- `StableOrderOnLiveUpdates`, `OnlyEligibleAppends`, `EligibleRowsVisible`, `NoOrphanOrDuplicateVisible`, `MismatchExact`, `VisibleMatchesDimmedState`, `CombinedReadsNativeResults`, `DelistedReleasesPartyFacts`, `DelistedMonotonicUntilRefresh`, `NoDelistedInteraction`, and `LevelSortReverses` (22 mutations).
- Bound: three listings, native presence, full filter/eligibility changes (including member counts and case-insensitive blocked leaders), level sort direction, and delisted placeholder interaction guards.

### CreateRoleSyncFsm

- `addon/LycheeGroupForever/Platform/Compat.lua` (`SetPlayerRole`), `Platform/Roster.lua` (`PLAYER_ROLES_ASSIGNED`), `addon/LycheeGroupForever_UI/Components.lua` (`ResolveSoloRoles`, `SaveSoloRoles`), and `addon/LycheeGroupForever_UI/Create/Page.lua`.
- `SoloExactlyOne`, `RolesWithinClass`, `GroupFollowsAssignedRole`, `PendingToggleImmediate`, `SelfMenuWithinClass`, `RoleWriteMatchesMember`, `SoloMatchesNativeWhenPresent`, `PublishContractExact`, and `NoCombatGroupRoleWrite` (12 mutations).
- Bound: three class shapes (`{"D"}`, `{"T","D"}`, `{"T","H","D"}`), solo/group transitions, unassigned (`NONE`) grouped role, teammate slot shifts, native role updates, combat lockdown, and listing publication.

### OverlayTooltipFsm

- `addon/LycheeGroupForever_UI/Host.lua` (`Open`, `Hide`, `FinishHide`, `ShowTab`, resize drag/cancel, Escape handling), `OverlayHost.lua` (exclusive modal stacking & Escape precedence), and `Tooltip.lua` (`ShowListing`, `PinMember`, same-listing refresh & member reconciliation).
- `HostLifecycle`, `ActiveTabStable`, `ModalExclusive`, `EscapePrecedence`, `ResizeSavePolicy`, `MemberCurrent`, and `PinBoundToParty` (7 mutations).
- Bound: one host window (`closed`/`open`/`fading`), two mutually exclusive modals (`filter`/`transfer`), dropdown menu, resize drag with guide/cancel flags, two listings, and roster revisions `0..2`.

### NotesReminderFsm

- `addon/LycheeGroupForever_Notes/Domain/Store.lua`, `Notes.lua`, `RosterReminder.lua`, `addon/LycheeGroupForever/BlockedLeaders.lua`, and `addon/LycheeGroupForever_UI/Notes/Page.lua`.
- `RecordsFlagExact`, `DraftPreserved`, `UnknownClearsClass`, `ClassFollowsIdentity`, `RosterSubscriptionExact`, `InviteSubscriptionExact`, `InviteOncePerCycle`, `InviteReset`, and `BlockedCaseEquivalent` (9 mutations).
- Bound: two players (`Alice`, `Bob`), four reminder modes (`off`, `invite`, `party`, `both`), editor draft/rename/class-clear transitions, invite lifecycle, and mixed-case blocked-leader keys.

### FloatingApiFsm

- `addon/LycheeGroupForever/API.lua` (`IsAvailable`, `IsAttached`, `Attach`, `Detach`, `ShowPopup`, `HidePopup`, `PublishStatus`), `addon/LycheeGroupForever/Floating.lua` (external popup ownership, fade/delay drivers, minimap drag vs click), and `addon/LycheeGroupForever/Adapters/DataBroker.lua`.
- `ExternalPopupAvailable`, `MountOwnerExclusive`, `PopupOwnerExclusive`, `HiddenPanelClean`, and `DragSuppressesClick` (6 mutations).
- Bound: floating/external toggles, two external mount owners (`barA`, `barB`), DataBroker popup owner (`broker`), panel animation phases, and minimap drag/click sequence.

### ConfigPrefsFsm

- `addon/LycheeGroupForever/Configuration.lua` (atomic batch writes), `FindPreferences.lua` (session vs persistent filters, `defaultSort` inheritance on reload, bounded unique favorites), and `addon/LycheeGroupForever/Theme/Import.lua` (monotonic import revisions and `main` theme compilation fallback reporting).
- `BatchAtomic`, `SessionIsolated`, `SessionDefaultSort`, `FavoritesUnique`, `FavoritesBounded`, `RevisionIncreases`, and `MainFallbackReported` (7 mutations).
- Bound: two-key batch writes, remember-filter toggle and reload, three favorite keys with cap 2, and theme revisions `1..3` with lazy `main` compilation success/failure.

### WhisperCatalogFsm

- `addon/LycheeGroupForever_Group/Whisper.lua` (`ValidateTarget`, `Send`, `Invite`), `Catalog.lua` (`AddSubAreas`), `addon/LycheeGroupForever_UI/Find/ActivityPicker.lua` (open refresh & commit pruning), `addon/LycheeGroupForever_UI/Members.lua` (slot/counts recycling across solo/party/raid), and `addon/LycheeGroupForever/Platform/Relations.lua` (ref-counted social subscriptions).
- `TargetMatches`, `ChatUnlocked`, `ListingLive`, `InviteAuthorized`, `OpenCatalogCurrent`, `AllVariantsVisible`, `CommittedSelectionExact`, `RosterSlotsExact`, and `RelationsReleased` (9 mutations).
- Bound: nine target/invite error conditions, two activities (with namesake sub-area split), three roster layouts (`solo`/`party`/`raid`), and two `Relations` owners.

### RosterInspectFsm

- `addon/LycheeGroupForever/Platform/Roster.lua` (party-slot shift handling, `INSPECT_READY(guid)` resolution by current unit, retry clearance on dropped inspect, and anti-starvation candidate selection).
- `SpecMatchesGuid`, `ReadableReadyApplied`, `LateReadyIgnored`, `RetryRemainsPossible`, and `NoRetryStarvation` (5 mutations).
- Bound: two teammate GUIDs across five two-slot roster permutations, cooldown timer, late/unrelated `INSPECT_READY`, and readable/unreadable inspect completions.

## Update the verification

1. Compare changes to the covered functions against the last synchronized state (`2460b2b` + 16-spec formal verification wave). Confirm each modeled phase and transition against the real callback or return path. For an intentional behavior change, update the model and the expected negative controls together with the contract.
2. For a broken rule, follow the `/statechart` path and replay it with the same initial inputs using the corresponding Lua 5.1 test suite under `tests/`. For a changed invariant, make a temporary Lua edit that breaks the promised behavior and replay the path. Revert the edit and rerun `pwsh -NoProfile -File tools/Verify-Formal.ps1` and `pwsh -NoProfile -File tools/Check-Repo.ps1`.
3. Move the sync commit forward only after confirming agreement with source and recording any real counterexample. Use `/maintain-formal-verification-skill` after source changes that were made without rechecking the models.

The verification covers safety at the modeled action boundaries. External engine failures, taint, API or FrameXML contract validation, arbitrary name strings, Notes GUIDs and import/export, indefinite callback progress, timer durations, late native events after the drain deadline, visual layout geometry, and live client performance are outside the model. The Lua fixture replays (`tests/run.lua`), repository fitness checks (`tools/Check-Repo.ps1`), and live client probes (`tools/Verify-Live.ps1`) provide separate evidence.
