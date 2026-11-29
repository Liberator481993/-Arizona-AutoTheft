# Arizona AutoTheft (NeoMLoader)

Experimental script for Arizona Mobile using the NeoMLoader runtime.

## Target runtime

- NeoMLoader v1.0.70 (build 170)
- libstd v1.0.2
- MLoader.lua v0.2.3
- Uses the MoonLoader compatibility module: `require('lib.moonloader')`.

## Commands

- `/ugon` — enable or disable guarded auto-click mode.
- `/ugoninspect` — inspect TextDraws near the screen center without clicking; copies the full report to the clipboard when a clipboard API is available.
- `/ugonreport` — print and save a runtime/API report.

## Current test build: 0.2.1

This build uses only the runtime exports confirmed in the user's NeoMLoader report:
`sampTextdrawIsExists`, `sampTextdrawGetPos`, `sampTextdrawGetString`, and
`sampSendClickTextdraw`.

When `/ugon` is enabled, the script searches for exactly one existing TextDraw
near the screen center. It requires the same candidate to remain present across
two scans before sending repeated TextDraw clicks. TextDraws to the right of
center (including the cancel area) are outside the target region.

The script stops after the central candidate disappears for three consecutive
scans. It does not use the 03:13 timer. If there are multiple central TextDraws,
the target is ambiguous and clicking is blocked. If the hand button is rendered
as a native widget rather than a SAMP TextDraw, this build will not click it;
it reports that no central TextDraw target was found instead of falling back
to blind screen taps.

## Install

Place `ArizonaAutoTheft.lua` in the NeoMLoader scripts directory, restart/reload
scripts, then run `/ugoninspect` while the theft interface is visible.
If exactly one central TextDraw is reported, run `/ugon` to test the guarded
automation. Use `/ugon` again to stop manually.

The `/ugoninspect` result is copied as plain text using an available clipboard export function (`setclipboard`, `toclipboard`, `setClipboardText`, `setClipboard`, or `Clipboard.set`). If none is available, the report is printed in chat. The runtime report is also written as `ArizonaAutoTheft-report.txt` in the script
working directory when file writing is available.

`ArizonaAutoTheft.lua` is the current test script. No MonetLoader-specific APIs
are used.
