# Project rules

## Skills routing (project-local skills)

This repository vendors the `pstack` skill suite and `be-delusional` under `.agents/skills/` and project-local model configuration under `.agents/pstack-models.md` for both Antigravity and Codex in T3 Code.

When the user invokes `/<skill-name>` or `$<skill-name>` (for example `/poteto-mode`, `$poteto-mode`, `/be-delusional`, `$be-delusional`, `/setup-pstack`, `/interrogate`, `/arena`, `/swarm`, `/statechart`, `/poteto-help`), follow these steps:

1. Read `.agents/skills/<skill-name>/SKILL.md` in full before doing anything else.
2. If `.agents/` is missing in the current worktree (for example on an older or detached branch), resolve the main repository root from `git rev-parse --git-common-dir` (its parent directory) and read `<main-repo>/.agents/skills/<skill-name>/SKILL.md`.
3. Follow all rules, playbooks (`playbooks/*.md`), references (`references/*.md`), and cited leaf skills (`.agents/skills/<name>/SKILL.md`) referenced by that skill.
4. Load project-local model settings from `.agents/pstack-models.md` first (or `<main-repo>/.agents/pstack-models.md` when missing in the current worktree). Keep `/setup-pstack` writes scoped to this repository's `.agents/pstack-models.md` rather than global user directories.
5. In T3 Code, apply the `## Harness` T3 Code mappings in `.agents/skills/poteto-mode/SKILL.md`:
   - Enumerate enabled providers/models once per thread with `orchestrator_capabilities`.
   - Use native subagents (`invoke_subagent` / `Agent` / `spawn_agent`) for same-provider default work, and `delegate_task` (with `isolation: "worktree"` and explicit `target.options` when needed) for cross-provider models, custom reasoning budgets, background agents, or isolated worktrees.
   - Use `ask_question` for structured prompts, `update_steps` for playbook checklists, `t3_worktree_handoff` for moving a thread into a worktree, and `link_pull_request` / `watch_pull_request` for PR babysitting.

## Repository Architectural Fitness Functions (Enforced by `tools/Check-Repo.ps1`)

1. **No stray `.md` files.** Do not add `.md` files anywhere in the repository except:
   - `AGENTS.md`
   - `.agents/**` (project-local skills and model config)
   - Files strictly required by `poteto-mode` workflows (when requested)
   - Real release-facing `.md` files packaged inside `dist` releases (e.g. `README.md` / `LICENSE` if shipped)
2. **Zero comments in repository-owned source code.** Do not write any comments (`--`, `--[[`, `#` comments in Lua/XML/PS1/TLA except mandatory shebang/TOC `##` metadata) in repository-owned source files (`addon/**`, `tools/**`, `tests/**`). Third-party or upstream lockfile-synced directories (`addon/LycheeGroupForever/Libs/**`, `addon/LycheeGroupForever_Group/Libs/**`) are exempt and must never be hand-edited.
3. **Forever-Native only (`16001 / camelot`).** Use brand-new `LycheeGroupForever*` addon folders, namespaces, and SavedVariables. Never add `isForever` runtime flags, Retail LFG dead code, or `forever-neo` compatibility layers.
4. **Upstream `LycheeUI` audit & lockfile integrity.** `LycheeUI` is shared across Retail and Forever. Never edit vendored `Libs/LycheeUI/**` locally. When profiling or audit proves a bug or hot-path bottleneck inside `LycheeUI`, fix it upstream in `E:\wow\addons\LycheeUI`, run `lua tests/run.lua`, rewrite `.lock` SHA-256 digests with LF line endings (bumping `loadVersion` if the contract changes), commit and push `origin/main`, then sync here via `tools/Sync-LycheeUI.ps1`.
5. **Mandatory `$lycheedev` API contract validation.** Every WoW API, event, FrameXML widget, and TOC header must be verified against the `forever (16001)` source snapshot and pass `lycheedev source validate --product forever` plus offline Lua 5.1 tests before declaring done.
6. **Hard performance gates & hot-path zero-allocation.** Keep total multi-package natural memory peak `<= 20,000,000` bytes (20 MB, no forced-GC gaming), cold-login LoD isolation, zero idle `OnUpdate`/timers/queues when closed, and responsive layout CPU within `p95 <= 0.5 ms` / max `<= 3 ms` / steady reflow `p95 <= 0.1 ms` (0 geometry writes, 0 text measures) / first create `<= 12 ms`. Do not rely on isolated micro-benchmarks for list memory: verify against the open `Find` UI on All Dungeons (`>= 190` rows, 5 consecutive full scroll-to-bottom + refresh rounds) across all 5 packages (`Core`, `Group`, `Notes`, `UI`, `Guide`) with near-zero steady-state delta across rounds 2–5. Never allocate per-row filters (`GetFilters()`), recursive `F.Copy()` catalog clones, closures, or string-concatenated setting/media keys inside row-render, scroll, or refresh loops; pool `Results` rows, members, and activity lists in-place.

## Rule Enforcement Table

| Rule / Mistake Class | Enforcer | Proof |
| --- | --- | --- |
| No stray `.md` files | `tools/Check-Repo.ps1` root/subdir `.md` allowlist | Fails on disallowed `.md` outside `AGENTS.md`, `.agents/**`, `dist/**`, `analyze/**` |
| Zero comments in repo-owned source | `tools/Check-Repo.ps1` Lua/PS1/XML comment scanner | Fails on `--`, `#`, or `<!--` in `addon/**`, `tools/**`, `tests/**` |
| Forever-Native 16001 only (no Retail symbols, blank atlases, or removed APIs) | `tools/Check-Repo.ps1` banned-symbol + `lycheedev source validate --product forever` | Fails on `isForever`, `groupfinder-icon-class-*`, `C_LFGList.GetAvailableRoles`, invalid Forever APIs |
| No undefined or forward-referenced Lua globals (`list`, `ActiveApplications`) | `tools/Check-Repo.ps1` `luac -p -l` `GETGLOBAL` allowlist | Proven to fail on `ActivityPicker.lua:120` (`list`) and `Floating.lua:88` (`ActiveApplications`) |
| Valid `LycheeUI` typography tokens only (no `"line26"`) | `tools/Check-Repo.ps1` token check parsed from `Libs/LycheeUI/Theme.lua` | Proven to fail on `"line26"` in `Settings/Page.lua:435` |
| Valid `LycheeUI` Motion, StyleController, and Component API calls only | `tools/Check-Repo.ps1` dynamic export parser (`Motion.lua`, `Styles.lua`, `Components.lua`) | Proven to fail on `navigationStyle:SetSelected`, `ctx.Motion:StopSpin`, and `C.Switch` (`0b1d0bd`) |
| Cross-module `A.<Module>` method resolution | `tools/Check-Repo.ps1` `A.*` export scanner (including `Registry.lua` `RegisterPoint`) | Proven to fail when `FindPreferences:SetSort` is missing (`674dde2`) |
| No `SetScript("OnEnter"\|"OnLeave"\|"OnMouseDown"\|"OnMouseUp")` after `style:Bind(...)` | `tools/Check-Repo.ps1` per-function `:Bind()` ordering lint | Proven to fail on `Host.lua:89-98` (`0b1d0bd`) |
| Third-party adapter `view` nil-guard before indexing | `tools/Check-Repo.ps1` `Adapters/*.lua` `view` nil-guard lint + `tests/test_rurutia_adapter.lua` | Proven to fail on unguarded `view.records` in `Adapters/Rurutia.lua:66` (Session 33 x26) |
| Main window strata above HUD/castbars & below native StaticPopup (`HIGH` Host with elevated frameLevel + `SetToplevel(true)`, `OverlayHost` parent-strata inheritance, `FULLSCREEN_DIALOG` Guide) | Architecture (`Host` + `OverlayHost:Show`) + `tools/Check-Repo.ps1` Host/Guide strata lint | Keeps Host above `HIGH` HUD/castbars while never covering `DIALOG`-strata `StaticPopup1` party invites |
| Safe `SaveBindings(1\|2)` via `Platform/Compat.lua` | Architecture (`A.Platform.Compat.SaveBindings`) + `tools/Check-Repo.ps1` raw `SaveBindings(` ban + `tests/test_core_registry.lua` | Proven to fail on raw `SaveBindings(scope)` and `scope == 0` |
| Consistent multi-package `.toc` Version / Interface / AllowLoadGameType / file list | `tools/Check-Repo.ps1` TOC single-source check against `LycheeGroupForever.toc` | Proven to fail on skewed package `## Version:` or missing listed file |
| Frozen `LycheeUI` `.lock` integrity | `tools/Check-Repo.ps1` SHA-256 + `loadVersion >= 10002` check | Fails on local edits to vendored `Libs/LycheeUI/**` |
| Hot-path zero-allocation & pooling invariants | `tools/Check-Repo.ps1` hot-path lints + `tests/test_perf_invariants.lua` + `formal/ResultsPoolFsm.tla` + `tools/Verify-Live.ps1` | Verified by Lua 5.1 tests, TLC 37+ mutations, and live 5× All-Dungeons stress |
| Stateful lifecycle, lease, identity, search/listing, P2P apply, and guide sandbox invariants | `tools/Verify-Formal.ps1` (TLC baselines + negative mutations) + Lua 5.1 suites | Verified by TLC + `tests/test_*.lua` |
