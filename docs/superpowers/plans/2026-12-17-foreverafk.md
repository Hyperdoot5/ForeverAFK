# ForeverAFK Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A ForgeAFK-style AFK panel whose reason list and all its text are editable in game.

**Architecture:** Plain WoW Lua, no libraries. `Data.lua` owns the saved list (pure table ops).
`Core.lua` owns the AFK session, chat and slash commands. `UI.lua` panel + scroll list + edit mode,
`Editor.lua` the edit form, `Minimap.lua` the button. Offline tests reuse ForeverAutoRoll's harness.

**Tech Stack:** WoW Forever client (Interface 16001, Lua 5.1). Tests: Lua 5.1 via Python `lupa`
(installed; run with `py -I tools/test/run_tests.py` from the addon folder).

**Spec:** `docs/superpowers/specs/2026-12-17-foreverafk-design.md`

## Global Constraints
- SavedVariables `ForeverAFKDB` (account-wide). Slash `/fvafk`, `/foreverafk`; bare `/afk` opens the panel.
- Chat messages max 255 chars. Default chat tag `"[AFK]"`, heading `"FOREVER AFK"`, subtitle `"Be right back."`.
- Neutral default list (no dad jokes).
- ForgeAFK has no license file: use it as a behaviour reference only, write our own code.
- Don't write Lua files from PowerShell 5.1 (`Set-Content -Encoding utf8` adds a BOM). Use the Write tool.
- Run the tests after every task; add a test for every bug fixed.

## Review Focus (each has a test in the owning task)
- Deleting the active reason mid-AFK → "I'm back" still works and sends that reason's back text. (Task 3)
- Empty group/back message → nothing sent to that channel. (Task 3)
- Empty list → panel shows the "no reasons" message, no errors. (Task 4)
- Move up on first / down on last → no-op. (Task 2)
- Corrupt saved data (non-table entries, missing fields, duplicate ids) → sanitized on load. (Task 2)

---

### Task 1: Project scaffolding + test harness (reused from ForeverAutoRoll)

**Files:**
- Create: `ForeverAFK.toc` (files: Data.lua, Core.lua, UI.lua, Editor.lua, Minimap.lua), `.gitignore` (copy), `CLAUDE.md`, `README.md`
- Create: `tools/test/run_tests.py` (copy, docstring renamed), `tools/test/mock_wow.lua` (adapted), `tools/test/tests.lua`

**Interfaces (Produces):** `Mock.Reset()`, `Mock.LoadAddon(dir)` reading `ForeverAFK.toc` and calling chunks with `("ForeverAFK", ns)`, `Mock.Boot(dir, before)`, `Mock.Fire`, `Mock.Advance`, `Mock.Slash(msg)` → `SlashCmdList.FOREVERAFK`, `Mock.ChatText()`, plus:
- `Mock.sent` — list of `{msg, chatType}` from `C_ChatInfo.SendChatMessage`
- `Mock.group` — `nil | "PARTY" | "RAID" | "INSTANCE_CHAT"` driving `IsInGroup/IsInRaid`
- `Mock.clock` — value of `time()`
- `Mock.popups` — `StaticPopupDialogs` + `StaticPopup_Show(which, ...)` records last shown; `Mock.AcceptPopup()` runs its `OnAccept`
- `hash_SlashCmdList["/AFK"]` and `SlashCmdList.CHAT_AFK` preset to a recorder (`Mock.nativeAfk` = args)
- `Minimap`, `GetCursorPosition`, `UISpecialFrames = {}`
- Keep from AutoRoll: generic Widget (unknown methods no-op), xpcall quirk, print capture. Drop loot/FLB/professions/Settings mocks. Add EditBox `SetMaxLetters`/`GetMaxLetters` storage.

- [ ] Copy and adapt the harness files; `CLAUDE.md` records the hard facts (Interface 16001, test command, BOM warning, /afk hook via `hash_SlashCmdList`, ForgeAFK license note).
- [ ] Test: `addon files load without syntax errors` (expect 5 files). Run → FAIL (files missing).
- [ ] Create the 5 Lua files as empty stubs that set up `ns.ForeverAFK`. Run → PASS.
- [ ] `git init`, commit.

### Task 2: Data layer (`Data.lua`)

**Interfaces (Produces, on `A = ns.ForeverAFK`):**
- `A.DEFAULT_REASONS` — array of `{title, desc, afk, group, back}`; 12 entries: BRB, Phone call, Doorbell, Food break, Bio break, Drink refill, Pet duty, Work call, Meeting, Errand, Stretch break, Done for the night.
- `A:InitDB()` → `A.db` with `reasons` (array, each has unique string `id`), `nextId`, `tag`, `heading`, `subtitle`, `silent`, `minimapHidden`, `minimapAngle`, `session`, `x`, `y`.
- `A:GetReason(id) -> reason|nil, index`, `A:AddReason(fields) -> reason`, `A:UpdateReason(id, fields) -> bool`, `A:DeleteReason(id) -> bool`, `A:MoveReason(id, delta) -> bool`, `A:ResetDefaults()`.
- Texts are trimmed; afk/group/back cut to 255 chars; blank title → `"Untitled"`.

- [ ] Tests: fresh login has 12 defaults with ids; no default title/text contains "Dad"; add/update/delete persist in `ForeverAFKDB`; move up/down swaps, first-up and last-down return false and change nothing; reset restores 12 and keeps `tag`/`heading`; sanitize drops `"junk"` entries, fills missing strings, re-ids duplicates; 300-char afk stored as 255. Run → FAIL.
- [ ] Implement. Run → PASS. Commit.

### Task 3: Core (`Core.lua`)

**Interfaces:** Consumes Task 2. Produces `A:Print(msg)`, `A:Activate(id)`, `A:Return()`, `A:Elapsed()`, `A:FormatTime(s) -> "MM:SS" | "H:MM:SS"`, `A:SetSilent(b)`, `A:ToggleSilent()`, `A:SetMinimapHidden(b)`, `A:Toggle()`, `A:Open()`, `A:RefreshUI()`.

- `Activate` sends `afk` text with chatType `"AFK"`; if grouped and not silent, sends `Tagged(group)` to the group channel. Session = `{active, reasonId, title, back, startedAt, announced}` (copies so deletion is safe).
- `Return` sends `""` with `"AFK"`; if announced and not silent, sends `Tagged(back) .. " Back after " .. time .. "!"`. `Tagged(text)` = `tag .. " " .. text` (no tag if empty). Empty text → send nothing.
- Slash: `help`, `back`, `silent`, `minimap`, `edit` (opens panel in edit mode), `reset` (StaticPopup confirm), any reason title (case-insensitive) activates it, else toggle panel. Bare `/afk` opens panel; `/afk <msg>` calls the native handler.

- [ ] Tests: activate in party sends AFK + `"[AFK] <group>"` to PARTY; silent sends only AFK; solo sends only AFK; return after `Mock.clock += 65` sends `"... Back after 01:05!"`; delete active reason then return still sends its back text; empty group text → no PARTY message; double activate refused; `/fvafk brb` activates BRB; `/afk` (bare) shows panel and `/afk lunch` reaches native handler; `/fvafk reset` + accept restores defaults. Run → FAIL.
- [ ] Implement. Run → PASS. Commit.

### Task 4: Panel, list, edit mode (`UI.lua`)

**Interfaces:** Consumes Tasks 2–3 and `A:OpenEditor(id|nil)`, `A:OpenSettingsEditor()` (Task 5; stub until then). Produces `A:CreateUI()`, `A:UpdatePanel()`, `A:RebuildList()`, `A:SetEditMode(b)`, globals `ForeverAFKPanel`, `ForeverAFKEditButton`, `ForeverAFKNewButton`, row buttons `ForeverAFKRow<i>` with children `.edit .up .down .delete`.

- Look like ForgeAFK (dark backdrop, gold text, draggable, saved x/y). Heading/subtitle from db. List in `UIPanelScrollFrameTemplate`, 2 columns. Rows reused (pool), hidden past `#reasons`.
- Edit mode: row clicks don't activate; edit/up/down/delete buttons shown; delete via StaticPopup; "+ New reason", "Settings" (heading/subtitle/tag) and "Reset to defaults" shown.
- Timer, status, Silent toggle, I'm Back, as ForgeAFK. Empty list → "No reasons yet. Click Edit to add one."

- [ ] Tests: panel shows 12 rows with default titles; clicking row 1 activates BRB; in edit mode clicking row 1 doesn't activate; row 2 `.up` moves it to first and the row texts update; delete + accept removes it; deleting all shows the empty message; heading change in db shows after `RebuildList`. Run → FAIL.
- [ ] Implement. Run → PASS. Commit.

### Task 5: Editor dialog (`Editor.lua`) + Minimap (`Minimap.lua`)

**Interfaces:** Produces `A:OpenEditor(id|nil)` (nil = new reason), `A:OpenSettingsEditor()`, global `ForeverAFKEditor` with edit boxes `ForeverAFKEditor_title/_desc/_afk/_group/_back` and `ForeverAFKEditorSave`, `ForeverAFKEditorCancel`; `A:CreateMinimapButton()`, `A:UpdateMinimap()`, global `ForeverAFKMinimapButton`.

- Multi-line boxes for afk/group/back, `SetMaxLetters(255)`. Save with blank title shows red error and stays open. Registered in `UISpecialFrames` (Escape closes). Settings mode reuses the dialog with heading/subtitle/tag.
- Minimap: left-click toggles panel, right-click toggles silent, drag moves around the minimap (angle saved).

- [ ] Tests: OpenEditor(nil) → fill title/afk → Save adds a 13th reason; OpenEditor(id) prefilled, Save updates; blank title Save keeps dialog shown and adds nothing; Cancel changes nothing; settings editor changes tag and next group message uses it; minimap right-click flips `silent`; `/fvafk minimap` hides the button. Run → FAIL.
- [ ] Implement. Run → PASS. Commit.

### Task 6: In-game check

- [ ] User `/reload`s with ForgeAFK disabled. Checklist: `/fvafk` and `/afk` open the panel; add / edit / move / delete / reset; edits survive `/reload`; whisper yourself from an alt or ask a friend → custom auto-reply; group message in a party; delete active reason then I'm Back; no Lua errors (`/console scriptErrors 1`). Record results in `CLAUDE.md`.
