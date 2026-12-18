# ForeverAFK — Design

## Intent
A WoW Forever addon like ForgeAFK (panel of AFK reasons, timer, "I'm back", Silent Mode,
minimap button), except the list of reasons and all their text is fully editable in game.
The user wants messages that fit them, not ForgeAFK's fixed "Dad Mode" jokes.

## Goals
- One account-wide list of reasons (SavedVariables, not per character).
- Add, edit, delete (with confirm) and reorder reasons in game.
- Per reason, editable: title, description, AFK message (native auto-reply),
  group message, back message.
- Editable chat tag prefixed to group/back messages (default "[AFK]"), and editable
  panel heading/subtitle.
- Neutral default list (no dad jokes); "Reset to defaults" restores it.
- Timer, Silent Mode, minimap button (left: panel, right: silent, drag to move),
  `/fafk`-style slash command plus bare `/afk` opens the panel.

## Non-goals
- Per-character lists, profiles, import/export.
- Whisper auto-replies of our own (WoW's native AFK reply does this).

## Constraints
- Interface 16001 (WoW Forever client), same APIs ForgeAFK uses.
- Chat messages capped at 255 characters.
- Bare `/afk` hook conflicts with ForgeAFK; user should disable ForgeAFK.

## Approaches
1. **Custom frames, no libraries (picked).** Same style as ForgeAFK, scroll frame for the
   list, simple edit dialog. No dependencies, matches the code being built on.
2. Ace3 + AceConfig options panel. Less UI code but adds libraries and puts editing in the
   Blizzard options window, away from the panel.
3. Edit via slash commands only. Cheapest, but painful for long messages.

## Decided
- Slash commands: `/fvafk` and `/foreverafk` (help, back, silent, minimap, `<id>`), bare `/afk`.
- Edit mode toggled by an Edit button on the panel: per-row edit/up/down/delete, "+ New reason".
- Edit form: five text boxes, Save/Cancel. Empty title not allowed.

## Default reasons (neutral)
BRB, Phone call, Doorbell, Food break, Bio break, Drink refill, Pet duty, Work call,
Meeting, Errand, Stretch break, Done for the night.

## Left to the builder
Exact layout, colors, row height, internal ids for reasons (generated, stable).
