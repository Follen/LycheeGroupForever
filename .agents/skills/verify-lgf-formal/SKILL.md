---
name: verify-lgf-formal
description: "Model-check LycheeGroupForever's load-on-demand lifecycle, native comment lease, player identity, search/listing, P2P apply, results object-pooling, guide sandbox, recruit whisper monitor, stable results / delisted placeholder, and Create solo/group role sync state machines after changes to those Lua paths. Run TLC, replay counterexamples in Lua, and keep the models synchronized with the addon."
---

# Verify LycheeGroupForever state machines

The models in `formal/` describe the Forever 16001 addon. TLC checks every reachable state within the bounds below. Use the paired `.tla` and `.cfg` files to check one subsystem and the runner to verify all ten.

## Run

Use PowerShell 7, Java 21 on PATH, and [TLA+ Tools v1.7.4](https://github.com/tlaplus/tlaplus/releases/tag/v1.7.4), which reports TLC 2.19 revision `5a47802`. The verified JAR SHA-256 is `936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88`. The runner accepts `-TlaJar` or `TLA2TOOLS` and falls back to `$env:LOCALAPPDATA\wewe\tools\tla2tools.jar`.

```powershell
pwsh -NoProfile -File tools/Verify-Formal.ps1
```

The runner checks each baseline with one TLC worker and uses temporary configs to check each mutation against its named invariant. A mutation is caught only when TLC returns its invariant-violation exit code and names the expected rule. Exit 0 requires all ten baselines passing and every mutation caught. Exit 1 covers any active baseline finding, a missed mutation, or a verification error. Read each result with `/statechart` to see the explored transitions or the shortest violation path. Reproduce that path with the Lua 5.1 fixtures before treating a model violation as a source bug.

### Verified status

All **ten** baseline specifications pass TLC (`LoaderLifecycle` 144 distinct states, `NativeCommentLease` 78 distinct states, `ForeverIdentity` 2,880 distinct states, `SearchListingFsm` 12,528 distinct states, `P2PApplyFsm` 234,048 distinct states, `ResultsPoolFsm` 46,721 distinct states, `GuideSandboxFsm` 93 distinct states, `WhisperMonitorFsm` 57,600 distinct states, `StableResultsFsm` 8,536 distinct states, `CreateRoleSyncFsm` 632 distinct states) and all **85/85** negative mutation controls trigger their named safety invariant (`exit 0`, `baseline findings=0, unexpected results=0`).

The initial `GuideSandboxFsm` check against `addon/LycheeGroupForever_Guide/Guide.lua` surfaced a real reentrancy bug in `Guide:Start()` (`Guide.lua:291`): `Start()` only checked `if not self.active then return end`, so a second `Start()` call while `self.sandbox` was already active overwrote `self.returnPage` and `self.savedWindowW/H` and replaced `self.sandbox`. Fixed by guarding `if not self.active or self.sandbox or self.index then return end`, verified with a Lua 5.1 regression test in `tests/test_guide_sandbox.lua`, and guarded by the `skip-start-reentry-guard` mutation.

The initial `ResultsPoolFsm` check against `b9fc5de` surfaced two real bugs in `addon/LycheeGroupForever_Group/Results.lua` (both reproduced in Lua 5.1):
1. **`CountsPoolNoLeak`** (`Results.lua:256-265,343`): When a role filter populated `row.memberCounts` on a 5-man row (`rosterCounts == nil`), a subsequent full `Flush()` hitting `canReuseRoster == true` skipped recycling `row.memberCounts` before clearing it to `nil`. Fixed by pushing `prevMemberCounts` to `countsPool` when `prevMemberCounts ~= existing.rosterCounts`, verified with a Lua 5.1 regression test in `tests/test_perf_invariants.lua`, and guarded by the `leak-counts-on-reuse` mutation.
2. **`LeaderIndexExact`** (`Results.lua:632-645`): On a single-row `QueueUpdate(id) -> Flush()` leader transfer, `Capture(id, prev, true)` mutated `prev.leaderKey` in place (`prev == row`) before `Flush` compared `prev.leaderKey ~= row.leaderKey`. Fixed by saving `prevLeaderKey` before `Capture`, verified in `tests/test_perf_invariants.lua`, and guarded by the `skip-prev-leader-capture` mutation.

Maintenance audit after `f9d1ecc` verified all covered files: `LoaderLifecycle`, `ForeverIdentity` (fast-path `CanonicalKey` cache with regional/separator invalidation), `SearchListingFsm`, `P2PApplyFsm` (`Decode` scratch table reuse), and `NativeCommentLease` (`a1482ed` `HideArt` records `stockBorder`, `NineSlice`, `CharCount`, and `comment:GetRegions()` into `lease.art` and restores each region on release) all remain **in sync** with zero model drift and zero invariant violations.

The initial check against `79a03e0` surfaced a real bug where `Search.lua:EndBrowse` left `retryAt` and `failures` set after leaving Browse or switching categories; `3ee7ad1` fixed `EndBrowse` to reset both fields, added a Lua 5.1 regression test in `tests/test_group_domain.lua`, and set `ResetBrowseBackoff = TRUE` in `formal/SearchListingFsm.cfg`. The `keep-backoff-on-exit` mutation continues to catch any regression of that reset.

## Covered paths and properties

### LoaderLifecycle

- `addon/LycheeGroupForever/Core/Loader.lua` functions `RegisterManifest`, `EnsureModule`, `LoadAddon`, `MarkReady`, `Ready`, `Fail`, and `OnModuleReady`. `addon/LycheeGroupForever/Core/Events.lua` functions `On`, `Emit`, and `OffOwner` implement waiter ownership and delivery.
- `addon/LycheeGroupForever/Entrypoints.lua` functions `Initialize`, `RegisterWake`, `Terminal`, `WakeModules`, and `PruneWake` govern wake subscriptions.
- `NoDuplicateLoad` checks that a reentrant ensure cannot enter the load path again. `NoStrandedWaiters` checks delivery on ready and removal on either terminal outcome. Controls bypass the loading guard or remove emission or owner cleanup.
- `WakePrunedAfterDispatch` checks that a wake dispatch prunes terminal descriptors while preserving the independent active-listing frame subscription. Controls omit pruning or incorrectly unregister that event.
- The bound is one manifest at a time, chosen from group and notes, two waiters, and the corresponding registered wake events. Synchronous load callbacks may reenter before the outer return. An already-loading native response with no callback returns the manifest to unloaded in the same step. A module loaded directly can leave wake descriptors registered until a matching wake dispatch, as confirmed with the Lua fixture.

### NativeCommentLease

- `addon/LycheeGroupForever_UI/Native.lua` functions `AcquireComment`, `Configure`, `SyncFont`, `BindScripts`, `IsAuthenticated`, `ShowAuthenticatorPopup`, `ReleaseComment`, `GetLeaseState`, `WatchParent`, `WatchWindow`, `WatchShell`, `SaveRegion`, `RestoreRegion`, and `Restore`.
- `addon/LycheeGroupForever_UI/Host.lua` `UI:FinishHide` and `addon/LycheeGroupForever_UI/Create/Page.lua` `page:Leave` are release callers.
- `ReleasedResources` checks stock parents, geometry, appearance, scripts, enabled state, and focus after release. Controls omit parent, anchor, font, script, appearance, or focus restoration. `ReleaseIsIdempotent` catches a second release that modifies the restored focus.
- `UnauthenticatedClickOpensPopup` checks a live authentication denial on a left click. `LeasedParentOwned` checks that an external `SetParent` ends the lease synchronously. Controls omit the popup or bypass parent watching.
- The bound is one stock comment/edit-box pair, one shell, both authentication outcomes, and stock enabled/focus combinations. The protected native hooks remain installed by design and check the current lease. The model represents the temporary scripts as resources restored on release.

### ForeverIdentity

- `addon/LycheeGroupForever/Platform/Identity.lua` functions `GetSurnameSeparator`, `WhisperSeparator`, `IsRegionalUniqueNames`, `SplitParts`, `FromUnit`, `CanonicalKey`, and `IsPlayerMe`.
- `addon/LycheeGroupForever_Notes/Domain/Store.lua` functions `Normalize`, `Index`, `Unindex`, `Save`, `Find`, and `Remove`.
- `DistinctSurnameKeys` checks that players with the same first name and distinct surnames have distinct canonical and Notes index keys. `IncompleteDoesNotAlias` checks that a single token cannot find or overwrite a full-name record. Controls drop the surname or infer one for incomplete input.
- `ExactSelf` checks the exact first name and surname, with the native `NameUtil` result respected when present. `SeparatorAliases` checks equivalent complete inputs and the regional-only hyphen rule. Controls compare first name alone or reject the regional hyphen.
- The bound is three first-name spellings, four surname spellings, both regional modes, six input forms, and three native `NameUtil` outcomes for a fully named local player. Case variants share a Notes lookup key by design. Records represent valid writes with distinguishable single-token and full-name provenance.

### SearchListingFsm

- `addon/LycheeGroupForever_Group/Search.lua` functions `StartFromClick`, `SubmitPendingFromClick`, `SelectCategory`, `EndBrowse`, `SuspendBrowse`, `WatchesNativeSearch`, `ClearInFlight`, `Complete`, `Fail`, `OnSearchFailed`, and `GetRetryDelay`; `addon/LycheeGroupForever_Group/Results.lua` `Suspend`, `Resume`, `Flush`, and `Reset`; `addon/LycheeGroupForever_Group/Game.lua` `RefreshSubscriptions` and `work.groupRestriction`.
- `addon/LycheeGroupForever_UI/Find/Page.lua` `page:Leave` calls `G:Detach` in `addon/LycheeGroupForever_Group/Group.lua`. Leaving the last search view calls `SuspendBrowse`, which retains completed `"done"` state while marking `Results` stale, clearing pending flush queues, and unregistering all search/result events; re-attaching calls `Results:Resume()` to flush any deferred or missed updates from the native cache on the next frame. Non-`"done"` exits and category switches (`SelectCategory`) call `EndBrowse`.
- `addon/LycheeGroupForever_Group/Listing.lua` functions `Publish`, `Update`, `RemoveListing`, `Submit`, `Finish`, `OnEntryUpdate`, and `OnCreationFailed`. `addon/LycheeGroupForever_Group/Voice.lua` functions `Prepare` and `Restore` own the CVar change and rollback.
- `SearchQueueBound` checks at most one addon-owned active request and one pending request. `BrowseExitDropsPending` checks empty in-flight, pending, and flush-pending search slots at the browse boundary. `DetachedSearchIdle` checks that detaching the search view leaves `watchingResults` and `flushPending` false and `inFlight`/`pending` empty. `RetainedResultsMatchDone` checks that retained results only exist in `"done"` for a valid category (always cleared on category switch). `DoneAttachedHasResultsOrFlush` checks that an attached `"done"` search always either holds flushed results or has a resume flush scheduled (eliminating the 200ms debounce-window drop). Controls bypass the active-request guard, accumulate pending requests, omit exit clearing, keep watching results while detached, keep results across a category switch, or omit `Resume()` after suspending.
- `BrowseExitClearsBackoff` checks the retry gate and escalation count at the same boundary. `VoiceRolledBackOnRejection` checks the old provider after synchronous rejection. `ListingTimeoutCleared` checks that only a listing waiting for completion owns a timer. Controls omit the reset, restore, or timer cancellation respectively.
- The bound is two categories, three search request identities, two reusable listing request identities, two voice providers, and the five throttling levels. Drain, delay, and timeout are event boundaries. Listing confirmation, failure, and timeout share `Finish`. Synchronous state changes during the native listing call are recorded before `Submit` decides whether to finish or arm the timer. Voice rollback assumes the native API accepts the restore write.

### P2PApplyFsm

- `addon/LycheeGroupForever_Group/Domain/ApplyProtocol.lua` and `addon/LycheeGroupForever_Group/Apply.lua` implement the three-way native beacon (`voiceMode = 2`, `newPlayerFriendly = true`, `generalPlaystyle = 4`) and fire-and-forget three-message P2P protocol (`APPLY`, `CANCEL`, `DECLINED` over `C_ChatInfo.SendAddonMessage("WHISPER")`, with native `PARTY_INVITE_REQUEST` for invite delivery and `isDelisted` / `ERR_CHAT_PLAYER_NOT_FOUND_S` for cleanup).
- `AppSlotBound` checks active applications never exceed `MaxApps`. `LeaderZeroAckOnApply` checks incoming `APPLY` storms produce zero automatic outbound replies from the leader. `LeaderQueueRequiresActiveManagedListing` checks ending a listing or losing leader authority clears pending applicants. `BeaconExactMatch` checks partial beacons cannot enter P2P apply. `DeclineOnlyMatchingLeader` rejects spoofed decline senders. `ApplicantCapBound` enforces bounded leader applicant storage. Controls violate each rule individually.

### ResultsPoolFsm

- `addon/LycheeGroupForever_Group/Results.lua` functions `Pop`, `Push`, `RecycleMembers`, `RecycleRow`, `ReleaseLeaderIDs`, `ReadCounts`, `CaptureCompactRoster`, `Capture`, `TrackLeader`, `RemoveRecord`, `DecorateRow`, `Reset`, and `Flush` (both full refresh and pending single-row update paths).
- `NoDoubleFree` checks no pooled row, member, counts, or leader-set table is pushed twice (guards `row.memberCounts ~= row.rosterCounts` aliasing). `NoAliasedOwnership` checks no table is simultaneously live and pooled or owned by two live listings. `PoolCapsBounded` checks each free pool respects its cap. `CountsPoolNoLeak` checks every discarded `memberCounts` table is returned to `countsPool`. `LeaderIndexExact` checks `leaderIDs` exactly mirrors live `records` and recycles empty sets. `NoStaleRosterReuse` checks `canReuseRoster` never reuses roster data across party, leader, mode, or `forceRoster` transitions.
- The bound is two listing IDs, two leaders, two party GUIDs, compact (5-man) and raid (>5) modes, two table tokens per pool, and pool caps `MaxRowPool = 1`, `MaxMemberPool = 1`, `MaxSetPool = 1`, `MaxCountsPool = 2` (so both cap eviction and double-free aliasing are reachable). Individual multi-member array shrinkage beyond one slot, string formatting, and Lua GC timing are outside the model and verified by `tests/test_perf_invariants.lua` and live probes.

### GuideSandboxFsm

- `addon/LycheeGroupForever_Guide/Guide.lua` functions `Open`, `Start`, `Move`, `OnSandboxAction`, `RestoreSandbox`, `Finish`, `Stop`, and `BindHost`; `addon/LycheeGroupForever_Guide/Sandbox.lua` mock `group` and `notes` providers; `addon/LycheeGroupForever_UI/Host.lua` `SetGuideProviders`, `GetGroup`, and `GetNotes`.
- `NoSandboxLeakToLive` checks that sandbox actions never mutate real LFG listings, applications, notes, or SavedVariables while `hostProviders` is swapped to the sandbox.
- `InactiveCleanResources` checks that leaving the guide clears `sandboxActive`, `hostProviders`, `activeGuideBound`, `eventsRegistered`, `timersArmed`, `viewMode`, and `step`.
- `ProvidersMatchSandbox` checks that `Host.guideGroup` and `Host.guideNotes` remain swapped if and only if `Guide.sandbox` is active, including across `Finish()` to the completion card.
- `NoDoubleStartCorruption` checks that a reentrant `Guide:Start()` while a sandbox is active cannot overwrite `returnPage` or replace the active sandbox.
- `CombatTerminatesGuide` checks that entering combat (`PLAYER_REGEN_DISABLED`) terminates an active guide session and restores real providers.
- `ClosedHostTerminatesSandbox` checks that hiding `Host.frame` (`OnHide` hook) terminates the active sandbox synchronously so the next normal `/lg` open starts on live providers.
- The bound is one guide controller, one host window, three pages (`find`, `create`, `notes`), six ordered guide steps (`1..6`), combat toggle, and a single timer-armed flag. Visual spotlight geometry, tooltip avoidance, and animation timing are outside the model and verified by `tests/test_guide_sandbox.lua` and `tests/live/probe_e2e_features.lua`.

### WhisperMonitorFsm

- `addon/LycheeGroupForever_Group/Domain/WhisperInbox.lua` functions `NewState`, `SetListingState`, `ReceiveIncoming`, `RecordOutgoing`, `MarkRead`, `MarkAllRead`, `MarkInvited`, `SyncRoster`, `RemoveSender`, `Clear`, `GetEntries`, and `GetCounts`; `addon/LycheeGroupForever_Group/WhisperMonitor.lua` functions `IsActive`, `SyncListing`, `OnWhisperIncoming`, `OnWhisperOutgoing`, `OnRosterChanged`, `InviteSender`, `ReplySender`, `DismissSender`, and `Clear`; `addon/LycheeGroupForever_Group/Game.lua` `RefreshSubscriptions` and `CheckListingAuthority`; `addon/LycheeGroupForever_UI/Create/Whispers.lua` inline reply attachment (`OpenReply`, `CloseReply`, `Send`).
- `WhisperEventsRequireActiveManagedListing` checks that `CHAT_MSG_WHISPER` and `CHAT_MSG_WHISPER_INFORM` are subscribed if and only if the listing is active and manageable (`listingActive /\ canManage`). Control: `keep-whisper-events-when-inactive`.
- `AuthorityWatchedWhenUnmanagedActive` checks that an active listing without leader authority still watches `PARTY_LEADER_CHANGED` / `GROUP_ROSTER_UPDATE` so gaining leader mid-listing wakes the monitor. Control: `omit-authority-watch`.
- `InactiveListingClearsInbox` checks that delisting or losing leader authority empties `byKey`/`order`, resets `unreadCount` to `0`, and closes `replyKey`. Control: `keep-inbox-on-delist`.
- `UnreadCountExact` checks that incremental `unreadCount` always equals the exact count of `"unread"` conversations across arrivals, replies, reads, invites, roster joins, dismissals, and FIFO evictions. Control: `skip-unread-decrement-on-evict`.
- `OrderAndCapsValid` checks `Len(order) <= MaxSenders`, per-sender message count `<= MaxMessages`, exact bijection between `order` and active `byKey` entries with no duplicates, and `replyKey` validity. Control: `skip-sender-cap`.
- `JoinedAndInvitedMonotonic` checks that once a sender reaches `"invited"` or `"joined"`, subsequent incoming whispers never regress their status back to `"unread"`. Control: `reunread-invited-on-incoming`.
- `ExcludedSendersNeverCaptured` checks that outgoing whispers to unrelated targets never create new inbox entries and existing P2P applicants never duplicate into the whisper inbox. Controls: `create-thread-on-outgoing` and `accept-applicant-whisper`.
- The bound is three senders (`S1..S3`), `MaxSenders = 2`, `MaxMessages = 2`, chat lockdown toggle, roster/applicant membership toggles, and inline reply open/send/close. Text parsing heuristics, UTF-8 byte truncation, and tooltip layout are outside the model and verified by `tests/test_whisper_inbox.lua` and `tests/test_ui_state_ux.lua`.

### StableResultsFsm

- `addon/LycheeGroupForever_Group/Results.lua` snapshots the pending IDs, `readMode`, and `viewMode` in `Flush`. `SyncResults` reads native data first. `PublishStableUpdates` preserves existing positions. Explicit search, resume, filter changes, and blocking use `Rebuild` after purging delisted records. A background refresh also rebuilds an empty view.
- `Game.lua` and `Group.lua` route social, note, and player changes to `QueueDecorations`. `LiveDecorationRefresh` changes the filter outcome for a cached row or leaves all outcomes unchanged. `CombinedBackgroundDecoration` and `CombinedBackgroundRebuild` cover a native refresh queued alongside a view change.
- `StableOrderOnLiveUpdates` checks that the previous sequence remains an exact prefix. Controls include `remove-delisted-on-pending`, `reorder-on-pending-update`, `full-refresh-on-background-event`, `rebuild-on-social-event`, `remove-mismatch-on-role-update`, and `prepend-append-row`.
- `OnlyEligibleAppends` and `EligibleRowsVisible` require appending every newly eligible cached row and exclude blocked or delisted rows. Controls include `append-blocked-row`, `append-delisted-row`, and `omit-eligible-row`. `NoOrphanOrDuplicateVisible` detects `duplicate-append-row` and `leave-orphan-delisted-on-redraw`.
- `MismatchExact` checks the mismatch flag for visible live rows. `VisibleMatchesDimmedState` checks the separate delisted state. Controls include `skip-mismatch-update` and `skip-dim-reset-on-refresh`.
- `CombinedReadsNativeResults` compares the synchronized cache with native results, excluding retained placeholders. Controls include `drop-bg-read-on-combined-flush` and `drop-bg-read-on-rebuild`.
- `DelistedReleasesPartyFacts`, `DelistedMonotonicUntilRefresh`, and `NoDelistedInteraction` check resource release, placeholder retention, and interaction guards. Controls include `leak-party-facts-on-delist`, `resurrect-delisted-row`, and `allow-click-delisted-row`.
- The model bounds the cache to three listings. It covers native presence, eligibility changes, and a blocked leader. `tests/test_group_domain.lua` checks concrete event routing, read counts, and debounce timing. `tests/test_find_title.lua` checks row alpha, actions, and tooltip continuity in `Find/Page.lua` and `Tooltip.lua`.

### CreateRoleSyncFsm

- `addon/LycheeGroupForever/Platform/Compat.lua` (`SetPlayerRole`), `addon/LycheeGroupForever/Platform/Roster.lua` (`PLAYER_ROLES_ASSIGNED` event registration & refresh), `addon/LycheeGroupForever_UI/Components.lua` (`ResolveSoloRoles`, `SaveSoloRoles`), and `addon/LycheeGroupForever_UI/Create/Page.lua` (`GetSoloRole`, `GetSelfGroupRole`, `SyncRoles`, `ToggleRole`, `SyncRoster`, `Payload`).
- `SoloExactlyOne` checks that while solo, exactly one class-available role remains selected and displayed on the Create page and right-hand roster self row (neither empty nor multi-select). Controls: `allow-empty-solo-role` and `allow-multi-solo-role`.
- `RolesWithinClass` checks that UI displayed and toggled roles never include roles outside `UnitGetAvailableRoles("player")`. Control: `allow-unavailable-class-role`.
- `GroupFollowsAssignedRole` checks that while grouped, `Roster` and Create UI strictly track `UnitGroupRolesAssigned("player")` across `PLAYER_ROLES_ASSIGNED` updates. Control: `omit-player-roles-assigned-event`.
- `SoloMatchesNativeWhenPresent` checks that while solo, any non-empty `C_LFGListRoles.GetRoles()` state is reflected synchronously on `LFG_LIST_ROLE_UPDATE`. Control: `ignore-native-solo-update`.
- `PublishContractExact` checks that solo `Payload()` carries resolved non-empty roles to `C_LFGListRoles.SetRoles`, while grouped `Payload()` omits `roles` so native solo preferences are never mutated while in a party. Controls: `omit-payload-roles` and `publish-solo-roles-when-grouped`.
- `NoCombatGroupRoleWrite` checks that `Compat.SetPlayerRole` refuses `UnitSetRole` calls during `InCombatLockdown()`. Control: `allow-combat-set-role`.
- The bound covers three class availability shapes (pure DPS `{"D"}`, 2-role hybrid `{"T","D"}`, 3-role hybrid `{"T","H","D"}`), solo/group transitions, external native role updates, combat lockdown toggles, and listing publication. Icon texture coordinates and button layout geometry are verified separately by `tests/test_ui_state_ux.lua` and `tests/live/probe_e2e_features.lua`.

## Update the verification

1. Compare changes to the covered functions against the sync commit (last synchronized at `5501311` + `1.0.7` CreateRoleSyncFsm wave). Confirm each modeled phase and transition against the real callback or return path. For an intentional behavior change, update the model and the expected negative controls together with the contract.
2. For a broken rule, follow the `/statechart` path and replay it with the same initial inputs. Use `tests/test_core_registry.lua` for loader and binding behavior, `tests/test_native_lease.lua` for frame behavior, `tests/test_identity.lua` and `tests/test_notes_domain.lua` for names, `tests/test_group_domain.lua` for search and listings, `tests/test_whisper_inbox.lua` for recruit whisper inbox lifecycle and event gating, `tests/test_perf_invariants.lua` for results pooling and hot-path allocation bounds, and `tests/test_guide_sandbox.lua` for guide sandbox isolation and reentrancy. For a changed invariant, make a temporary Lua edit that breaks the promised behavior and replay the path. Revert the edit and rerun the formal runner and `pwsh -NoProfile -File tools/Check-Repo.ps1`.
3. Move the sync commit forward only after confirming agreement with source and recording any real counterexample. Use `/maintain-formal-verification-skill` after source changes that were made without rechecking the models.

The verification covers safety at the modeled action boundaries. External engine failures, taint, API or FrameXML contract validation, arbitrary name strings, Notes GUIDs and import/export, indefinite callback progress, timer durations, late native events after the drain deadline, and live performance are outside the model. The Lua fixture replays and the repository checks provide separate evidence.
