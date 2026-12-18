local addonName, ns = ...
local A = ns.ForeverAFK

A.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")) or "1.0.0"

function A:Print(message)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cffd5af67Forever AFK|r  " .. tostring(message))
    end
end

function A:FormatTime(seconds)
    local value = math.max(0, math.floor(seconds or 0))
    local hours = math.floor(value / 3600)
    local minutes = math.floor((value % 3600) / 60)
    local secs = value % 60
    if hours > 0 then
        return string.format("%d:%02d:%02d", hours, minutes, secs)
    end
    return string.format("%02d:%02d", minutes, secs)
end

function A:Elapsed()
    local session = self.db and self.db.session
    if not session or not session.active or type(session.startedAt) ~= "number" then return 0 end
    return math.max(0, time() - session.startedAt)
end

function A:IsAFK()
    return self.db and self.db.session and self.db.session.active == true
end

function A:GroupChannel()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
        return "INSTANCE_CHAT"
    end
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
    return nil
end

-- The chat tag in front of group messages; no tag means no leading space.
function A:Tagged(text)
    if text == nil or text == "" then return nil end
    local tag = self.db.tag or ""
    if tag == "" then return text end
    return tag .. " " .. text
end

-- The player's real AFK flag: true / false, or nil if the client can't tell us.
function A:FlaggedAFK()
    if type(UnitIsAFK) ~= "function" then return nil end
    return UnitIsAFK("player") and true or false
end

function A:SendChat(message, chatType)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if type(send) ~= "function" then
        self:Print("Chat isn't available. The timer still works.")
        return false
    end
    message = self.Utf8Cut(message, self.MAX_CHAT)
    -- Only ever called from the player's own click or slash command.
    local ok = pcall(send, message, chatType)
    if not ok then self:Print("The game blocked that chat message. The timer still works.") end
    return ok
end

function A:Activate(id)
    local reason = self:GetReason(id)
    if not reason then
        self:Print("That reason doesn't exist any more.")
        return
    end
    if self:IsAFK() then
        self:Print("You're already AFK. Click I'm back first.")
        return
    end

    -- An empty AFK message toggles the flag, so if the game already has us AFK
    -- (auto-AFK, or the native /afk), clear it first; then set ours. The flag
    -- events from that switch arrive late: ignore "not AFK" for a moment.
    self.ignoreFlagsUntil = (GetTime and GetTime() or 0) + 3
    if self:FlaggedAFK() then self:SendChat("", "AFK") end

    local session = {
        active = true, reasonId = reason.id, title = reason.title, back = reason.back,
        startedAt = time(), announced = false,
    }
    self.db.session = session

    -- WoW itself auto-replies to whispers with this text while we're AFK.
    self:SendChat(reason.afk, "AFK")
    local channel = self:GroupChannel()
    local message = self:Tagged(reason.group)
    if channel and message and not self.db.silent then
        session.announced = self:SendChat(message, channel)
    end
    self:RefreshUI()
    self:Print(reason.title .. ": you're AFK.")
end

function A:Return()
    if not self:IsAFK() then
        self:Print("You're not AFK.")
        return
    end
    local session = self.db.session
    local elapsed = self:FormatTime(self:Elapsed())
    local announce = session.announced and not self.db.silent
    self.db.session = { active = false }
    -- Only toggle if we're really still AFK; otherwise it would turn AFK back on.
    if self:FlaggedAFK() ~= false then self:SendChat("", "AFK") end

    local channel = announce and self:GroupChannel()
    local message = self:Tagged(session.back)
    if channel and message then
        local suffix = " Back after " .. elapsed .. "!"
        self:SendChat(self.Utf8Cut(message, self.MAX_CHAT - #suffix) .. suffix, channel)
    end
    self:RefreshUI()
    self:Print("Welcome back! You were away for " .. elapsed .. ".")
end

function A:SetSilent(enabled)
    self.db.silent = enabled and true or false
    self:RefreshUI()
    self:Print(self.db.silent and "Silent Mode on: no party or raid messages."
        or "Silent Mode off: party and raid will be told.")
end

function A:ToggleSilent() self:SetSilent(not self.db.silent) end

function A:SetMinimapHidden(hidden)
    self.db.minimapHidden = hidden and true or false
    self:RefreshUI()
    self:Print(self.db.minimapHidden and "Minimap button hidden. /fvafk minimap brings it back."
        or "Minimap button shown.")
end

function A:Open()
    if not self.frame then return end
    self.frame:Show()
    self:RefreshUI()
end

function A:Toggle()
    if not self.frame then return end
    if self.frame:IsShown() then self.frame:Hide() else self:Open() end
end

function A:RefreshUI()
    if self.RebuildList then self:RebuildList() end
    if self.UpdatePanel then self:UpdatePanel() end
    if self.UpdateMinimap then self:UpdateMinimap() end
end

function A:FindByTitle(text)
    local wanted = text:lower()
    for _, reason in ipairs(self.db.reasons) do
        if reason.title:lower() == wanted then return reason end
    end
end

function A:ConfirmReset()
    StaticPopup_Show("FOREVERAFK_RESET")
end

local function SetupPopups()
    -- Only add our own entries: assigning the StaticPopupDialogs global itself (even to the same
    -- table) taints it, and Blizzard's Esc handler then can't call protected functions (logout).
    StaticPopupDialogs.FOREVERAFK_RESET = {
        text = "Reset the Forever AFK list to the default reasons? Your own reasons will be lost.",
        button1 = YES, button2 = NO,
        OnAccept = function()
            A:ResetDefaults()
            A:RefreshUI()
            A:Print("List reset to the defaults.")
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopupDialogs.FOREVERAFK_DELETE = {
        text = "Delete the reason \"%s\"?",
        button1 = YES, button2 = NO,
        OnAccept = function(_, id)
            A:DeleteReason(id)
            A:RefreshUI()
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

function A:HandleSlash(input)
    local text = (input or ""):match("^%s*(.-)%s*$")
    local command = text:lower()
    if command == "back" then
        self:Return()
    elseif command == "silent" then
        self:ToggleSilent()
    elseif command == "minimap" then
        self:SetMinimapHidden(not self.db.minimapHidden)
    elseif command == "edit" then
        self:Open()
        if self.SetEditMode then self:SetEditMode(true) end
    elseif command == "reset" then
        self:ConfirmReset()
    elseif command == "help" then
        self:Print("/fvafk - open the panel | /fvafk <reason title> - go AFK | /fvafk back")
        self:Print("/fvafk edit | /fvafk silent | /fvafk minimap | /fvafk reset")
    elseif command ~= "" and self:FindByTitle(text) then
        self:Activate(self:FindByTitle(text).id)
    else
        self:Toggle()
    end
end

-- Bare /afk opens the panel; "/afk <message>" stays the game's own command.
-- The chat frame calls the cached hash entry, so replace that too (never clear it).
function A:HookNativeAFK()
    local cached = type(hash_SlashCmdList) == "table" and hash_SlashCmdList["/AFK"]
    local original = cached or (SlashCmdList and SlashCmdList.CHAT_AFK)
    if type(original) == "function" and original ~= self.afkWrapper then
        self.nativeAFK = original
    end
    if not self.nativeAFK then
        self:Print("Couldn't take over /afk on this client. Use /fvafk.")
        return
    end
    self.afkWrapper = self.afkWrapper or function(message, ...)
        if type(message) == "string" and message:match("%S") then
            return A.nativeAFK(message, ...)
        end
        A:Open()
    end
    SlashCmdList.CHAT_AFK = self.afkWrapper
    if type(hash_SlashCmdList) == "table" then
        hash_SlashCmdList["/AFK"] = self.afkWrapper
    end
end

local function ValidSession(session)
    if type(session) ~= "table" or not session.active then return false end
    return type(session.startedAt) == "number" and session.startedAt <= time()
        and type(session.title) == "string"
end

function A:Initialize()
    self:InitDB()
    if not ValidSession(self.db.session) then self.db.session = { active = false } end
    if type(self.db.session.back) ~= "string" then self.db.session.back = nil end

    SetupPopups()
    if self.CreateUI then self:CreateUI() end
    if self.CreateEditor then self:CreateEditor() end
    if self.CreateMinimapButton then self:CreateMinimapButton() end

    SLASH_FOREVERAFK1 = "/fvafk"
    SLASH_FOREVERAFK2 = "/foreverafk"
    SlashCmdList.FOREVERAFK = function(input)
        local ok, err = xpcall(function() A:HandleSlash(input) end, function(e) return e end)
        if not ok then A:Print("|cffff4040Lua error:|r " .. tostring(err)) end
    end
    self:HookNativeAFK()

    self:RefreshUI()
    self:Print("Ready. /fvafk or /afk opens the panel.")
end

-- End the session without any chat: the game already cleared the AFK flag.
function A:EndSessionQuietly(why)
    if not self:IsAFK() then return end
    self.db.session = { active = false }
    self:RefreshUI()
    self:Print(why)
end

-- Keep the saved session in step with the real AFK flag.
function A:CheckFlag(onLogin)
    if not self:IsAFK() or self:FlaggedAFK() ~= false then return end
    if onLogin then
        -- /reload keeps the flag; a relog or another character doesn't.
        self:EndSessionQuietly("Your AFK timer ended when you logged out.")
    elseif not self.ignoreFlagsUntil or (GetTime and GetTime() or 0) >= self.ignoreFlagsUntil then
        self:EndSessionQuietly("You're no longer AFK, so the timer stopped.")
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(frame, event, arg)
    if event == "ADDON_LOADED" then
        if arg ~= addonName then return end
        frame:UnregisterEvent("ADDON_LOADED")
        A:Initialize()
        frame:RegisterEvent("PLAYER_ENTERING_WORLD")
        frame:RegisterEvent("PLAYER_FLAGS_CHANGED")
    elseif event == "PLAYER_ENTERING_WORLD" then
        frame:UnregisterEvent("PLAYER_ENTERING_WORLD")
        A:CheckFlag(true)
    elseif event == "PLAYER_FLAGS_CHANGED" and arg == "player" then
        A:CheckFlag(false)
    end
end)
