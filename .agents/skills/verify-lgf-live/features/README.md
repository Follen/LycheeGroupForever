# LycheeGroupForever verification map

Run [the verification skill](../SKILL.md) to exercise the supported addon journey and performance gates in a logged-in Forever 16001 client.

## Baseline preconditions

- Reserve one `_forever_` window and use a solo character outside combat with no active listing.
- Require a clean Live doctor and a new runtime after managed reload.
- Start with the addon and stock Group Finder closed. Clear any unsaved listing draft. Reserve `Verify Alpha` and `Verify Beta` for the Notes test.

## Driving conventions

- Run `pwsh -NoProfile -File tools/Verify-Live.ps1` from the repository root for the complete sequence.
- Use the same runtime for all probes. Each recipe specifies the file to pass to `lycheedev live exec` after a clean reload and cold probe.
- Drive controls by page and widget identity. Keep the character's saved settings and Notes records intact after the run.

## Proof and skip reporting

- Preserve the JSON proof under `.audit/`. Check the probe receipt's reported result, errors and cleanup outcome.
- Keep unexercised entries explicit. Record the stage and failed precondition when a path is unreachable.
- Record the game-visible result and an independent side-effect check for durable data and native widget ownership.

## Features

- [Find activities and whisper](find-and-whisper.md) covers the supported category picker, title reverse sort, `仅看荔枝队` pill, FilterDrawer 9 class icon buttons, Search Favorites flyout, and whisper entry points.
- [Create and native comment](create-and-comment-lease.md) covers the stock edit box on the Create page and its return to Blizzard ownership.
- [Recruit whispers and floating summary](recruit-whispers.md) covers the `密语消息` tab, zero-idle `WhisperMonitor` event gating, inline card-expansion reply, side-docked history tooltip, and compact floating recruiting popup.
- [Notes and Forever identity](notes-and-identity.md) covers full-name lookup, disambiguation, persistence and removal.
- [Guide sandbox](guide-sandbox.md) covers the 6-step interactive walkthrough, sandbox provider isolation, reentrancy safety, and clean restoration.
- [Theme and performance gates](theme-and-performance-gates.md) covers built-in themes, About tab rendering, font scale, window resize, memory, idle work and responsive layout.
