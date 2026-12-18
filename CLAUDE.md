# Forever AFK (WoW: Forever addon)

AFK panel (timer, "I'm back", Silent Mode, minimap button) whose list of reasons and all their text
(title, description, AFK auto-reply, group message, back message, chat tag, panel heading/subtitle)
is editable in game. Lua addon, no build step, no libraries.

Files (load order in `ForeverAFK.toc`): `Data.lua` (saved list, defaults, pure table ops),
`Core.lua` (AFK session, chat, slash commands, login), `UI.lua` (panel, list, edit mode),
`Editor.lua` (edit dialog), `Minimap.lua` (minimap button). Design and plan: `docs/superpowers/`.

## Hard facts about this client (verified in ForeverAutoRoll / ForgeAFK, don't re-guess)
- WoW: Forever is NOT the Classic Era client. TOC Interface is 16001.
- Chat: `C_ChatInfo.SendChatMessage(msg, chatType)`. Sending with chatType `"AFK"` sets the
  native AFK flag and WoW's own whisper auto-reply; `""` with `"AFK"` clears it. Never send our own whispers.
- Bare `/afk` is hooked by replacing `hash_SlashCmdList["/AFK"]` and `SlashCmdList.CHAT_AFK`
  with a wrapper; `/afk <message>` still goes to the original handler. ForgeAFK does the same:
  if both are enabled, whichever loads last wins.
- Chat messages are capped at 255 characters.

## Licensing
- ForgeAFK (Novyx Forge) has no license file: it is a behaviour reference only. Never copy its code or text.

## Testing
Offline tests: `tools/test/` (fake WoW API in `mock_wow.lua`, tests in `tests.lua`, Lua 5.1 via Python
`lupa`; harness adapted from ForeverAutoRoll). Run from the addon folder: `py -I tools/test/run_tests.py`.
Run them after every change; add a test for every bug fixed. The mock proves logic only, not
real-client behaviour. Don't write Lua files from Windows PowerShell 5.1 (`Set-Content -Encoding utf8`
adds a BOM, which breaks loading; the test loader rejects BOMs).

Real testing is in-game: `/reload`, `/console scriptErrors 1`, `/fvafk`.

## Open items
- Not yet tested in the real client.
