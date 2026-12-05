# Guide sandbox

The 6-step interactive guide walks new players through Find, filters, P2P apply, Notes, Create, and Invite inside an isolated mock sandbox without touching live LFG listings, applications, or SavedVariables.

## Sub-features

- `guide-open` launches the welcome card from the header `引导` button or `/lg guide` (`/lgf guide`) outside combat.
- `guide-sandbox-mount` replaces `Host.guideGroup` and `Host.guideNotes` with `Sandbox` providers on `Guide:Start()`, opens Find on category `2`, and keeps `Floating:Update()` functional without touching live applications.
- `guide-step-navigation` moves forward and backward through steps `1..6` using circular `<`/`>` chevron buttons and 6 progress dots while keeping the step card clear of open modals.
- `guide-clean-restore` restores real `Host` providers, clears `UI.activeGuide`, unregisters events, cancels timers, and returns to the pre-guide page on `Guide:Stop()`, `Guide:Finish()`, `Host.frame OnHide`, or `PLAYER_REGEN_DISABLED`.

## How to get to it (user POV)

- Click `引导` in the addon header bar, click `开始引导` in Settings, or enter `/lg guide` or `/lgf guide`.
- Click `开始体验` on the welcome card to mount the sandbox and begin step 1.
- Click the circular `<`/`>` buttons to step through the walkthrough, or click `跳过` / press Escape / close the main window to exit cleanly.

## Driving it with lycheedev live

Preconditions require a solo character outside combat and an open addon window.

- **Lifecycle and isolation proof.** Run `lycheedev live exec --installation 'D:\Game\World of Warcraft\_forever_' --file tests/live/probe_e2e_features.lua --budget 30 --timeout-ms 45000`. The probe clicks `ui.guideButton`, verifies the welcome card opens, calls `guide:Start()`, confirms `ui:GetGroup().isGuideSandbox == true` and `guide.index == 1`, calls `guide:Start()` a second time to verify reentrancy safety, advances to step 2 with `guide:Move(1)`, exits with `guide:Stop()`, confirms real providers and `ui.activeGuide == nil` are restored, and restores the original `guideSeen` setting in cleanup.

## Gotchas

- `Guide:Open()` refuses to start during `InCombatLockdown()` and `PLAYER_REGEN_DISABLED` aborts an active guide immediately.
- `Guide:Start()` marks `guideSeen = true` in SavedVariables; verification probes restore the caller's original `guideSeen` value during cleanup.
- Clicking `开始体验` triggers `A.Floating:Update()` immediately against the sandbox provider, so `Floating.lua` must read sandbox applications without calling native LFG write paths.
