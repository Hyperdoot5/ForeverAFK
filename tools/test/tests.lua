--[[
  Tests for Forever AFK against the fake client in mock_wow.lua.
  Run with: py -I tools/test/run_tests.py   (from the addon folder)
]]

local out = print   -- the mock replaces print to capture chat
local DIR = ADDON_DIR
local M = Mock

local results = { pass = 0, fail = 0, failures = {} }

local function test(name, fn)
    local ok, err = xpcall(fn, function(e) return tostring(e) .. "\n" .. debug.traceback("", 2) end)
    if ok then
        results.pass = results.pass + 1
        out("  ok    " .. name)
    else
        results.fail = results.fail + 1
        results.failures[#results.failures + 1] = name
        out("  FAIL  " .. name .. "\n        " .. err:gsub("\n", "\n        "))
        out("        chat was:\n          " .. table.concat(M.chat or {}, "\n          "))
    end
end

local function eq(a, b, what)
    if a ~= b then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end
local function contains(text, needle, what)
    if not tostring(text):find(needle, 1, true) then
        error((what or "text") .. " should contain \"" .. needle .. "\", got \"" .. tostring(text) .. "\"", 2)
    end
end
local function noErrors()
    local t = M.ChatText()
    if t:lower():find("error", 1, true) then error("an error was printed to chat:\n" .. t, 2) end
end

local function boot(before) M.Boot(DIR, before) end

out("Loading")
test("addon files load without syntax errors", function()
    M.Reset()
    local files = M.LoadAddon(DIR)
    eq(#files, 5, "files in .toc")
end)

-- Load the files and set up saved data only (no login events).
local function data(saved)
    M.Reset()
    ForeverAFKDB = saved
    M.LoadAddon(DIR)
    local A = M.ns.ForeverAFK
    A:InitDB()
    return A
end
local function titles(A)
    local t = {}
    for i, r in ipairs(A.db.reasons) do t[i] = r.title end
    return table.concat(t, ",")
end

out("Saved list")
test("fresh install has the 12 neutral defaults, each with an id", function()
    local A = data(nil)
    eq(#A.db.reasons, 12, "reasons")
    eq(A.db.reasons[1].title, "BRB")
    eq(A.db.reasons[12].title, "Done for the night")
    local seen = {}
    for _, r in ipairs(A.db.reasons) do
        eq(type(r.id), "string", "id")
        eq(seen[r.id], nil, "duplicate id " .. r.id)
        seen[r.id] = true
        for _, k in ipairs({ "title", "desc", "afk", "group", "back" }) do
            eq(type(r[k]), "string", k)
            if r[k]:lower():find("dad", 1, true) then error("default mentions dad: " .. r[k]) end
        end
    end
    eq(ForeverAFKDB, A.db, "saved variable")
    eq(A.db.tag, "[AFK]"); eq(A.db.heading, "FOREVER AFK"); eq(A.db.subtitle, "Be right back.")
    eq(A.db.silent, false); eq(A.db.minimapHidden, false)
    eq(A.db.session.active, false)
end)
test("add, update and delete a reason", function()
    local A = data(nil)
    local r = A:AddReason({ title = "  Lunch  ", desc = "Eating", afk = "At lunch.", group = "Lunch, brb", back = "Fed." })
    eq(#A.db.reasons, 13); eq(A.db.reasons[13], r)
    eq(r.title, "Lunch", "trimmed title")
    eq(A:GetReason(r.id), r)
    local _, index = A:GetReason(r.id); eq(index, 13, "index")
    eq(A:UpdateReason(r.id, { title = "Long lunch", afk = "Out for a while." }), true)
    eq(r.title, "Long lunch"); eq(r.afk, "Out for a while."); eq(r.desc, "Eating", "untouched field kept")
    eq(A:DeleteReason(r.id), true)
    eq(#A.db.reasons, 12); eq(A:GetReason(r.id), nil)
    eq(A:DeleteReason("nope"), false); eq(A:UpdateReason("nope", { title = "x" }), false)
end)
test("new ids never repeat, even after deletes", function()
    local A = data(nil)
    local a = A:AddReason({ title = "A" })
    A:DeleteReason(a.id)
    local b = A:AddReason({ title = "B" })
    if a.id == b.id then error("id reused: " .. a.id) end
end)
test("blank title becomes Untitled; long messages are cut to 255", function()
    local A = data(nil)
    local r = A:AddReason({ title = "   ", afk = string.rep("x", 300), group = string.rep("y", 256), back = "ok" })
    eq(r.title, "Untitled"); eq(#r.afk, 255); eq(#r.group, 255); eq(r.back, "ok"); eq(r.desc, "")
    A:UpdateReason(r.id, { title = "" })
    eq(r.title, "Untitled", "update with blank title")
end)
test("move up/down swaps; first-up and last-down do nothing", function()
    local A = data(nil)
    local first, second, last = A.db.reasons[1], A.db.reasons[2], A.db.reasons[12]
    eq(A:MoveReason(second.id, -1), true)
    eq(A.db.reasons[1], second); eq(A.db.reasons[2], first)
    local before = titles(A)
    eq(A:MoveReason(second.id, -1), false, "first up")
    eq(A:MoveReason(last.id, 1), false, "last down")
    eq(titles(A), before, "order unchanged")
    eq(A:MoveReason(first.id, 1), true)
    eq(A.db.reasons[3], first)
end)
test("reset restores the defaults and keeps the other settings", function()
    local A = data(nil)
    A.db.tag = "[brb]"; A.db.heading = "MY AFK"; A.db.silent = true
    A:DeleteReason(A.db.reasons[1].id)
    A:AddReason({ title = "Custom" })
    A:ResetDefaults()
    eq(#A.db.reasons, 12); eq(A.db.reasons[1].title, "BRB")
    eq(A.db.tag, "[brb]"); eq(A.db.heading, "MY AFK"); eq(A.db.silent, true)
end)
test("damaged saved data is cleaned up on load", function()
    local A = data({
        reasons = { "junk", { title = "Keep", id = "r1" }, { id = "r1", afk = 5 }, { title = "No id" } },
        nextId = "bad", tag = 7, silent = "yes", session = "bad",
    })
    eq(#A.db.reasons, 3, "junk entry dropped")
    eq(A.db.reasons[1].title, "Keep"); eq(A.db.reasons[1].desc, "")
    eq(A.db.reasons[2].title, "Untitled"); eq(A.db.reasons[2].afk, "")
    local ids = {}
    for _, r in ipairs(A.db.reasons) do
        eq(type(r.id), "string"); eq(ids[r.id], nil, "duplicate id"); ids[r.id] = true
    end
    eq(A.db.tag, "[AFK]"); eq(A.db.silent, false); eq(A.db.session.active, false)
    local r = A:AddReason({ title = "New" })
    eq(ids[r.id], nil, "new id clashes with an old one")
end)
test("a saved empty list stays empty (not refilled with defaults)", function()
    local A = data({ reasons = {} })
    eq(#A.db.reasons, 0)
end)

-- Boot with login events; returns the addon table.
local function login(before)
    boot(before)
    return M.ns.ForeverAFK
end
local function byTitle(A, title)
    for _, r in ipairs(A.db.reasons) do if r.title == title then return r end end
end
local function last(list) return list[#list] end

out("Going AFK and coming back")
test("login registers slash commands and takes over bare /afk", function()
    local A = login()
    eq(type(SlashCmdList.FOREVERAFK), "function")
    eq(SLASH_FOREVERAFK1, "/fvafk"); eq(SLASH_FOREVERAFK2, "/foreverafk")
    if hash_SlashCmdList["/AFK"] == nil then error("hash entry cleared") end
    eq(hash_SlashCmdList["/AFK"], SlashCmdList.CHAT_AFK, "both point at the wrapper")
    eq(A.db, ForeverAFKDB)
end)
test("going AFK in a party sets the AFK reply and tells the party", function()
    local A = login(); M.group = "PARTY"
    local brb = byTitle(A, "BRB")
    A:Activate(brb.id)
    eq(#M.SentTo("AFK"), 1); eq(M.SentTo("AFK")[1], "Away for a moment, back soon.")
    eq(#M.SentTo("PARTY"), 1); eq(M.SentTo("PARTY")[1], "[AFK] BRB, back in a minute.")
    eq(A.db.session.active, true); eq(A.db.session.reasonId, brb.id)
end)
test("raid and instance groups use their own channel", function()
    local A = login(); M.group = "RAID"
    A:Activate(A.db.reasons[1].id)
    eq(#M.SentTo("RAID"), 1)
    A = login(); M.group = "INSTANCE_CHAT"
    A:Activate(A.db.reasons[1].id)
    eq(#M.SentTo("INSTANCE_CHAT"), 1)
end)
test("solo: only the AFK reply is set", function()
    local A = login()
    A:Activate(A.db.reasons[1].id)
    eq(#M.sent, 1); eq(M.sent[1][2], "AFK")
end)
test("silent mode: no party message", function()
    local A = login(); M.group = "PARTY"; A.db.silent = true
    A:Activate(A.db.reasons[1].id)
    eq(#M.SentTo("PARTY"), 0); eq(#M.SentTo("AFK"), 1)
end)
test("coming back clears AFK and tells the party how long it took", function()
    local A = login(); M.group = "PARTY"
    A:Activate(byTitle(A, "BRB").id)
    M.clock = M.clock + 65
    A:Return()
    eq(last(M.SentTo("AFK")), "", "AFK cleared")
    eq(last(M.SentTo("PARTY")), "[AFK] Back. Back after 01:05!")
    eq(A.db.session.active, false)
end)
test("deleting the active reason: coming back still works with its back message", function()
    local A = login(); M.group = "PARTY"
    local r = byTitle(A, "Phone call")
    A:Activate(r.id)
    A:DeleteReason(r.id)
    A:Return()
    eq(last(M.SentTo("PARTY")), "[AFK] Off the phone. Back after 00:00!")
    eq(A.db.session.active, false)
end)
test("empty group and back messages send nothing to the group", function()
    local A = login(); M.group = "PARTY"
    local r = A:AddReason({ title = "Quiet", afk = "away" })
    A:Activate(r.id)
    eq(#M.SentTo("PARTY"), 0, "on going AFK")
    A:Return()
    eq(#M.SentTo("PARTY"), 0, "on return")
end)
test("empty chat tag: message without a leading space", function()
    local A = login(); M.group = "PARTY"; A.db.tag = ""
    A:Activate(byTitle(A, "BRB").id)
    eq(M.SentTo("PARTY")[1], "BRB, back in a minute.")
end)
test("going AFK twice is refused; coming back twice sends nothing", function()
    local A = login()
    A:Activate(A.db.reasons[1].id)
    A:Activate(A.db.reasons[2].id)
    eq(#M.SentTo("AFK"), 1)
    contains(M.ChatText(), "already AFK")
    A:Return(); M.sent = {}
    A:Return()
    eq(#M.sent, 0)
end)
test("silent turned on while AFK: coming back isn't announced", function()
    local A = login(); M.group = "PARTY"
    A:Activate(A.db.reasons[1].id)
    A:SetSilent(true)
    A:Return()
    eq(#M.SentTo("PARTY"), 1, "only the going-AFK message")
end)
test("time format", function()
    local A = login()
    eq(A:FormatTime(65), "01:05"); eq(A:FormatTime(3725), "1:02:05"); eq(A:FormatTime(0), "00:00")
end)
test("an AFK session survives /reload; a broken one is cleared", function()
    local A = login(function() M.afk = true; ForeverAFKDB = { session = { active = true, reasonId = "r1", title = "BRB",
        back = "Back.", startedAt = M.clock - 30 } } end)
    eq(A.db.session.active, true); eq(A:Elapsed(), 30)
    A = login(function() ForeverAFKDB = { session = { active = true, startedAt = M.clock + 500 } } end)
    eq(A.db.session.active, false, "future start time")
end)

out("Staying in step with the real AFK flag (review fix 1)")
local function savedSession() return { session = { active = true, reasonId = "r1", title = "BRB",
    back = "Back.", startedAt = M.clock - 30, announced = true } } end
test("after a relog (flag off) the old session is dropped, not toggled", function()
    local A = login(function() M.afk = false; ForeverAFKDB = savedSession() end)
    eq(A.db.session.active, false, "session cleared")
    eq(M.afk, false, "still not AFK")
    eq(#M.sent, 0, "nothing sent")
end)
test("coming back when the flag is already off doesn't turn AFK on", function()
    local A = login(); M.group = "PARTY"
    A:Activate(A.db.reasons[1].id)
    M.afk = false   -- cleared some other way, event not seen yet
    A:Return()
    eq(M.afk, false, "not flagged AFK")
    eq(#M.SentTo("AFK"), 1, "only the going-AFK message")
    eq(A.db.session.active, false)
end)
test("going AFK while already auto-AFK ends up AFK with our message", function()
    local A = login(); M.afk = true
    A:Activate(A.db.reasons[1].id)
    eq(M.afk, true)
    eq(last(M.SentTo("AFK")), "Away for a moment, back soon.")
end)
test("a reason with no AFK message still marks you AFK", function()
    local A = login()
    local r = A:AddReason({ title = "Blank" })
    A:Activate(r.id)
    eq(M.afk, true)
end)
test("clearing AFK another way ends the session quietly", function()
    local A = login(); M.group = "PARTY"
    A:Activate(A.db.reasons[1].id)
    M.Advance(5)   -- past the short grace window after going AFK
    M.afk = false
    M.Fire("PLAYER_FLAGS_CHANGED", "player")
    eq(A.db.session.active, false)
    eq(#M.SentTo("PARTY"), 1, "no back message")
end)
test("the brief 'not AFK' while switching from auto-AFK doesn't end the session", function()
    local A = login(); M.afk = true
    A:Activate(A.db.reasons[1].id)
    M.afk = false; M.Fire("PLAYER_FLAGS_CHANGED", "player")   -- the clear, seen a moment later
    eq(A.db.session.active, true, "kept during the switch")
    M.afk = true
    M.Advance(5)
    M.afk = false; M.Fire("PLAYER_FLAGS_CHANGED", "player")
    eq(A.db.session.active, false, "a later clear still ends it")
end)
test("the flag event while still AFK keeps the session", function()
    local A = login()
    A:Activate(A.db.reasons[1].id)
    M.Fire("PLAYER_FLAGS_CHANGED", "player")
    eq(A.db.session.active, true)
end)

out("Chat limits (review fix 2)")
test("line breaks in messages become spaces", function()
    local A = login(); M.group = "PARTY"
    local r = A:AddReason({ title = "Multi", afk = "line one\nline two", group = "a\r\nb", back = "c\nd" })
    eq(r.afk, "line one line two"); eq(r.group, "a b"); eq(r.back, "c d")
    A:Activate(r.id); A:Return()
    noErrors()
end)
test("tag plus a 255-character group message is cut to 255 bytes", function()
    local A = login(); M.group = "PARTY"; A.db.tag = "[a long chat tag]"
    local r = A:AddReason({ title = "Long", afk = "x", group = string.rep("g", 255), back = string.rep("b", 255) })
    A:Activate(r.id)
    local sent = M.SentTo("PARTY")[1]
    eq(#sent, 255); contains(sent, "[a long chat tag] ggg")
    A:Return()
    local back = last(M.SentTo("PARTY"))
    if #back > 255 then error("back message " .. #back .. " bytes") end
    contains(back, "Back after 00:00!")
end)
test("long accented text is cut on a whole character", function()
    local A = login()
    local r = A:AddReason({ title = "Acc", afk = string.rep("\195\169", 200) })   -- 200 x "é" = 400 bytes
    if #r.afk > 255 then error("afk is " .. #r.afk .. " bytes") end
    eq(#r.afk % 2, 0, "no half character")
    A:Activate(r.id)
    noErrors()
end)

out("Slash commands")
test("/fvafk <title> goes AFK with that reason, any case", function()
    local A = login()
    M.Slash("brb")
    eq(A.db.session.title, "BRB")
    A:Return()
    M.Slash("  PHONE call ")
    eq(A.db.session.title, "Phone call")
end)
test("/fvafk back and /fvafk silent", function()
    local A = login()
    M.Slash("brb"); M.Slash("back")
    eq(A.db.session.active, false)
    M.Slash("silent"); eq(A.db.silent, true)
    M.Slash("silent"); eq(A.db.silent, false)
end)
test("bare /afk opens the panel; /afk <message> uses the game's own /afk", function()
    local A = login()
    local opened = 0
    A.Open = function() opened = opened + 1 end
    M.AfkSlash("")
    eq(opened, 1); eq(M.nativeAfk, nil)
    M.AfkSlash("lunch")
    eq(opened, 1); eq(M.nativeAfk[1], "lunch")
end)
test("/fvafk reset asks first, then restores the defaults", function()
    local A = login()
    A:DeleteReason(A.db.reasons[1].id)
    M.Slash("reset")
    eq(#A.db.reasons, 11, "nothing changes before confirming")
    M.AcceptPopup()
    eq(#A.db.reasons, 12)
end)
test("/fvafk help lists the commands without errors", function()
    login()
    M.Slash("help")
    contains(M.ChatText(), "/fvafk")
end)

local function row(i) return _G["ForeverAFKRow" .. i] end
local function rowShown(i) return row(i) ~= nil and row(i):IsShown() end

out("Panel")
test("bare /afk and /fvafk open the panel", function()
    login()
    eq(ForeverAFKPanel:IsShown(), false, "hidden at login")
    M.AfkSlash("")
    eq(ForeverAFKPanel:IsShown(), true, "/afk opens")
    M.Slash("")
    eq(ForeverAFKPanel:IsShown(), false, "/fvafk toggles closed")
    noErrors()
end)
test("the list shows one row per reason, in order", function()
    local A = login(); A:Open()
    eq(row(1).titleText:GetText(), "BRB"); eq(row(1).descText:GetText(), "Back in a minute")
    eq(row(12).titleText:GetText(), "Done for the night")
    eq(rowShown(12), true); eq(rowShown(13), false)
    A:AddReason({ title = "Lunch" }); A:RefreshUI()
    eq(rowShown(13), true); eq(row(13).titleText:GetText(), "Lunch")
end)
test("clicking a row goes AFK; rows are disabled while AFK", function()
    local A = login(); A:Open()
    row(1):Click()
    eq(A.db.session.title, "BRB")
    eq(row(2):IsEnabled(), false)
    ForeverAFKBackButton:Click()
    eq(A.db.session.active, false)
    eq(row(2):IsEnabled(), true)
end)
test("the timer counts while AFK", function()
    local A = login(); A:Open()
    row(1):Click()
    M.Advance(5.5)   -- the panel redraws every 0.5 s
    eq(A.timerText:GetText(), "00:05")
end)
test("silent button toggles Silent Mode", function()
    local A = login(); A:Open()
    ForeverAFKSilentButton:Click(); eq(A.db.silent, true)
    ForeverAFKSilentButton:Click(); eq(A.db.silent, false)
end)
test("edit mode: rows don't go AFK and show their edit buttons", function()
    local A = login(); A:Open()
    eq(row(1).edit:IsShown(), false, "edit buttons hidden normally")
    eq(ForeverAFKNewButton:IsShown(), false)
    ForeverAFKEditButton:Click()
    eq(A.editMode, true)
    row(1):Click()
    eq(A.db.session.active, false, "no AFK in edit mode")
    eq(row(1).edit:IsShown(), true); eq(row(1).delete:IsShown(), true)
    eq(ForeverAFKNewButton:IsShown(), true); eq(ForeverAFKResetButton:IsShown(), true)
    ForeverAFKEditButton:Click()
    eq(A.editMode, false); eq(row(1).edit:IsShown(), false)
end)
test("edit mode: up/down buttons reorder the list", function()
    local A = login(); A:Open(); A:SetEditMode(true)
    row(2).up:Click()
    eq(row(1).titleText:GetText(), "Phone call"); eq(row(2).titleText:GetText(), "BRB")
    row(1).down:Click()
    eq(row(1).titleText:GetText(), "BRB")
end)
test("edit mode: delete asks, then removes the row", function()
    local A = login(); A:Open(); A:SetEditMode(true)
    row(1).delete:Click()
    eq(#A.db.reasons, 12, "not before confirming")
    eq(M.lastPopup.which, "FOREVERAFK_DELETE"); eq(M.lastPopup.text1, "BRB")
    M.AcceptPopup()
    eq(#A.db.reasons, 11)
    eq(row(1).titleText:GetText(), "Phone call"); eq(rowShown(12), false)
end)
test("an empty list shows a hint instead of rows", function()
    local A = login(); A:Open()
    eq(A.emptyText:IsShown(), false)
    while #A.db.reasons > 0 do A:DeleteReason(A.db.reasons[1].id) end
    A:RefreshUI()
    eq(A.emptyText:IsShown(), true); contains(A.emptyText:GetText(), "No reasons yet")
    eq(rowShown(1), false)
    noErrors()
end)
test("heading and subtitle come from the settings", function()
    local A = login(); A:Open()
    eq(A.headingText:GetText(), "FOREVER AFK")
    A.db.heading = "MY AFK"; A.db.subtitle = "Gone fishing"; A:RefreshUI()
    eq(A.headingText:GetText(), "MY AFK"); eq(A.subtitleText:GetText(), "Gone fishing")
end)
test("/fvafk edit opens the panel in edit mode", function()
    local A = login()
    M.Slash("edit")
    eq(ForeverAFKPanel:IsShown(), true); eq(A.editMode, true)
end)

local function box(name) return _G["ForeverAFKEditor_" .. name] end
local function setBox(name, text) box(name):SetText(text) end

out("Editing reasons")
test("+ New reason opens an empty editor; Save adds the reason", function()
    local A = login(); A:Open(); A:SetEditMode(true)
    ForeverAFKNewButton:Click()
    eq(ForeverAFKEditor:IsShown(), true)
    eq(box("title"):GetText(), "")
    setBox("title", "Lunch"); setBox("desc", "Eating"); setBox("afk", "At lunch.")
    setBox("group", "Lunch, brb"); setBox("back", "Fed.")
    ForeverAFKEditorSave:Click()
    eq(ForeverAFKEditor:IsShown(), false)
    eq(#A.db.reasons, 13)
    local r = A.db.reasons[13]
    eq(r.title, "Lunch"); eq(r.desc, "Eating"); eq(r.afk, "At lunch."); eq(r.group, "Lunch, brb"); eq(r.back, "Fed.")
    eq(row(13).titleText:GetText(), "Lunch", "list refreshed")
end)
test("the edit button opens the editor filled in; Save updates the reason", function()
    local A = login(); A:Open(); A:SetEditMode(true)
    row(1).edit:Click()
    eq(box("title"):GetText(), "BRB"); eq(box("afk"):GetText(), "Away for a moment, back soon.")
    setBox("title", "Be right back"); setBox("afk", "One sec.")
    ForeverAFKEditorSave:Click()
    eq(#A.db.reasons, 12)
    eq(A.db.reasons[1].title, "Be right back"); eq(A.db.reasons[1].afk, "One sec.")
    eq(A.db.reasons[1].back, "Back.", "untouched text kept")
    eq(row(1).titleText:GetText(), "Be right back")
end)
test("clicking a row in edit mode opens its editor", function()
    local A = login(); A:Open(); A:SetEditMode(true)
    row(2):Click()
    eq(ForeverAFKEditor:IsShown(), true); eq(box("title"):GetText(), "Phone call")
end)
test("Save with a blank title shows an error and keeps the editor open", function()
    local A = login(); A:Open(); A:SetEditMode(true)
    A:OpenEditor(nil)
    setBox("title", "   "); setBox("afk", "x")
    ForeverAFKEditorSave:Click()
    eq(ForeverAFKEditor:IsShown(), true); eq(#A.db.reasons, 12)
    eq(A.editorError:IsShown(), true); contains(A.editorError:GetText(), "title")
end)
test("Cancel changes nothing", function()
    local A = login(); A:OpenEditor(A.db.reasons[1].id)
    setBox("title", "Changed")
    ForeverAFKEditorCancel:Click()
    eq(ForeverAFKEditor:IsShown(), false); eq(A.db.reasons[1].title, "BRB")
end)
test("message boxes allow 255 characters; the editor closes with Escape", function()
    local A = login(); A:OpenEditor(nil)
    eq(box("afk"):GetMaxLetters(), 255); eq(box("group"):GetMaxLetters(), 255); eq(box("back"):GetMaxLetters(), 255)
    local found = false
    for _, name in ipairs(UISpecialFrames) do if name == "ForeverAFKEditor" then found = true end end
    eq(found, true, "in UISpecialFrames")
end)
test("saving a reason that was deleted meanwhile adds nothing and doesn't error", function()
    local A = login(); A:Open()
    local id = A.db.reasons[1].id
    A:OpenEditor(id)
    A:DeleteReason(id)
    ForeverAFKEditorSave:Click()
    eq(#A.db.reasons, 11); eq(ForeverAFKEditor:IsShown(), false)
    noErrors()
end)
test("Settings edits the heading, subtitle and chat tag", function()
    local A = login(); A:Open(); A:SetEditMode(true); M.group = "PARTY"
    ForeverAFKSettingsButton:Click()
    eq(ForeverAFKSettings:IsShown(), true)
    eq(ForeverAFKSettings_tag:GetText(), "[AFK]")
    ForeverAFKSettings_heading:SetText("MY AFK"); ForeverAFKSettings_subtitle:SetText("Gone")
    ForeverAFKSettings_tag:SetText("[away]")
    ForeverAFKSettingsSave:Click()
    eq(ForeverAFKSettings:IsShown(), false)
    eq(A.headingText:GetText(), "MY AFK"); eq(A.subtitleText:GetText(), "Gone")
    A:Activate(A.db.reasons[1].id)
    eq(M.SentTo("PARTY")[1], "[away] BRB, back in a minute.")
end)
test("Settings: a blank heading falls back to the default; blank tag means no tag", function()
    local A = login(); A:OpenSettingsEditor()
    ForeverAFKSettings_heading:SetText(" "); ForeverAFKSettings_tag:SetText("")
    ForeverAFKSettingsSave:Click()
    eq(A.db.heading, "FOREVER AFK"); eq(A.db.tag, "")
end)

test("message boxes are normal-sized and scroll", function()
    local A = login(); A:OpenEditor(A.db.reasons[1].id)
    for _, key in ipairs({ "afk", "group", "back" }) do
        local scroll = box(key):GetParent()
        eq(scroll._kind, "ScrollFrame", key .. " box parent")
        eq(scroll._template, "UIPanelScrollFrameTemplate", key .. " scroll template")
        if scroll:GetHeight() > 50 then error(key .. " box is " .. scroll:GetHeight() .. " px tall") end
    end
    eq(box("title"):GetParent()._kind ~= "ScrollFrame", true, "title stays one line")
end)
test("typing past the bottom of a message box scrolls to the cursor", function()
    local A = login(); A:OpenEditor(nil)
    local b = box("afk")
    local scroll = b:GetParent()
    local h = scroll:GetHeight()
    b:GetScript("OnCursorChanged")(b, 0, -(h + 20), 2, 14)    -- cursor line below the view
    eq(scroll:GetVerticalScroll(), h + 34 - h, "scrolled down to show the cursor")
    b:GetScript("OnCursorChanged")(b, 0, 0, 2, 14)            -- back at the top
    eq(scroll:GetVerticalScroll(), 0, "scrolled back up")
end)

out("Minimap button")
test("left-click toggles the panel, right-click toggles Silent Mode", function()
    local A = login()
    ForeverAFKMinimapButton:Click("LeftButton"); eq(ForeverAFKPanel:IsShown(), true)
    ForeverAFKMinimapButton:Click("LeftButton"); eq(ForeverAFKPanel:IsShown(), false)
    ForeverAFKMinimapButton:Click("RightButton"); eq(A.db.silent, true)
end)
test("clicking the button doesn't move it back after another addon placed it", function()
    login()
    local b = ForeverAFKMinimapButton
    eq(b:GetPoint(), "CENTER", "starts on the minimap ring")
    -- A minimap addon (e.g. EllesmereUI with the button ungrouped) puts it in its own spot.
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", Minimap, "TOPLEFT", 4, -4)
    b:Click("LeftButton"); b:Click("LeftButton"); b:Click("RightButton")
    M.Slash("silent")
    local point, _, _, x, y = b:GetPoint()
    eq(point, "TOPLEFT", "anchor point"); eq(x, 4, "x"); eq(y, -4, "y")
end)
test("/fvafk minimap hides and shows the button", function()
    local A = login()
    eq(ForeverAFKMinimapButton:IsShown(), true)
    M.Slash("minimap"); eq(ForeverAFKMinimapButton:IsShown(), false); eq(A.db.minimapHidden, true)
    M.Slash("minimap"); eq(ForeverAFKMinimapButton:IsShown(), true)
end)
test("a hidden minimap button stays hidden after /reload", function()
    login(function() ForeverAFKDB = { minimapHidden = true } end)
    eq(ForeverAFKMinimapButton:IsShown(), false)
end)

out("Taint")
test("the addon assigns no Blizzard globals (a tainted StaticPopupDialogs broke the Esc menu)", function()
    login()
    M.Slash(""); M.Slash("edit"); M.Slash("brb"); M.Slash("back")
    local own = { ForeverAFKDB = true, SLASH_FOREVERAFK1 = true, SLASH_FOREVERAFK2 = true }
    local bad = {}
    for k in pairs(M.globalWrites) do
        if not own[k] then bad[#bad + 1] = tostring(k) end
    end
    table.sort(bad)
    eq(table.concat(bad, ", "), "", "Blizzard globals assigned")
end)

out(string.format("\n%d passed, %d failed", results.pass, results.fail))
return results.fail
