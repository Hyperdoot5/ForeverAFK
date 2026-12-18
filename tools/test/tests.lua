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

out(string.format("\n%d passed, %d failed", results.pass, results.fail))
return results.fail
