# Find activities and whisper

Find lets players choose activities by category, browse eligible listings, and open a whisper addressed to a listing leader.

## Sub-features

- `find-open` opens Find on a solo character with no listing.
- `find-categories` opens and dismisses the activity picker for categories `2`, `114`, `116`, `118` and `120`.
- `find-search` submits an activity search and presents results or the corresponding empty or error state.
- `find-whisper` opens chat addressed to the leader of a valid result.

## How to get to it (user POV)

- Enter `/lgf`, `/lg` or `/lycheelfg` when the window is closed. The default page follows whether you have a listing. The default toggle binding is `;` when available. The floating and minimap buttons also open the addon when enabled.
- Enter `/lgf find` or `/lgf search`, or choose Find in the header.
- Choose a category in the left rail and pick activities. Double-click a result or right-click it and choose Whisper leader.

## Driving it with lycheedev live

Preconditions require a cold-login receipt and a solo character without an active listing.

- **Open and browse.** Run `lycheedev live exec --installation 'D:\Game\World of Warcraft\_forever_' --file tests/live/probe_e2e_features.lua --budget 30 --timeout-ms 45000`. The probe drives `/lgf`, opens and dismisses each of the five pickers, and records `categoryIds` and the corresponding memory samples in the receipt.
- **Check search and whisper interactively.** Use an eligible character and a cooperating listing leader. Select an activity, check the search outcome, and open the result's whisper action. Verify that the chat input shows the expected recipient. Avoid sending a message while checking the recipient.

## Gotchas

- The scripted journey exercises the category picker without submitting a server search. A valid listing and live server access are preconditions for whisper coverage.
- Forever supplies the available categories for the current character. A missing required category fails the gate and the probe records the IDs the client returned.
- A listing without a public leader name or party identity can disable the whisper action. Chat restrictions can also affect it.
- Production navigation can default to Create when a listing is active. Use `/lgf find` to reach Find in that scene.
