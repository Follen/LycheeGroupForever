---
name: forever-16001-conventions
description: Verified WoW Forever 16001 (camelot) UI, API, texture asset, branding, and RurutiaSuite adapter conventions for LycheeGroupForever. Use when editing Forever UI pages, class/role icons, filters, About/Settings copy, or third-party addon adapters.
---

# Forever 16001 UI, API & Adapter Conventions

Follow these verified constraints when modifying `LycheeGroupForever` UI, domain filters, icons, or adapters.

## Verified Forever 16001 API & Texture Pitfalls

1. **Class icons (blank atlas trap)**: `C_Texture.GetAtlasInfo("groupfinder-icon-class-*")` returns truthy DB2 metadata in Forever `16001`, but the underlying texture sheet renders blank (notably Warrior). Never rely on `groupfinder-icon-class-*` atlases; use the verified square `classicon_*.blp` FileDataIDs (`625999`–`626008`) already mapped in `Components.lua` and `Notes/Page.lua`.
2. **Player available roles**: `C_LFGList.GetAvailableRoles` does **not** exist in Forever `16001`. Always query `UnitGetAvailableRoles("player")` (returns `canTank, canHeal, canDPS`) and gate tank/healer/DPS checkboxes accordingly.
3. **No Retail LFG filters or symbols**: Never expose Retail-only filters (`bloodlust`, `sameSpec`) or banned Retail symbols checked by `tools/Check-Repo.ps1`.

## Product Branding & Copy

1. **Localized title only**: Use `荔枝组队` (`A:T("reminder")`) for About headers and idle floating bar copy—never English `Lychee LFG Forever`.
2. **Search mode label**: Label the title/dungeon search toggle `副本名` (not `标题`).
3. **Settings About & Credits**: Keep `关于` and `鸣谢` as separate sections; do not list Retail-only sibling addons (`荔枝启动器`, `荔枝天赋`); render Credits avatars as 64px rounded portraits.
4. **Modal subtitle wrapping**: Ensure multi-sentence modal subtitles allow wrapping (`wrap = true`, 2-line height budget) instead of single-line ellipsis truncation.

## Third-Party Adapter (`RurutiaSuite`)

1. **One-way hook**: Keep integration strictly inside `Adapters/Rurutia.lua` hooking `RurutiaSuite.TopBarViewClass`; never patch `RurutiaSuite` files.
2. **Leftward expansion anchor**: Anchor our TopBar button's right edge to the left edge of `questguide` (`北极星`) so dynamic activity/countdown text grows purely leftward without overlapping `手册` or `无限`.
3. **Hover state binding**: Assign `self.view = view` on the hooked host object so hover highlight/tooltip handlers read the live view cleanly.

## Validation

After applying UI, icon, or adapter edits, run:

```powershell
pwsh -NoProfile -File tools/Check-Repo.ps1
```
