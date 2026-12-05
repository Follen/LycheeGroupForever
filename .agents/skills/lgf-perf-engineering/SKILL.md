---
name: lgf-perf-engineering
description: Hot-path zero-allocation patterns, object-pooling invariants, upstream LycheeUI audit procedure, and multi-layer verification matrix for LycheeGroupForever performance work. Use when optimizing memory or CPU, editing Results/FilterSort/Group/Find/Members/Components, or investigating scroll/refresh leaks.
---

# LycheeGroupForever Performance Engineering & Verification

This skill encodes the performance patterns, measured baselines, and automated verification checks established in `60ba102` (addon memory compression) and upstream `LycheeUI` `6eacef0` / `f77b5b7` (layout & icon hot-path fixes).

## Verified Baseline (Live WoW Forever 16001, `b9fc5de`)

| Metric | Before (`9e2ed4a`) | After (`b9fc5de`) | Gate |
| --- | --- | --- | --- |
| Open `Find` All Dungeons (190 rows, 5× scroll-to-bottom + refresh) `Core + Group` | **47.95 MB** (`25.03 + 22.92`) | **6.06 MB** (`3.14 + 2.92`, **-87.4%**) | Total 5-pkg `<= 20 MB` |
| Steady-state delta across rounds 2–5 (`Core` / `UI` / `Notes`) | Unbounded growth | **+0 B / +0 B / +0 B** | Near-zero steady delta |
| Cold login memory (LoD isolated) | 2.40 MB | **1.89 MB** | LoD isolated |
| Responsive layout `text` CPU p95 | 0.606 ms (FAIL) | **0.418 ms** (PASS) | `<= 0.5 ms` |
| Responsive layout `steady_reflow` p95 | — | **0.077 ms** (0 writes, 0 measures) | `<= 0.1 ms` |

## Seven Hot-Path Patterns (Do / Don't)

1. **In-place pooling for `Results` rows, members, counts, and leader sets** (`addon/LycheeGroupForever_Group/Results.lua`): Reuse existing row tables (`Capture(id, existing)`), pool recycled rows/members/counts/sets with bounded caps (`MAX_*_POOL`), and reuse `viewCache` via `GetResultsView()` instead of shallow-copying via `GetSnapshot()` / `GetResults()`.
2. **Static comparators & buffer reuse in `FilterSort`** (`addon/LycheeGroupForever_Group/Domain/FilterSort.lua`): Pass reusable `out` buffer to `F.Select(rows, filters, player, out)`. Never allocate closures inside `table.sort` or per-row fallback tables (`or {}`) inside `Matches*`.
3. **Zero-copy read-only `Catalog` & `Filter` getters** (`addon/LycheeGroupForever_Group/Group.lua`): Return cached catalog tables directly and memoize `G:GetFilters(category)` in `filterCache` (invalidated on `SetCategory`, `SetFilters`, and `CONFIGURATION_CHANGED`). Never call recursive `F.Copy()` on getters.
4. **Row-render zero-allocation** (`addon/LycheeGroupForever_UI/Find/Page.lua`, `Members.lua`, `Components.lua`): Cache `page.cachedFilters` outside row render, hoist static media paths and role/class icon tables out of per-row helpers, and skip redundant `SetTexture` / `SetText` calls when unchanged.
5. **Bounded hot-string & setting caches** (`Platform/Identity.lua`, `Presentation.lua`, `Configuration.lua`): Cache `Identity.CanonicalKey` with a hard cap (`MAX_CANONICAL_CACHE = 512`) and regional/separator invalidation; cache `Presentation.FormatAge` buckets per locale; avoid per-read deep copies in `Configuration:Get`.
6. **Lazy initialization & static table pruning** (`Theme/Defaults.lua`, `Theme/Elements.lua`, `Floating.lua`, `Settings/Page.lua`): Prune unused Retail theme tokens/schemas; build the `"main"` theme, floating panel, and Settings sections lazily on first open so cold login stays `< 2 MB`.
7. **Upstream `LycheeUI` hot-path fixes** (`E:\wow\addons\LycheeUI`): Never edit vendored `Libs/LycheeUI/**` locally. When profiling isolates a bottleneck in `LycheeUI` (e.g., `Responsive.lua:InvalidateLayout` closures, `Components.lua:RoundIcon` closures/redundant `SetTexture`, `Layouts.lua:TextHeight` redundant FontString reads), fix upstream, run `lua tests/run.lua`, rewrite `.lock` SHA-256 digests with LF line endings (bumping `loadVersion` if the contract changes), commit & push `origin/main`, then sync here via `tools/Sync-LycheeUI.ps1`.

## Enforcement Matrix (Rule -> Automated Check)

| Rule | Enforced By | Fails When |
| --- | --- | --- |
| No `F.Copy(` catalog clones in `Group.lua` | `tools/Check-Repo.ps1` + `tests/test_perf_invariants.lua` | `F.Copy(` appears in `Group.lua` or getters return fresh tables |
| No `GetSnapshot`/`GetResults` array copies in `Find/Page.lua` | `tools/Check-Repo.ps1` | `Find/Page.lua` calls `:GetSnapshot(` or `:GetResults(` |
| No per-sort closures or per-row `or {}` fallbacks in `FilterSort.lua` | `tools/Check-Repo.ps1` + `tests/test_perf_invariants.lua` | `table.sort(..., function(` or `row.<field> or {}` appears, or 40×140 sorts exceed `8 KB` |
| `Results` pooling safety (no double-free, aliasing, pool cap overflow, counts leak, stale leader index, stale roster reuse) | `tools/Verify-Formal.ps1` (`formal/ResultsPoolFsm.tla`) | Any reachable interleaving violates one of the 6 TLA+ invariants |
| `Results` steady-state identity reuse & bounded GC delta | `tests/test_perf_invariants.lua` (via `tools/Check-Repo.ps1`) | Rows/members/counts lose identity reuse, pool stops recycling, or 10×140 refreshes exceed `8 KB` gross / `2 KB` live |
| `Identity.CanonicalKey`, `FormatAge`, `GetSetting` zero-alloc cache hits | `tests/test_perf_invariants.lua` (via `tools/Check-Repo.ps1`) | 500 repeated cached reads allocate `>= 1 KB` |
| Forever 16001 blank class atlas & nonexistent `GetAvailableRoles` | `tools/Check-Repo.ps1` | `groupfinder-icon-class-` or `C_LFGList.GetAvailableRoles` appears in `addon/` |
| Real-UI All-Dungeons 190-row 5× scroll+refresh memory & layout CPU | `tools/Verify-Live.ps1` (`tests/live/probe_perf_gates.lua`) | Combined memory `> 20 MB`, `text` p95 `> 0.5 ms`, `steady_reflow` `> 0.1 ms` / non-zero writes, or closed idle non-zero |

## Findings Caught & Resolved by Verification

The verification layer caught and fixed three real regressions immediately after `b9fc5de`:
1. **`formal/ResultsPoolFsm.tla` (`CountsPoolNoLeak`)**: `Results.lua` now pushes separate `row.memberCounts` back to `countsPool` on the `canReuseRoster == true` branch; guarded by `leak-counts-on-reuse` mutation and `tests/test_perf_invariants.lua`.
2. **`formal/ResultsPoolFsm.tla` (`LeaderIndexExact`)**: `Results.lua` `Flush(pending)` now captures `prevLeaderKey` before `Capture(id, prev, true)` mutates the pooled row in place; guarded by `skip-prev-leader-capture` mutation and `tests/test_perf_invariants.lua`.
3. **`tests/test_perf_invariants.lua` (`FilterSort.lua:MatchesRoles`)**: Guarded active role filters before reading `row.memberCounts` and replaced per-row `or {}` fallbacks with a shared `emptyTable`, cutting 10×140 steady refreshes from `44.06 KB` and 40×140 sorts from `175 KB` down to `< 8 KB` (eliminating the `+24,320 B/round` residual in `Group`). Guarded by `Check-Repo.ps1` static lint + `tests/test_perf_invariants.lua`.

## Verification Runbook

```powershell
pwsh -NoProfile -File tools/Check-Repo.ps1
pwsh -NoProfile -File tools/Verify-Formal.ps1
pwsh -NoProfile -File tools/Verify-Live.ps1
```

After changing any covered pooling or hot-path code, run `/maintain-formal-verification-skill` and `/maintain-verification-skill` to keep models, sync commits, and live gates synchronized.
