local _, ns = ...
ns.ForeverAFK = ns.ForeverAFK or {}
local A = ns.ForeverAFK

A.MAX_CHAT = 255
A.TEXT_FIELDS = { "title", "desc", "afk", "group", "back" }
A.CHAT_FIELDS = { afk = true, group = true, back = true }

A.DEFAULT_SETTINGS = {
    tag = "[AFK]",
    heading = "FOREVER AFK",
    subtitle = "Be right back.",
}

A.DEFAULT_REASONS = {
    { title = "BRB", desc = "Back in a minute",
      afk = "Away for a moment, back soon.",
      group = "BRB, back in a minute.", back = "Back." },
    { title = "Phone call", desc = "On the phone",
      afk = "On a phone call, back soon.",
      group = "Taking a phone call, BRB.", back = "Off the phone." },
    { title = "Doorbell", desc = "Someone's at the door",
      afk = "Answering the door, back soon.",
      group = "Someone's at the door, BRB.", back = "Door handled." },
    { title = "Food break", desc = "Grabbing something to eat",
      afk = "Getting food, back in a few minutes.",
      group = "Food break, back in a few.", back = "Fed and ready." },
    { title = "Bio break", desc = "Back in two",
      afk = "Quick bio break, back shortly.",
      group = "Bio break, BRB.", back = "Back from the break." },
    { title = "Drink refill", desc = "Topping up my drink",
      afk = "Refilling my drink, back soon.",
      group = "Grabbing a drink, BRB.", back = "Drink refilled." },
    { title = "Pet duty", desc = "Pet needs attention",
      afk = "Looking after my pet, back soon.",
      group = "Pet needs me, BRB.", back = "Pet sorted." },
    { title = "Work call", desc = "Work needs me",
      afk = "Handling something for work, back when I can.",
      group = "Work came up, BRB.", back = "Work handled." },
    { title = "Meeting", desc = "In a meeting",
      afk = "In a meeting, will reply after.",
      group = "In a meeting, back after.", back = "Meeting's over." },
    { title = "Errand", desc = "Stepped out for a bit",
      afk = "Out on a quick errand, back soon.",
      group = "Running an errand, back soon.", back = "Errand done." },
    { title = "Stretch break", desc = "Stretching my legs",
      afk = "Stretching my legs, back in a few minutes.",
      group = "Quick stretch, BRB.", back = "Stretched and back." },
    { title = "Done for the night", desc = "Logging off soon",
      afk = "Done for the night, will reply tomorrow.",
      group = "Calling it a night, thanks all!", back = "Back after all." },
}

local function Trim(text)
    return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Cut text to at most maxBytes without splitting a UTF-8 character.
function A.Utf8Cut(text, maxBytes)
    if #text <= maxBytes then return text end
    local cut = math.max(0, maxBytes)
    -- Back off while the next byte would be a continuation byte (10xxxxxx).
    while cut > 0 and text:byte(cut + 1) and text:byte(cut + 1) >= 128 and text:byte(cut + 1) < 192 do
        cut = cut - 1
    end
    return text:sub(1, cut)
end

-- A clean copy of one field's value: trimmed string; chat text on one line, at most 255 bytes.
local function CleanField(key, value)
    if type(value) ~= "string" then value = "" end
    if A.CHAT_FIELDS[key] then value = value:gsub("[\r\n]+", " ") end
    local text = Trim(value)
    if key == "title" and text == "" then text = "Untitled" end
    if A.CHAT_FIELDS[key] then text = A.Utf8Cut(text, A.MAX_CHAT) end
    return text
end
A.CleanField = CleanField

function A:NewId()
    local id = "r" .. self.db.nextId
    self.db.nextId = self.db.nextId + 1
    return id
end

local function CopyReason(src)
    local reason = {}
    for _, key in ipairs(A.TEXT_FIELDS) do reason[key] = CleanField(key, src[key]) end
    return reason
end

local function DefaultReasons()
    local list = {}
    for i, src in ipairs(A.DEFAULT_REASONS) do
        list[i] = CopyReason(src)
    end
    return list
end

-- Ids look like "r<number>"; returns the number or nil.
local function IdNumber(id)
    return type(id) == "string" and tonumber(id:match("^r(%d+)$")) or nil
end

function A:InitDB()
    if type(ForeverAFKDB) ~= "table" then ForeverAFKDB = {} end
    local db = ForeverAFKDB
    self.db = db

    for key, value in pairs(self.DEFAULT_SETTINGS) do
        if type(db[key]) ~= "string" then db[key] = value end
    end
    if type(db.silent) ~= "boolean" then db.silent = false end
    if type(db.minimapHidden) ~= "boolean" then db.minimapHidden = false end
    if type(db.minimapAngle) ~= "number" then db.minimapAngle = 225 end
    if type(db.session) ~= "table" then db.session = { active = false } end

    local reasons = {}
    if type(db.reasons) == "table" then
        for _, entry in ipairs(db.reasons) do
            if type(entry) == "table" then
                local reason = CopyReason(entry)
                reason.id = entry.id
                reasons[#reasons + 1] = reason
            end
        end
    else
        reasons = DefaultReasons()
    end
    db.reasons = reasons

    -- Ids: keep valid unique ones, renumber the rest past the highest seen.
    local highest = type(db.nextId) == "number" and math.floor(db.nextId) - 1 or 0
    for _, reason in ipairs(reasons) do
        local n = IdNumber(reason.id)
        if n and n > highest then highest = n end
    end
    db.nextId = highest + 1
    local seen = {}
    for _, reason in ipairs(reasons) do
        if not IdNumber(reason.id) or seen[reason.id] then reason.id = self:NewId() end
        seen[reason.id] = true
    end
end

function A:GetReason(id)
    for index, reason in ipairs(self.db.reasons) do
        if reason.id == id then return reason, index end
    end
    return nil
end

function A:AddReason(fields)
    local reason = CopyReason(fields or {})
    reason.id = self:NewId()
    table.insert(self.db.reasons, reason)
    return reason
end

function A:UpdateReason(id, fields)
    local reason = self:GetReason(id)
    if not reason then return false end
    for _, key in ipairs(self.TEXT_FIELDS) do
        if fields[key] ~= nil then reason[key] = CleanField(key, fields[key]) end
    end
    return true
end

function A:DeleteReason(id)
    local reason, index = self:GetReason(id)
    if not reason then return false end
    table.remove(self.db.reasons, index)
    return true
end

function A:MoveReason(id, delta)
    local reason, index = self:GetReason(id)
    if not reason then return false end
    local target = index + delta
    local list = self.db.reasons
    if delta == 0 or target < 1 or target > #list then return false end
    list[index], list[target] = list[target], list[index]
    return true
end

function A:ResetDefaults()
    local list = DefaultReasons()
    for _, reason in ipairs(list) do reason.id = self:NewId() end
    self.db.reasons = list
end
