# Find activities, P2P apply, and whisper

Find lets players choose activities by category, filter and sort listings, apply directly to Lychee premades with saved roles/notes, or open a whisper addressed to any listing leader.

## Sub-features

- `find-open` opens Find on a solo character with no listing.
- `find-categories` opens and dismisses the flat activity picker for categories `2`, `114`, `116`, `118` and `120` (with `120` Custom auto-searching directly), keeps the primary `搜索` button enabled with empty selection to search all activities, sorts dungeons by player level relevance, and remembers reverse order per category (`地下城 ∨` / `∧`) across reopens.
- `find-favorites` saves and removes search filters via the star button next to the activity title or per-row star inside the picker, and lists saved searches in the left-rail `★ 收藏` flyout.
- `find-search` submits an activity search, retains completed search results across tab switches and window close while keeping closed-idle events/timers at zero (switching category resets results), keeps visible row order frozen across live background `LFG_LIST_SEARCH_RESULT_UPDATED` / `LFG_LIST_UPDATE_SEARCH_RESULTS` events (delisted rows dim in-place as non-clickable `已下架` placeholders until explicit refresh, filter, sort, or category change), renders full default group titles via `Presentation.GroupTitle`, supports `副本名` / `队长` search mode switching, exposes the `仅看荔枝队` pill with `ShowHintTooltip` next to the result counter, plus Forever-native filters (ESC commits focused numeric fields; `重置` preserves column sort order; 9 `42×42` `classicon_*.blp` class icon buttons using `member-square-border.tga` overlay rings, arranged 9-across on wide drawers or 5+4 on narrow drawers) and clickable header sorting.
- `find-apply-roles` exposes `申请职责` + `自动申请` + `自动进组` in the application bar, gates selectable roles via `UnitGetAvailableRoles("player")`, and supports 1-click auto-apply on double-click for Lychee premades.
- `find-raid-toggle` toggles raid rows between `[T][H][D]` role counts and `N / Max` total member count on click.
- `find-whisper` opens chat addressed to the leader of a valid result; right-clicking an eligible solo player (`numMembers == 1`, not self, not delisted, not sandbox) also exposes `邀请入队` (`CanInviteResult` / `InviteResult`) gated on `not IsInGroup() or UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")`.

## How to get to it (user POV)

- Enter `/lgf`, `/lg` or `/lycheelfg` when the window is closed. The default page follows whether you have a listing. The default toggle binding is `;` when available. The floating, RurutiaSuite top-bar (anchored left of Polaris), and minimap buttons also open the addon when enabled.
- Enter `/lgf find` or `/lgf search`, or choose Find in the header.
- Choose a category in the left rail and pick activities. Click `自动申请` text or its role icons to configure default roles and note; double-click a Lychee premade to apply (or whisper for non-Lychee listings), or right-click for the context menu.

## Driving it with lycheedev live

Preconditions require a cold-login receipt and a solo character without an active listing.

- **Open, browse, reverse sort, favorites, and protocol checks.** Run `lycheedev live exec --installation 'D:\Game\World of Warcraft\_forever_' --file tests/live/probe_e2e_features.lua --budget 30 --timeout-ms 45000`. The probe drives `/lgf`, intersects `{2, 114, 116, 118, 120}` with `C_LFGList.GetAvailableCategories()`, requires at least 4 available categories, opens and dismisses every available picker, clicks `picker.titleBtn` twice on category `2` to prove reverse-sort toggles and restores row order, toggles `find.lycheeToggle`, saves and removes a favorite via `find.favButton` and opens/dismisses the `find.favNav` flyout, validates Forever beacon/P2P burst cap (60) and art lookups, and records `categoryIds`, `unavailableCategoryIds`, `pickerReverseSort`, and `favoritesAndPill` in the receipt.
- **All-Dungeons 5× scroll + refresh stress.** `tests/live/probe_perf_gates.lua` opens Find on category `2` (All Dungeons, 190 rows), executes 5 consecutive rounds of full refresh (`QueueFull` + `Flush`) followed by scrolling from top to bottom (`SetPixelOffset` step-by-step), and records all-5-package memory per round plus `steadyDeltaBytes`.
- **Check search and whisper interactively.** Use an eligible character and a cooperating listing leader. Select an activity, check the search outcome, and open the result's whisper action. Verify that the chat input shows the expected recipient. Avoid sending a message while checking the recipient.

## Gotchas

- The scripted E2E journey exercises the category picker without submitting a live server search. A valid listing and live server access are preconditions for interactive whisper and server-search coverage.
- Forever advertises categories based on character eligibility (for example, sub-raid characters do not receive category `114` Raids from `C_LFGList.GetAvailableCategories()`). To verify `114` Raids specifically, run on a raid-eligible character. Any advertised category missing from Find fails the gate.
- A listing without a public leader name or party identity can disable the whisper action. Chat restrictions can also affect it.
- Production navigation can default to Create when a listing is active. Use `/lgf find` to reach Find in that scene.
