# Arizona AutoTheft (NeoMLoader)

Experimental script for Arizona Mobile using the NeoMLoader runtime.

## Target runtime

- NeoMLoader v1.0.70 (build 170)
- libstd v1.0.2
- MLoader.lua v0.2.3
- Uses the MoonLoader compatibility module: `require('lib.moonloader')`.

## Commands

- `/ugon` — enable or disable AutoTheft mode.
- `/ugonreport` — print and save a runtime/API report.

## Current test build: 0.1.1

This build verifies the NeoMLoader SAMP bridge and inventories available input/textdraw exports. It does **not** yet send automatic taps. Public NeoMLoader materials confirm the Lua/MoonLoader compatibility surface, but do not document a supported Android touch-injection API or identify the theft minigame's hand button.

The script intentionally does not tap arbitrary screen coordinates and never presses the cancel control. Automatic tapping will be enabled only after the runtime report establishes a supported input route and the theft button can be distinguished from other controls.

## Install

Place `ArizonaAutoTheft.lua` in the NeoMLoader scripts directory, restart/reload scripts, and run `/ugonreport` in game. The report is also written as `ArizonaAutoTheft-report.txt` in the script working directory when file writing is available.

`ArizonaAutoTheft.lua` is the current test script. No MonetLoader-specific APIs are used.
