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

out(string.format("\n%d passed, %d failed", results.pass, results.fail))
return results.fail
