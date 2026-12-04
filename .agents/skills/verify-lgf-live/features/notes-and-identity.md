# Notes and Forever identity

Notes stores records under the character's full Forever name so two players with the same first name can have distinct notes.

## Sub-features

- `notes-save` stores text, class (`classicon_*.blp` FileDataIDs `625999`–`626008`), and 3-way rating (`推荐`/`中性`/`拉黑`) for a named player.
- `notes-query` filters via the 188px sliding-selection left rail (`全部`/`推荐`/`中性`/`拉黑` with counts) and search box, finding both full identities by a shared first-name substring and reopening each exact result.
- `notes-delete` requires two clicks and removes the selected record completely.

## How to get to it (user POV)

- Choose Notes in the header or enter `/lgf notes`. A supported player action menu may also open a note for that player.
- Choose New note, enter `First Surname` and note text, and choose Save.
- Use the Notes search box and select a result. Choose Delete twice to remove it.

## Driving it with lycheedev live

Preconditions require that the Notes store contains neither `Verify Alpha` nor `Verify Beta`.

- **Save and query.** Run `lycheedev live exec --installation 'D:\Game\World of Warcraft\_forever_' --file tests/live/probe_e2e_features.lua --budget 30 --timeout-ms 45000` after the cold probe. It creates both fixtures through the form, checks Notes service readback, queries `Verify`, and verifies that both exact records remain available.
- **Delete.** The run opens each exact result, checks the displayed text, clicks Delete twice, and confirms absence in both the list and Notes store. The receipt records both fixture names and the deletion outcome.

## Gotchas

- Exact identity lookup requires both names. A first-name-only search query may legitimately display multiple results.
- A preexisting fixture name is a collision. Use a character without those fixtures or run after any earlier fixture cleanup has been confirmed.
- The scripted path starts from the header. The player action menu needs its own eligible player and separate interaction proof.
