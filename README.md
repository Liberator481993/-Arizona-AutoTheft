# Arizona AutoTheft (NeoMLoader)

Experimental Arizona Mobile auto-theft helper for NeoMLoader.

## Target runtime

- NeoMLoader v1.0.70 (build 170)
- libstd v1.0.2
- MLoader.lua v0.2.3
- MoonLoader compatibility module: `require('lib.moonloader')`
- 64-bit ARM Android runtime with LuaJIT `ffi` and `bit`

## Commands

- `/ugon` — start or stop automatic short taps at the exact screen center.
- `/ugoninspect` — optional TextDraw inspection; copies the report when a clipboard API is available.
- `/ugonreport` — print and save the runtime/API report.

## Test build 0.4.0

The hand button was not exposed as a central SAMP TextDraw in the user's runtime report, and NeoMLoader did not provide a `luajava` bridge. The 0.3.0 Android Activity backend was therefore removed.

Version 0.4.0 uses the native MultiTouch route already present in the user's NeoMloader SawmillBot implementation:

- checks the loaded `libag-client.so` / `libGTASA.so` mappings;
- attempts to resolve the game's `Java_com_arizona_game_natives_MultiTouch` handler and follow its native stub;
- falls back to the known ARM64 function signature used by that SawmillBot implementation;
- sends a discrete `DOWN` (action 0), short 65 ms pause, then `UP` (action 1);
- uses a dedicated touch finger and the exact center of the current game viewport;
- never targets the cancel control positioned to the right of center.

If the native handler cannot be resolved, `/ugon` reports the reason and sends no touch events. Repeating `/ugon` stops the mode manually.

The existing widget-zone monitor is best-effort: it stops after three consecutive scans fail to find a recognizable center zone. If the runtime does not expose a recognizable zone, the 75-second safety cap applies. This is not a guarantee of immediate UI-disappearance detection.

## Install and test

Place `ArizonaAutoTheft.lua` in the NeoMLoader scripts directory and reload scripts. Start the theft interaction at a vehicle, then run `/ugon`. Run `/ugon` again to stop manually.

`/ugoninspect` is optional and is no longer a prerequisite for `/ugon`.

No MonetLoader-specific APIs are used.

## Verification status

GitHub Actions checks Lua 5.1 syntax only. A successful CI run does not prove that the native MultiTouch address resolves or that Arizona Mobile accepts the injected events. Live runtime testing is still required; this build is not marked runtime-verified.
