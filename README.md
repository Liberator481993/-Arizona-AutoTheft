# Arizona AutoTheft (NeoMLoader)

Experimental Arizona Mobile auto-theft helper for NeoMLoader.

## Target runtime

- NeoMLoader v1.0.70 (build 170)
- libstd v1.0.2
- MLoader.lua v0.2.3
- MoonLoader compatibility module: `require('lib.moonloader')`

## Commands

- `/ugon` — start or stop automatic taps at the exact screen center.
- `/ugoninspect` — optional TextDraw inspection; copies the report when a clipboard API is available.
- `/ugonreport` — print and save the runtime/API report.

## Test build 0.3.0

The earlier TextDraw-only approach was abandoned because the theft hand button was not exposed as a central SAMP TextDraw in the user's report.

The new `/ugon` backend attempts to dispatch separate Android `ACTION_DOWN` / `ACTION_UP` events through the game's own Unity activity, at exactly 50% screen width and 50% screen height. It does not use a hold gesture and does not target the cancel button to the right.

When NeoMLoader's `getWidgetTouchZone` export returns a recognizable central touch-zone rectangle, the script monitors that zone and stops after it disappears for three scans. If the runtime does not expose a recognizable zone, a 75-second safety cap applies. Repeating `/ugon` stops the mode manually at any time.

Important: Lua syntax can be checked in CI, but Android event delivery and the exact widget-zone return format must still be confirmed in the live NeoMLoader game runtime. This repository build is not represented as runtime-verified.

## Install

Place `ArizonaAutoTheft.lua` in the NeoMLoader scripts directory and reload scripts. Start the theft interaction at a vehicle, then run `/ugon`. Run `/ugon` again to stop manually.

`/ugoninspect` remains optional and is no longer a prerequisite for `/ugon`.

No MonetLoader-specific APIs are used.
