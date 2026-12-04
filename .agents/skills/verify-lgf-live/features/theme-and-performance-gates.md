# Theme, scaling and performance

Players can view available themes, resize their game window panel and scale addon text. Opening, reflowing and closing these controls must stay within the live performance budgets.

## Sub-features

- `appearance-themes` lists `lycheegroupforever.default` and `lycheegroupforever.frosted`; Settings also splits `关于` (`荔枝组队`) and `鸣谢` (64px rounded portraits).
- `appearance-font` reflows visible text at 70%, 100% and 130%, then restores the original preference.
- `appearance-resize` reflows Settings when the window bounds change (min `860×560`).
- `performance-idle` verifies deferred loading, natural memory, and closed idle state.
- `performance-layout` checks 24-child responsive timing, fixed-height list update costs, `dense200` churn, and 5× All-Dungeons 190-row scroll-to-bottom + refresh memory (`liveListRefresh`).

## How to get to it (user POV)

- Choose Settings in the header or enter `/lgf settings`. Open Appearance and Scale, then open the Theme menu or move the Font size slider.
- Drag the bottom-right resize grip to change the panel size. Close the addon with its close button or Escape.

## Driving it with lycheedev live

Preconditions require a freshly reloaded runtime, a character outside combat and space for a resize at 130% font size.

- **Cold check.** Run `lycheedev live exec --installation 'D:\Game\World of Warcraft\_forever_' --file tests/live/probe_cold_login.lua --budget 30 --timeout-ms 45000`. The report captures package loads and initial memory.
- **Appearance and close.** Run `lycheedev live exec --installation 'D:\Game\World of Warcraft\_forever_' --file tests/live/probe_e2e_features.lua --budget 30 --timeout-ms 45000`. Check `themeIds`, `fontSizes`, `resize`, `memory` and `idle` in the receipt. The closed sample records zero updates, timers and layout queues with the lease idle.
- **Benchmark.** Run `lycheedev live exec --installation 'D:\Game\World of Warcraft\_forever_' --file tests/live/probe_perf_gates.lua --budget 30 --timeout-ms 45000` after the functional probe. Inspect `scenes`, `firstCreateMs`, `fixedList` and `memory` against the thresholds in [the skill](../SKILL.md).

## Gotchas

- Theme activation takes effect after reload. The probe opens the theme menu and reads its choices without changing the selected theme.
- Applying frame bounds verifies reflow. Verifying cursor movement, hit targets and a persisted drag requires a separate interactive drag.
- Use uncontended foreground frames and natural GC. Evidence covers the sampled journey and this client's timing conditions.
