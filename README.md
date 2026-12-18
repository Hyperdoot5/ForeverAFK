# Forever AFK

An AFK panel for WoW: Forever with a list of reasons you can fully customize in game:
titles, descriptions, the auto-reply people get when they whisper you, the message posted
to your party or raid, and the "I'm back" message.

## Install
Install it from CurseForge, or copy the `ForeverAFK` folder into `Interface/AddOns/`.
If you also use Forge AFK, disable it: both take over the bare `/afk` command.

## Use
- `/fvafk` (or `/foreverafk`, or a bare `/afk`) opens the panel. Click a reason to go AFK,
  **I'm back** to return. `/afk <message>` still works the normal way.
- **Edit** switches the panel into edit mode: edit, move up/down or delete each reason,
  **+ New reason**, **Settings** (panel heading, subtitle, chat tag) and **Reset to defaults**.
- **Silent Mode** stops party/raid announcements; WoW's own whisper auto-reply still works.
- Minimap button: left-click opens the panel, right-click toggles Silent Mode, drag to move.

## Slash commands
`/fvafk help | back | silent | minimap | edit | reset | <reason title>`

The list is shared by all your characters.

## License
GPL-3.0 (see `LICENSE`).
