---
name: verify-lgf-formal
description: "Model-check LycheeGroupForever's load-on-demand lifecycle, native comment lease, player identity, and search/listing state machines after changes to those Lua paths. Run TLC, replay counterexamples in Lua, and keep the models synchronized with the addon."
---

# Verify LycheeGroupForever state machines

The models in `formal/` describe the Forever 16001 addon. TLC checks every reachable state within the bounds below. Use the paired `.tla` and `.cfg` files to check one subsystem and the runner to verify all five.

## Run

Use PowerShell 7, Java 21 on PATH, and [TLA+ Tools v1.7.4](https://github.com/tlaplus/tlaplus/releases/tag/v1.7.4), which reports TLC 2.19 revision `5a47802`. The verified JAR SHA-256 is `936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88`. The runner accepts `-TlaJar` or `TLA2TOOLS` and falls back to `$env:LOCALAPPDATA\wewe\tools\tla2tools.jar`.

```powershell
pwsh -NoProfile -File tools/Verify-Formal.ps1
```

The runner checks each baseline with one TLC worker and uses temporary configs to check each mutation against its named invariant. A mutation is caught only when TLC returns its invariant-violation exit code and names the expected rule. Exit 0 requires four passing baselines and every mutation caught. Exit 1 covers a baseline violation, a missed mutation, or a verification error. Read each result with `/statechart` to see the explored transitions or the shortest violation path. Reproduce that path with the Lua 5.1 fixtures before treating a model violation as a source bug.

### Verified status

All five baseline specifications pass TLC (`LoaderLifecycle` 144 distinct states, `NativeCommentLease` 78 distinct states, `ForeverIdentity` 2,880 distinct states, `SearchListingFsm` 11,664 distinct states, `P2PApplyFsm` 234,048 distinct states) and all 31/31 negative mutation controls trigger their named safety invariant (`exit 0`).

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

- `addon/LycheeGroupForever_Group/Search.lua` functions `StartFromClick`, `SubmitPendingFromClick`, `SelectCategory`, `EndBrowse`, `ClearInFlight`, `Complete`, `Fail`, `OnSearchFailed`, and `GetRetryDelay`.
- `addon/LycheeGroupForever_UI/Find/Page.lua` `page:Leave` calls `G:Detach` in `addon/LycheeGroupForever_Group/Group.lua`. Leaving the last search view calls `EndBrowse`. `G:SetCategory` and `G:SearchFromClick` route category changes to `SelectCategory`.
- `addon/LycheeGroupForever_Group/Listing.lua` functions `Publish`, `Update`, `RemoveListing`, `Submit`, `Finish`, `OnEntryUpdate`, and `OnCreationFailed`. `addon/LycheeGroupForever_Group/Voice.lua` functions `Prepare` and `Restore` own the CVar change and rollback.
- `SearchQueueBound` checks at most one addon-owned active request and one pending request. `BrowseExitDropsPending` checks empty search slots and an idle phase at the browse boundary. Controls bypass the active-request guard, accumulate pending requests, or omit clearing at exit.
- `BrowseExitClearsBackoff` checks the retry gate and escalation count at the same boundary. `VoiceRolledBackOnRejection` checks the old provider after synchronous rejection. `ListingTimeoutCleared` checks that only a listing waiting for completion owns a timer. Controls omit the reset, restore, or timer cancellation respectively.
- The bound is two categories, three search request identities, two reusable listing request identities, two voice providers, and the five throttling levels. Drain, delay, and timeout are event boundaries. Listing confirmation, failure, and timeout share `Finish`. Synchronous state changes during the native listing call are recorded before `Submit` decides whether to finish or arm the timer. Voice rollback assumes the native API accepts the restore write.

### P2PApplyFsm

- `addon/LycheeGroupForever_Group/Domain/ApplyProtocol.lua` and `addon/LycheeGroupForever_Group/Apply.lua` implement the three-way native beacon (`voiceMode = 2`, `newPlayerFriendly = true`, `generalPlaystyle = 4`) and fire-and-forget three-message P2P protocol (`APPLY`, `CANCEL`, `DECLINED` over `C_ChatInfo.SendAddonMessage("WHISPER")`, with native `PARTY_INVITE_REQUEST` for invite delivery and `isDelisted` / `ERR_CHAT_PLAYER_NOT_FOUND_S` for cleanup).
- `AppSlotBound` checks active applications never exceed `MaxApps`. `LeaderZeroAckOnApply` checks incoming `APPLY` storms produce zero automatic outbound replies from the leader. `LeaderQueueRequiresActiveManagedListing` checks ending a listing or losing leader authority clears pending applicants. `BeaconExactMatch` checks partial beacons cannot enter P2P apply. `DeclineOnlyMatchingLeader` rejects spoofed decline senders. `ApplicantCapBound` enforces bounded leader applicant storage. Controls violate each rule individually.

## Update the verification

1. Compare changes to the covered functions against the sync commit. Confirm each modeled phase and transition against the real callback or return path. For an intentional behavior change, update the model and the expected negative controls together with the contract.
2. For a broken rule, follow the `/statechart` path and replay it with the same initial inputs. Use `tests/test_core_registry.lua` for loader behavior, `tests/test_native_lease.lua` for frame behavior, `tests/test_identity.lua` and `tests/test_notes_domain.lua` for names, and `tests/test_group_domain.lua` for search and listings. For a changed invariant, make a temporary Lua edit that breaks the promised behavior and replay the path. Revert the edit and rerun the formal runner and `pwsh -NoProfile -File tools/Check-Repo.ps1`.
3. Move the sync commit forward only after confirming agreement with source and recording any real counterexample. Use `/maintain-formal-verification-skill` after source changes that were made without rechecking the models.

The verification covers safety at the modeled action boundaries. External engine failures, taint, API or FrameXML contract validation, arbitrary name strings, Notes GUIDs and import/export, indefinite callback progress, timer durations, late native events after the drain deadline, and live performance are outside the model. The Lua fixture replays and the repository checks provide separate evidence.
