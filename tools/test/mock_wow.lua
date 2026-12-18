--[[
  Minimal fake WoW: Forever API for testing Forever AFK outside the game.
  Adapted from Forever Auto Roll's harness. Only what the addon touches is
  modelled; it proves logic and syntax, not that the real client behaves the same.

  Mock.Reset() builds a fresh world; Mock.LoadAddon() loads the .toc files into it.
]]

Mock = {}
local M = Mock

-- WoW's xpcall passes extra arguments to the function; stock Lua 5.1's drops them.
local rawXpcall = xpcall
xpcall = function(f, handler, ...)
    local n, args = select("#", ...), { ... }
    return rawXpcall(function() return f(unpack(args, 1, n)) end, handler)
end

------------------------------------------------------------------------
-- Widgets: any unknown method is a no-op, so UI code runs.
------------------------------------------------------------------------

local function noop() end

local Widget = {}
function Widget.SetScript(self, name, fn) self._scripts[name] = fn end
function Widget.GetScript(self, name) return self._scripts[name] end
function Widget.HookScript(self, name, fn)
    local old = self._scripts[name]
    self._scripts[name] = function(...) if old then old(...) end fn(...) end
end
function Widget.RegisterEvent(self, ev) self._events[ev] = true end
function Widget.UnregisterEvent(self, ev) self._events[ev] = nil end
function Widget.IsEventRegistered(self, ev) return self._events[ev] == true end
function Widget.SetText(self, t) self._text = t end
function Widget.GetText(self) return self._text end
function Widget.SetMaxLetters(self, n) self._maxLetters = n end
function Widget.GetMaxLetters(self) return self._maxLetters or 0 end
function Widget.SetChecked(self, v) self._checked = v and true or false end
function Widget.GetChecked(self) return self._checked end
function Widget.Enable(self) self._enabled = true end
function Widget.Disable(self) self._enabled = false end
function Widget.SetEnabled(self, v) self._enabled = v and true or false end
function Widget.IsEnabled(self) return self._enabled end
function Widget.Show(self)
    local was = self._shown
    self._shown = true
    local f = self._scripts.OnShow
    if f and not was then f(self) end
end
function Widget.Hide(self)
    local was = self._shown
    self._shown = false
    local f = self._scripts.OnHide
    if f and was then f(self) end
end
function Widget.SetShown(self, v) if v then self:Show() else self:Hide() end end
function Widget.IsShown(self) return self._shown end
-- Visible = shown and every parent shown.
function Widget.IsVisible(self)
    local w = self
    while w do
        if not w._shown then return false end
        w = w._parent
    end
    return true
end
function Widget.SetSize(self, w, h) self._width, self._height = w, h end
function Widget.SetHeight(self, h) self._height = h end
function Widget.SetWidth(self, w) self._width = w end
function Widget.GetHeight(self) return self._height or 0 end
function Widget.GetWidth(self) return self._width or 0 end
function Widget.SetScrollChild(self, child) self._scrollChild = child; child._parent = self end
function Widget.GetScrollChild(self) return self._scrollChild end
function Widget.SetVerticalScroll(self, v) self._vscroll = v end
function Widget.GetVerticalScroll(self) return self._vscroll or 0 end
function Widget.GetName(self) return self._name end
-- Anchors: only the first point is kept, which is all the tests read.
function Widget.ClearAllPoints(self) self._point = nil end
function Widget.SetPoint(self, point, rel, relPoint, x, y) self._point = { point, rel, relPoint, x, y } end
function Widget.GetPoint(self) if self._point then return unpack(self._point) end end
function Widget.GetParent(self) return self._parent end
function Widget.CreateFontString(self) return M.NewWidget("FontString", nil, self) end
function Widget.CreateTexture(self) return M.NewWidget("Texture", nil, self) end
function Widget.Click(self, button)
    if self._enabled == false then return end
    local f = self._scripts.OnClick
    if f then f(self, button or "LeftButton") end
end

-- Unknown Capitalized keys are widget methods (no-ops); lowercase keys are
-- addon fields, which read as nil like on a real frame.
local WidgetMeta = { __index = function(_, k)
    if Widget[k] then return Widget[k] end
    if type(k) == "string" and k:match("^%u") then return noop end
    return nil
end }

function M.NewWidget(kind, name, parent, template)
    local w = setmetatable({ _kind = kind, _name = name, _parent = parent, _template = template,
        _scripts = {}, _events = {}, _enabled = true, _shown = true }, WidgetMeta)
    M.frames[#M.frames + 1] = w
    if name then _G[name] = w end
    return w
end

------------------------------------------------------------------------
-- Driving the world
------------------------------------------------------------------------

function M.Fire(event, ...)
    for _, f in ipairs(M.frames) do
        if f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, ...) end
    end
end

-- Advance time by `seconds` in 0.1 s steps: runs OnUpdate scripts and moves time().
function M.Advance(seconds)
    local steps = math.max(1, math.floor(seconds / 0.1 + 0.5))
    for _ = 1, steps do
        M.now = M.now + 0.1
        M.clock = M.clock + 0.1
        for _, f in ipairs(M.frames) do
            local u = f._scripts.OnUpdate
            if u then u(f, 0.1) end
        end
    end
end

function M.Slash(msg) SlashCmdList["FOREVERAFK"](msg) end
-- What the chat frame does for "/afk <msg>": it calls the cached hash entry.
function M.AfkSlash(msg) hash_SlashCmdList["/AFK"](msg or "") end

function M.ChatText() return table.concat(M.chat, "\n") end
function M.ClearChat() M.chat = {} end

-- Messages sent to a chat type ("AFK", "PARTY", ...), in order.
function M.SentTo(chatType)
    local list = {}
    for _, s in ipairs(M.sent) do
        if s[2] == chatType then list[#list + 1] = s[1] end
    end
    return list
end

-- Accept the last StaticPopup shown, as clicking its first button would.
function M.AcceptPopup()
    local p = assert(M.lastPopup, "no popup shown")
    M.lastPopup = nil
    local dialog = StaticPopupDialogs[p.which]
    if dialog.OnAccept then dialog.OnAccept({ data = p.data }, p.data) end
end

------------------------------------------------------------------------
-- The world
------------------------------------------------------------------------

function M.Reset()
    -- Named frames from the last world are globals: remove them.
    for _, w in ipairs(M.frames or {}) do
        if w._name and _G[w._name] == w then _G[w._name] = nil end
    end
    M.frames, M.chat, M.sent = {}, {}, {}
    M.now = 1000
    M.clock = 1700000000
    M.group = nil           -- nil | "PARTY" | "RAID" | "INSTANCE_CHAT"
    M.lastPopup = nil
    M.nativeAfk = nil       -- args the original /afk handler got

    ForeverAFKDB = nil
    SlashCmdList = {}
    SLASH_FOREVERAFK1, SLASH_FOREVERAFK2 = nil, nil

    DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) M.chat[#M.chat + 1] = msg end }
    print = function(...)
        local t = {}
        for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
        M.chat[#M.chat + 1] = table.concat(t, " ")
    end

    CreateFrame = function(kind, name, parent, template) return M.NewWidget(kind, name, parent, template) end
    UIParent = M.NewWidget("Frame", "UIParent")
    Minimap = M.NewWidget("Minimap", "Minimap", UIParent)
    GameTooltip = M.NewWidget("GameTooltip", "GameTooltip", UIParent)
    UISpecialFrames = {}
    GetTime = function() return M.now end
    time = function() return math.floor(M.clock + 1e-6) end   -- 0.1 steps drift below whole seconds
    GetCursorPosition = function() return 0, 0 end
    C_AddOns = {
        GetAddOnMetadata = function(_, field) if field == "Version" then return "test" end end,
    }

    -- Chat
    -- The player's real AFK flag. An empty AFK message toggles it; a non-empty one turns it on.
    -- (The real PLAYER_FLAGS_CHANGED event arrives later; tests fire it themselves.)
    M.afk = false
    UnitIsAFK = function(unit) return unit == "player" and M.afk end
    C_ChatInfo = { SendChatMessage = function(msg, chatType)
        M.sent[#M.sent + 1] = { msg, chatType }
        if #msg > 255 then error("chat message over 255 bytes", 2) end
        if msg:find("[\r\n]") then error("newline in chat message", 2) end
        if chatType == "AFK" then
            if msg == "" then M.afk = not M.afk else M.afk = true end
        end
    end }
    SendChatMessage = nil
    LE_PARTY_CATEGORY_INSTANCE = 2
    IsInGroup = function(category)
        if category == LE_PARTY_CATEGORY_INSTANCE then return M.group == "INSTANCE_CHAT" end
        return M.group ~= nil
    end
    IsInRaid = function() return M.group == "RAID" end

    -- The client's own /afk command (a cached chat-frame slash handler).
    local native = function(msg) M.nativeAfk = { msg } end
    SlashCmdList.CHAT_AFK = native
    hash_SlashCmdList = { ["/AFK"] = native }

    -- Popups
    StaticPopupDialogs = {}
    StaticPopup_Show = function(which, text1, text2, data)
        M.lastPopup = { which = which, text1 = text1, data = data }
        return {}
    end
    StaticPopup_Hide = noop
    YES, NO, OKAY, CANCEL, ACCEPT = "Yes", "No", "Okay", "Cancel", "Accept"
end

------------------------------------------------------------------------
-- Loading the addon (files in .toc order, with `...` = name, ns)
------------------------------------------------------------------------

function M.LoadAddon(dir)
    local toc = assert(io.open(dir .. "/ForeverAFK.toc", "r"))
    local files = {}
    for line in toc:lines() do
        line = line:gsub("\r", "")
        if line ~= "" and not line:match("^#") then files[#files + 1] = line end
    end
    toc:close()
    M.ns = {}
    M.globalWrites = {}
    for _, file in ipairs(files) do
        local f = assert(io.open(dir .. "/" .. file:gsub("\\", "/"), "rb"))
        local src = f:read("*a")
        f:close()
        if src:sub(1, 3) == "\239\187\191" then error(file .. " starts with a UTF-8 BOM", 0) end
        local chunk, err = loadstring(src, "@" .. file)
        if not chunk then error("syntax error: " .. err, 0) end
        -- Run the file with a proxy as its globals, so every global it assigns is recorded in
        -- M.globalWrites (rewriting a Blizzard global, even to the same value, taints it in game).
        setfenv(chunk, setmetatable({}, {
            __index = _G,
            __newindex = function(_, k, v) M.globalWrites[k] = true; rawset(_G, k, v) end,
        }))
        chunk("ForeverAFK", M.ns)
    end
    return files
end

-- Reset, load, and run the login events, as the game does.
function M.Boot(dir, before)
    M.Reset()
    if before then before() end
    M.LoadAddon(dir)
    M.Fire("ADDON_LOADED", "ForeverAFK")
    M.Fire("PLAYER_LOGIN")
    M.Fire("PLAYER_ENTERING_WORLD", true, false)
    M.ClearChat()
    M.sent = {}
end
