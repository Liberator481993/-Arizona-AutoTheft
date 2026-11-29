# Arizona AutoTheft

Lua script for Arizona Mobile (MonetLoader).

## Current version: 0.1.0

- Registers the in-game command `/ugon`.
- Toggles the Auto Theft mode on/off.
- Prints status messages in chat.

## Install

Copy `ArizonaAutoTheft.lua` into:

`Android/media/com.arizona.game/monetloader/`

## Important

This is the command/bootstrap test only. Automatic tapping is not connected yet. The Arizona Mobile theft minigame's actual CEF/UI event and interaction method must be identified before implementing repeated taps safely. The script intentionally does not send blind taps or interact with the cancel button.

## Use

- `/ugon` — enable/disable Auto Theft mode.
