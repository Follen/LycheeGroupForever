---
name: verify-lgf-live
description: Verify the LycheeGroupForever addon in the live WoW Forever 16001 client, including its Find, Create, Notes and Settings journeys, native edit-box lease, and memory, idle and responsive-layout gates. Use for Forever addon behavior or performance changes that require game evidence.
---

# Verify LycheeGroupForever in WoW Forever

## Launch

Run from the repository root on Windows with PowerShell 7, Lua 5.1, and `lycheedev 4.0.4` on `PATH`. The default installation is `D:\Game\World of Warcraft\_forever_`, whose `.flavor.info` identifies it as `wowf` and whose interface is `16001` (`camelot`).

```powershell
pwsh -NoProfile -File tools/Deploy-Forever.ps1
Start-Process -FilePath 'D:\Game\World of Warcraft\_forever_\Wow.exe' -WorkingDirectory 'D:\Game\World of Warcraft\_forever_'
```

Use the launcher’s Forever **Play** button if the login requires launcher authentication. Log in to a solo character, outside combat, with no active group listing. Enable `LycheeGroupForever` and the managed **Lychee Dev** addon for that character. The cold probe uses a managed UI reload followed by a fresh mailbox and the initial world state. A fresh login and a reload are distinct measurements. Keep the stock Group Finder closed with no unsaved draft. The Notes fixtures require both `Verify Alpha` and `Verify Beta` to be absent. The viewport must have enough room to change the Settings window width at 130% font size.

## Doctor

```powershell
lycheedev --version
lycheedev live doctor --installation 'D:\Game\World of Warcraft\_forever_' --probe-processes
lycheedev live status --installation 'D:\Game\World of Warcraft\_forever_'
```

Doctor must report one matching window, no blocking checks, and a ready mailbox. Status must report `product: forever`, release `4.0.4`, `running: false` and `inCombat: false`. If `lycheedev` was upgraded on disk while Forever stayed open, doctor reports `addon_missing_or_outdated` and `manual_reload_required`. Run `lycheedev live doctor --fix --installation 'D:\Game\World of Warcraft\_forever_' --probe-processes` and then trigger one manual `/reload` in the game client before running `Verify-Live.ps1`. A missing window yields `BLOCKED: start_client` in the orchestrator. For a running window with a missing mailbox, ensure Lychee Dev is enabled and the character has entered the world. Follow the doctor’s recovery instruction when present, then check doctor and status again. With a retained ticket, use `live recover` in Cleanup before issuing another command.

## Drive

```powershell
pwsh -NoProfile -File tools/Verify-Live.ps1
```

The runner mirrors all five addon packages, runs doctor, pins the one live PID, checks status and issues one `lycheedev live reload`. It confirms a new runtime before submitting the cold, functional and performance probes serially. A functional failure with a matching receipt and verified cleanup still allows the performance probe to run after a read-only mailbox check. See [the feature map](features/README.md) for coverage and fixture requirements.

On Lychee Dev 4.0.1, the runner sends probes in-process with `--no-daemon` and gives the functional receipt one second to settle before starting the benchmark. It retries the two pre-submission mailbox observation errors only when the reply has no ticket and a fresh read confirms the same idle runtime, owner, fence and next slot. Ticketed operations use the original receipt or the recovery procedure.

When running from an Antigravity shell that cannot observe interactive Windows HWNDs (`lycheedev live doctor` reports no matching window even though Forever is open), delegate **only** the `pwsh -NoProfile -File tools/Verify-Live.ps1` execution to a `codex` (`gpt-6.2-sol`, `reasoningEffort: "low"`, `serviceTier: "ultrafast"`) child via `delegate_task` (`isolation: "shared"`). Explicitly state in the brief that `Verify-Live.ps1`'s standard side effects—mirroring packages into `_forever_\Interface\AddOns`, reloading the game UI, and writing `.audit/verify-lgf-live-*.json`—are permitted while repository source edits remain forbidden.

## Evidence

Read `.audit/verify-lgf-live-<timestamp>.json` and the runner's JSON summary. The artifact records the checkout revision, CLI version, deployed packages, PID, commands, exit codes and Live replies. Inspect the executed probe's receipt for `report.ok`, `report.resourcesReleased`, and matching runtime. A transport success alone does not establish probe success. Successful receipts contain the observed navigation, UI changes, memory samples and timings. Failure receipts retain the probe error and logs emitted before failure. `BLOCKED: start_client` is a clean exit with a retained report. Other blocked or failed phases exit nonzero. The runner rereads the artifact after releasing its lock.

The functional probe drives the registered slash handler and real addon buttons and sliders, including Find category pickers, ActivityPicker title reverse sort, `仅看荔枝队` pill toggle, FilterDrawer 9 class icon toggles, Search Favorites save/flyout/delete, solo right-click invite eligibility (`CanInviteResult`), stable background refresh (`QueueBackgroundRefresh`) and square class border texture (`member-square-border.tga`), `WhisperMonitor` zero-idle and live `WhisperInbox.ParseHints` checks, Create role selector (`roleButtons`, solo `Payload().roles`, right-hand roster self role icon) and native edit-box lease, Notes full-name CRUD, Settings Display/About tabs (`line28`), font scale reflow, native window resize, and the 6-step Guide Sandbox open/step/Create `密语消息` tab switch/stop lifecycle. The Notes query feeds the real edit box and calls the list refresh used by its user-input hook. The resize test applies new frame bounds through the host and observes native reflow. These runs establish handler behavior in the game. Hardware input, pointer hit-testing, server search and whisper delivery need separate interactive proof.

## Performance Gates

| Gate | Evidence |
| --- | --- |
| Natural combined memory at most 20,000,000 bytes | Refresh per-addon memory counters and sum all five packages at cold start, open, category browse, page changes, font reflow, resize, close, and benchmark phases. The probes leave normal GC running. The reported maximum is the highest sampled value. |
| Cold isolation | The Core package and LycheeUI 10002 or later are ready. Group, UI and Guide remain unloaded. Notes may load when it has saved records and an enabled reminder. |
| Closed idle | After more than 450 ms, count visible `OnUpdate` handlers under owned roots and on discovered drivers, timers exposed by their owners, and queued layouts. Each count is zero and the native lease is `idle`. The solo scene rules out roster inspections of party members. |
| Responsive layout with 24 real child regions | Run 300 operations per scenario in a flex column, up to 20 per frame. Cover fixed sizes, changed text, widths of 720 and 960, and steady reflow. `debugprofilestop()` yields raw milliseconds, p95 and max. The regular p95 is at most 0.5 ms, the steady p95 at most 0.1 ms, and every scenario max at most 3 ms. First creation and each 20-operation batch are at most 12 ms. |
| Idle responsive layout | A separate counting pass verifies zero geometry writes and zero text measurements. A width change first confirms that the isolated fixture can observe both counters. |
| Fixed list & All-Dungeons 5× scroll/refresh | Changing one visible key renders exactly that row. One wheel step rebinds rows from the existing ordered array with zero full refreshes, `SetItems` calls or sort comparisons. Five consecutive All-Dungeons 190-row refreshes with full top-to-bottom scrolling report per-round all-5-package memory (`liveListRefresh`) within the natural memory budget and near-zero steady-state delta across rounds 2–5. |

## Cleanup

The functional probe restores font size, verifies the saved window bounds, releases the native widget, removes its two fixture records, and closes its addon window. The benchmark releases its isolated list and layout contexts. Probe timers are cancelled by Live cleanup. A fixture name collision stops before any fixture is edited. Leave the evidence under `.audit/`.

For a retained ticket, inspect the same transaction with `lycheedev live recover --installation 'D:\Game\World of Warcraft\_forever_' --ticket $ticket`. Preserve its report and follow the returned recovery instruction. A failed cleanup may require checking the fixture records and font setting in game. Exit a client started for verification through the game's Quit command when finished. Leave a preexisting client open.

## Helpers

- `pwsh -NoProfile -File tools/Deploy-Forever.ps1` checks the frozen `LycheeUI/.lock` manifest and hashes, then mirrors the five named folders. It targets only those folders under `Interface\AddOns`.
- `pwsh -NoProfile -File tools/Verify-Live.ps1` deploys, reloads, runs and captures evidence. Both scripts accept `-Installation` with another `_forever_` location.
- `lycheedev live reload --installation 'D:\Game\World of Warcraft\_forever_' --timeout-ms 30000` starts a fresh UI runtime in the confirmed single window.
- `lycheedev live exec --installation 'D:\Game\World of Warcraft\_forever_' --file tests/live/probe_cold_login.lua --budget 30 --timeout-ms 45000` runs the first probe after reload. Use the same command with `tests/live/probe_e2e_features.lua` and then `tests/live/probe_perf_gates.lua` for the remaining phases.
- `pwsh -NoProfile -File tools/Check-Repo.ps1` runs repository fitness, offline tests and per-package Forever source validation. `Get-ChildItem tests/live/*.lua | ForEach-Object { luac -p $_.FullName; if ($LASTEXITCODE) { throw $_.Name } }` checks the probe chunks with Lua 5.1.

## Single-Instance Isolation

**Reserve the shared `_forever_` window for the full run.** Use one logged-in window and one driver. The runner holds an installation-specific lock against another runner, and the toolkit serializes its individual commands. Keep hands off the game and avoid other automation until the JSON summary is written. The shared client retains its existing account and character SavedVariables.

Use `/maintain-verification-skill` when entry points, fixture requirements or thresholds change.
