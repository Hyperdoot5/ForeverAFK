local _, ns = ...
local A = ns.ForeverAFK

local COLORS = {
    bg = { 0.075, 0.078, 0.082, 0.98 },
    button = { 0.15, 0.14, 0.13, 1 },
    hover = { 0.24, 0.19, 0.12, 1 },
    edge = { 0.43, 0.34, 0.22, 1 },
    bright = { 0.9, 0.68, 0.34, 1 },
    gold = { 0.88, 0.71, 0.43 },
    title = { 0.96, 0.82, 0.59 },
    muted = { 0.69, 0.68, 0.65 },
}

local PANEL_W, PANEL_H = 520, 650
local LIST_TOP, LIST_H = -84, 330
local ROW_W, ROW_H, ROW_GAP = 226, 46, 8
local ICON = 18

local function Backdrop(frame, color)
    if not frame.SetBackdrop then return end
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    frame:SetBackdropColor(unpack(color))
    frame:SetBackdropBorderColor(unpack(COLORS.edge))
end

local function Text(parent, font, x, y, value)
    local label = parent:CreateFontString(nil, "OVERLAY", font)
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    label:SetJustifyH("LEFT")
    if value then label:SetText(value) end
    return label
end

local function Tooltip(frame, line)
    frame:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(line, 1, 1, 1)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

-- A flat bordered button with a centered label.
local function FlatButton(parent, name, width, height, label, color)
    local button = CreateFrame("Button", name, parent, "BackdropTemplate")
    button:SetSize(width, height)
    Backdrop(button, color or COLORS.button)
    local text = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("CENTER")
    text:SetTextColor(unpack(COLORS.title))
    text:SetText(label)
    button.label = text
    button:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(unpack(COLORS.bright)) end)
    button:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(unpack(COLORS.edge)) end)
    return button
end

local function IconButton(parent, texture, tip, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(ICON, ICON)
    button:SetNormalTexture(texture)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    Tooltip(button, tip)
    button:SetScript("OnClick", onClick)
    return button
end

local function CreateRow(index, content)
    local row = CreateFrame("Button", "ForeverAFKRow" .. index, content, "BackdropTemplate")
    row:SetSize(ROW_W, ROW_H)
    local column = (index - 1) % 2
    local line = math.floor((index - 1) / 2)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", column * (ROW_W + ROW_GAP), -line * (ROW_H + ROW_GAP))
    Backdrop(row, COLORS.button)

    row.titleText = Text(row, "GameFontNormal", 10, -7)
    row.titleText:SetTextColor(unpack(COLORS.title))
    row.titleText:SetWordWrap(false)
    row.descText = Text(row, "GameFontHighlightSmall", 10, -25)
    row.descText:SetTextColor(unpack(COLORS.muted))
    row.descText:SetWordWrap(false)

    row:SetScript("OnEnter", function(self)
        if not self:IsEnabled() then return end
        self:SetBackdropColor(unpack(COLORS.hover))
        self:SetBackdropBorderColor(unpack(COLORS.bright))
    end)
    row:SetScript("OnLeave", function(self)
        self:SetBackdropColor(unpack(COLORS.button))
        self:SetBackdropBorderColor(unpack(COLORS.edge))
    end)
    row:SetScript("OnClick", function(self)
        if A.editMode then
            if A.OpenEditor then A:OpenEditor(self.reasonId) end
        else
            A:Activate(self.reasonId)
        end
    end)

    -- Edit-mode buttons, right to left.
    row.delete = IconButton(row, "Interface\\Buttons\\UI-GroupLoot-Pass-Up", "Delete", function()
        local reason = A:GetReason(row.reasonId)
        if reason then StaticPopup_Show("FOREVERAFK_DELETE", reason.title, nil, reason.id) end
    end)
    row.down = IconButton(row, "Interface\\Buttons\\Arrow-Down-Up", "Move down", function()
        if A:MoveReason(row.reasonId, 1) then A:RefreshUI() end
    end)
    row.up = IconButton(row, "Interface\\Buttons\\Arrow-Up-Up", "Move up", function()
        if A:MoveReason(row.reasonId, -1) then A:RefreshUI() end
    end)
    row.edit = IconButton(row, "Interface\\Buttons\\UI-GuildButton-PublicNote-Up", "Edit", function()
        if A.OpenEditor then A:OpenEditor(row.reasonId) end
    end)
    row.delete:SetPoint("TOPRIGHT", row, "TOPRIGHT", -5, -5)
    row.down:SetPoint("RIGHT", row.delete, "LEFT", -2, 0)
    row.up:SetPoint("RIGHT", row.down, "LEFT", -2, 0)
    row.edit:SetPoint("RIGHT", row.up, "LEFT", -2, 0)
    row.tools = { row.edit, row.up, row.down, row.delete }
    return row
end

function A:CreateUI()
    local panel = CreateFrame("Frame", "ForeverAFKPanel", UIParent, "BackdropTemplate")
    panel:SetSize(PANEL_W, PANEL_H)
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetPoint("CENTER", UIParent, "CENTER",
        type(self.db.x) == "number" and self.db.x or 0,
        type(self.db.y) == "number" and self.db.y or 0)
    Backdrop(panel, COLORS.bg)
    panel:SetBackdropBorderColor(0.86, 0.65, 0.35, 1)
    panel:SetScript("OnDragStart", function(frame) frame:StartMoving() end)
    panel:SetScript("OnDragStop", function(frame)
        frame:StopMovingOrSizing()
        local x, y = frame:GetCenter()
        local ux, uy = UIParent:GetCenter()
        if x and y and ux and uy then
            A.db.x = math.floor(x - ux + 0.5)
            A.db.y = math.floor(y - uy + 0.5)
        end
    end)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "ForeverAFKPanel") end

    self.headingText = Text(panel, "GameFontNormalLarge", 20, -18)
    self.headingText:SetTextColor(unpack(COLORS.gold))
    self.subtitleText = Text(panel, "GameFontHighlightSmall", 21, -43)
    self.subtitleText:SetTextColor(unpack(COLORS.muted))

    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -5, -5)
    close:SetScript("OnClick", function() panel:Hide() end)

    local edit = FlatButton(panel, "ForeverAFKEditButton", 70, 24, "Edit")
    edit:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -40, -16)
    edit:SetScript("OnClick", function() A:SetEditMode(not A.editMode) end)
    self.editButton = edit

    local divider = panel:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(0.6, 0.43, 0.24, 0.75)
    divider:SetPoint("TOPLEFT", panel, "TOPLEFT", 19, -70)
    divider:SetSize(PANEL_W - 38, 1)

    -- Scrolling list of reasons.
    local scroll = CreateFrame("ScrollFrame", "ForeverAFKScroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 19, LIST_TOP)
    scroll:SetSize(ROW_W * 2 + ROW_GAP, LIST_H)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(ROW_W * 2 + ROW_GAP, LIST_H)
    scroll:SetScrollChild(content)
    self.listContent = content
    self.rows = {}

    self.emptyText = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    self.emptyText:SetPoint("TOP", content, "TOP", 0, -40)
    self.emptyText:SetText("No reasons yet. Click Edit to add one.")
    self.emptyText:SetTextColor(unpack(COLORS.muted))
    self.emptyText:Hide()

    -- Edit-mode buttons under the list.
    local toolsY = LIST_TOP - LIST_H - 10
    local new = FlatButton(panel, "ForeverAFKNewButton", 150, 28, "+ New reason")
    new:SetPoint("TOPLEFT", panel, "TOPLEFT", 19, toolsY)
    new:SetScript("OnClick", function() if A.OpenEditor then A:OpenEditor(nil) end end)
    local settings = FlatButton(panel, "ForeverAFKSettingsButton", 150, 28, "Settings")
    settings:SetPoint("LEFT", new, "RIGHT", 10, 0)
    settings:SetScript("OnClick", function() if A.OpenSettingsEditor then A:OpenSettingsEditor() end end)
    local reset = FlatButton(panel, "ForeverAFKResetButton", 150, 28, "Reset to defaults")
    reset:SetPoint("LEFT", settings, "RIGHT", 10, 0)
    reset:SetScript("OnClick", function() A:ConfirmReset() end)
    self.editTools = { new, settings, reset }

    -- Timer, status, silent, I'm back.
    local timerY = toolsY - 42
    local timerTitle = Text(panel, "GameFontNormalSmall", 20, timerY - 5, "AWAY TIMER")
    timerTitle:SetTextColor(unpack(COLORS.gold))
    self.timerText = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    self.timerText:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -22, timerY)
    self.timerText:SetTextColor(1, 1, 1)
    self.statusText = Text(panel, "GameFontHighlightSmall", 20, timerY - 28)
    self.statusText:SetTextColor(unpack(COLORS.muted))

    local silent = FlatButton(panel, "ForeverAFKSilentButton", PANEL_W - 38, 34, "")
    silent:SetPoint("TOPLEFT", panel, "TOPLEFT", 19, timerY - 50)
    silent:SetScript("OnClick", function() A:ToggleSilent() end)
    self.silentButton = silent

    local back = FlatButton(panel, "ForeverAFKBackButton", PANEL_W - 38, 42, "I'M BACK", COLORS.hover)
    back:SetPoint("TOPLEFT", silent, "BOTTOMLEFT", 0, -10)
    back:SetScript("OnClick", function() A:Return() end)
    self.backButton = back

    self.whisperText = Text(panel, "GameFontHighlightSmall", 20, timerY - 150)
    self.whisperText:SetTextColor(0.79, 0.69, 0.49)
    local footer = Text(panel, "GameFontHighlightSmall", 20, timerY - 170,
        "/fvafk  |  v" .. tostring(self.version) .. "  |  right-click minimap: silent")
    footer:SetTextColor(0.55, 0.55, 0.52)

    local sinceUpdate = 0
    panel:SetScript("OnUpdate", function(_, elapsed)
        sinceUpdate = sinceUpdate + elapsed
        if sinceUpdate >= 0.5 then
            sinceUpdate = 0
            A:UpdatePanel()
        end
    end)

    self.frame = panel
    self.editMode = false
    panel:Hide()
    self:RebuildList()
end

function A:SetEditMode(enabled)
    self.editMode = enabled and true or false
    self:RefreshUI()
end

-- Rows follow the saved list; extra rows are hidden and reused later.
function A:RebuildList()
    if not self.frame then return end
    self.headingText:SetText(self.db.heading)
    self.subtitleText:SetText(self.db.subtitle)

    local reasons = self.db.reasons
    for i, reason in ipairs(reasons) do
        local row = self.rows[i] or CreateRow(i, self.listContent)
        self.rows[i] = row
        row.reasonId = reason.id
        row.titleText:SetText(reason.title)
        row.descText:SetText(reason.desc)
        local textWidth = ROW_W - 20 - (self.editMode and (ICON + 2) * 4 or 0)
        row.titleText:SetWidth(textWidth)
        row.descText:SetWidth(textWidth)
        for _, tool in ipairs(row.tools) do tool:SetShown(self.editMode) end
        row:Show()
    end
    for i = #reasons + 1, #self.rows do self.rows[i]:Hide() end

    local lines = math.ceil(#reasons / 2)
    self.listContent:SetHeight(math.max(LIST_H, lines * (ROW_H + ROW_GAP)))
    self.emptyText:SetShown(#reasons == 0)
    for _, tool in ipairs(self.editTools) do tool:SetShown(self.editMode) end
    self.editButton.label:SetText(self.editMode and "Done" or "Edit")
end

function A:UpdatePanel()
    if not self.frame then return end
    local active = self:IsAFK()
    self.timerText:SetText(self:FormatTime(self:Elapsed()))
    if active then
        self.statusText:SetText("AWAY: " .. tostring(self.db.session.title))
    else
        self.statusText:SetText(self.editMode and "Editing: click a reason to change it." or "Click a reason to go AFK.")
    end
    self.silentButton.label:SetText(self.db.silent
        and "SILENT MODE: ON  -  no party or raid messages"
        or "SILENT MODE: OFF  -  party and raid are told")
    self.whisperText:SetText(active and "Whispers get your AFK message automatically."
        or "Whispers get an automatic reply while you're AFK.")

    local rowsUsable = self.editMode or not active
    for _, row in ipairs(self.rows) do
        row:SetEnabled(rowsUsable)
        row:SetAlpha(rowsUsable and 1 or 0.4)
    end
    self.backButton:SetEnabled(active)
    self.backButton:SetAlpha(active and 1 or 0.4)
end
