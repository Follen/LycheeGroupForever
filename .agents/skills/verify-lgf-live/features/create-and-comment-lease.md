# Create and native comment

Create borrows Blizzard's VanillaStyle comment editor while the listing form is open and restores the same widget when the player leaves.

## Sub-features

- `create-open` displays the listing form (with a flat activity picker, a `我的职责` single-select role selector directly below Activity, and a fixed 288px right rail for collapsible Presets + vertical Roster list with member role icons), borrows the native comment edit box, hides stock border/NineSlice/CharCount art while leased, and preserves unpublished draft activities across tab switches and window close (resetting on unlist—including off-page native delist—or Guide Sandbox entry/exit). While solo, the role selector enforces single-select of available class roles synced with `C_LFGListRoles` and `Payload().roles` and displays the selected icon on the right-hand Roster self row; while grouped, it follows `UnitGroupRolesAssigned` (`PLAYER_ROLES_ASSIGNED`) and switches via `UnitSetRole`. Because the comment box is Blizzard's protected native widget, its text survives normal tab/window toggles unless overwritten or cleared in the stock Group Finder UI.
- `create-release` returns the widget to Blizzard with its original parent, anchors, visibility, art regions, and scripts.

## How to get to it (user POV)

- Choose Create in the addon header or enter `/lgf create` or `/lgf list`.
- With an active listing, `/lgf` defaults to Create. The native queue eye can open Create when configured and a listing is already active.
- Switch away from Create or close the addon to return the comment box.

## Driving it with lycheedev live

Preconditions require VanillaStyle, no active listing, a closed stock Group Finder and no unsaved stock draft.

- **Borrow.** Run `lycheedev live exec --installation 'D:\Game\World of Warcraft\_forever_' --file tests/live/probe_e2e_features.lua --budget 30 --timeout-ms 45000` after the cold probe. It clicks Create and checks that the visible form uses `LFGListingFrame.ActivityView.Comment.EditBox` with lease state `leased`.
- **Return.** The same run clicks Notes and checks `GetLeaseState() == "idle"` and that each saved anchor and handler has returned. The `commentLease` result identifies the widget and records acquisition and release.

## Gotchas

- An open Blizzard listing window can prevent acquisition. The Create page can show an existing listing summary until the player chooses Edit.
- The account's authenticator eligibility controls whether the borrowed edit box accepts changes. Ownership can be verified without editing or publishing a listing.
