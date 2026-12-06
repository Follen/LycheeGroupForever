# Recruit whispers and compact floating summary

While the player leads an active listing, Create shows a `密语消息` tab beside `申请者` that collects incoming whispers from non-addon players, displays structured class/level/role/note cards, supports 1-click invite, dismiss, and inline card-expansion reply, and rolls unread whisper counts into the floating status pill.

## Sub-features

- `whispers-zero-idle` registers `CHAT_MSG_WHISPER` and `CHAT_MSG_WHISPER_INFORM` only while `listingActive` and `canManage` are true, watching `PARTY_LEADER_CHANGED` / `GROUP_ROSTER_UPDATE` when listed without leader authority, and clears all conversations on delist or leader loss.
- `whispers-cards` renders each sender as an elevated rounded card (`92px` collapsed, `8px` gap) with class avatar, class-colored name, parsed `Lv.XX` chip, role icon, Notes rating badge, inset message bubble, primary `邀请` button, tonal `回复`/`收起` toggle, and circular `decline.tga` dismiss button.
- `whispers-inline-reply` expands the active card in place (`92px -> 144px`) via `C.List:SetRowHeightResolver`, mounts a single shared reply bar inside the card so incoming whispers preserve draft text and focus, and auto-collapses on successful send or `Esc`.
- `whispers-history-tooltip` opens to the right of the card (`preferBelow = false`) for multi-message, long-text, or noted senders, pairing class-colored sender prefixes with soft-blue `我:` reply lines.
- `floating-recruiting-summary` merges pending P2P applicants and unread whispers into the floating pill (`%d申请·%d密语` / `%d条密语`) and compacts the empty-applicants recruiting popup width to `216–280px`.

## How to get to it (user POV)

- Publish a listing from Create (or enter step 6 of the Guide sandbox to inspect the active-listing summary without creating a real listing).
- Click `密语消息` next to `申请者` to view incoming whispers and switch between `全部` and `未邀请`.
- Click `邀请` to invite the sender, click `回复` to expand the inline reply input inside that card and press Enter to send and auto-collapse, or click the circular `×` button to dismiss.

## Driving it with lycheedev live

Preconditions require a cold-login receipt and a solo character without an active listing.

- **Zero-idle, live parser, and sandbox tab switch.** Run `lycheedev live exec --installation 'D:\Game\World of Warcraft\_forever_' --file tests/live/probe_e2e_features.lua --budget 30 --timeout-ms 45000`. The probe verifies `group.WhisperMonitor:IsActive() == false` while solo/unlisted, exercises `group.WhisperInbox.ParseHints("39防战", "WARRIOR")` in the Forever 16001 Lua runtime, advances the Guide sandbox to step 6 (`Create` active-listing summary), clicks `create.tabButtons.whispers` and `create.tabButtons.applicants`, and records `classIconsAndWhispers` and `guideSandbox.whispersTabToggled` in the receipt.
- **Interactive whisper delivery check.** With an active listing and a cooperating character outside the party, have the second character whisper `"39防战求组"`, confirm the floating pill shows unread count and the card renders in `密语消息`, click `回复` to confirm inline card expansion (`144px`), send a reply and confirm auto-collapse (`92px`), hover to confirm the side-docked history tooltip, then delist and confirm the inbox clears to zero.

## Gotchas

- Real whisper delivery (`C_ChatInfo.SendChatMessage` and `CHAT_MSG_WHISPER`) and chat messaging lockdown behavior require an interactive two-character test or offline `tests/test_whisper_inbox.lua` coverage; the automated solo probe never posts a live listing or sends real whispers.
- Send-after-reply clears the reply box only when `C_ChatInfo.SendChatMessage` succeeds outside chat lockdown.
