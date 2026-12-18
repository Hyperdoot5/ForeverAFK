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
- An empty `"AFK"` message TOGGLES the flag (it does not just clear it). So check `UnitIsAFK("player")`
  before sending it: Return only toggles if still flagged; Activate clears auto-AFK first. The saved
  session is account-wide: at PLAYER_ENTERING_WORLD it is dropped if the flag is off (relog / other
  character; /reload keeps the flag). PLAYER_FLAGS_CHANGED ends it quietly, except within 3 s of going
  AFK (the clear-then-set switch fires a transient "not AFK").
- Chat messages are capped at 255 bytes and must be one line: `CleanField` turns newlines into spaces,
  `A.Utf8Cut` cuts on a whole UTF-8 character, `SendChat` clamps the final composed message.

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
- Not yet tested in the real client. Check especially: 255-character messages scroll properly in the
  editor's 3-line message boxes, row hover/scroll, the AFK flag after relog and while auto-AFK.
- Known minors (deferred): a saved list with a hole loses later entries; disabled I'm back still
  highlights on hover; reasons titled like a subcommand (Back, Edit, ...) can't be used with
  `/fvafk <title>`; bare `/away` may stay native; bare `/afk` while natively AFK opens the panel
  instead of clearing AFK; title/description caps live only in the editor.
