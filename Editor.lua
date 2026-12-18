local _, ns = ...
local A = ns.ForeverAFK

local WIDTH = 460
local GOLD = { 0.88, 0.71, 0.43 }
local MUTED = { 0.69, 0.68, 0.65 }

local REASON_FIELDS = {
    { key = "title", label = "Title", max = 40 },
    { key = "desc", label = "Description (shown under the title)", max = 60 },
    { key = "afk", label = "AFK message (WoW's auto-reply to whispers)", max = 255, multi = true },
    { key = "group", label = "Group message (posted to party or raid)", max = 255, multi = true },
    { key = "back", label = "Back message (posted when you return)", max = 255, multi = true },
}

local SETTINGS_FIELDS = {
    { key = "heading", label = "Panel heading", max = 40 },
    { key = "subtitle", label = "Panel subtitle", max = 80 },
    { key = "tag", label = "Chat tag (put in front of group messages; leave empty for none)", max = 20 },
}

local function Trim(text)
    return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function Backdrop(frame, r, g, b, a)
    if not frame.SetBackdrop then return end
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    frame:SetBackdropColor(r, g, b, a)
    frame:SetBackdropBorderColor(0.43, 0.34, 0.22, 1)
end

-- A dialog with one labelled edit box per field, plus Save / Cancel and an error line.
local function CreateDialog(name, heading, fields, onSave)
    local dialog = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    dialog:SetFrameStrata("FULLSCREEN_DIALOG")
    dialog:SetClampedToScreen(true)
    dialog:SetMovable(true)
    dialog:EnableMouse(true)
    dialog:RegisterForDrag("LeftButton")
    dialog:SetScript("OnDragStart", function(frame) frame:StartMoving() end)
    dialog:SetScript("OnDragStop", function(frame) frame:StopMovingOrSizing() end)
    dialog:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    Backdrop(dialog, 0.075, 0.078, 0.082, 0.98)
    dialog:SetBackdropBorderColor(0.86, 0.65, 0.35, 1)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, name) end

    local title = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", dialog, "TOPLEFT", 18, -16)
    title:SetTextColor(unpack(GOLD))
    title:SetText(heading)
    dialog.heading = title

    dialog.boxes = {}
    local order = {}
    local y = -48
    for _, field in ipairs(fields) do
        local label = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("TOPLEFT", dialog, "TOPLEFT", 18, y)
        label:SetTextColor(unpack(GOLD))
        label:SetText(field.label)
        y = y - 16

        -- Message boxes are about three lines tall and scroll for longer text.
        local height = field.multi and 50 or 24
        local holder = CreateFrame("Frame", nil, dialog, "BackdropTemplate")
        holder:SetPoint("TOPLEFT", dialog, "TOPLEFT", 18, y)
        holder:SetSize(WIDTH - 36, height)
        Backdrop(holder, 0.03, 0.03, 0.03, 1)

        local box
        if field.multi then
            -- The template's scroll bar sits just right of the frame, inside the holder.
            local scroll = CreateFrame("ScrollFrame", nil, holder, "UIPanelScrollFrameTemplate")
            scroll:SetPoint("TOPLEFT", holder, "TOPLEFT", 6, -5)
            scroll:SetSize(WIDTH - 36 - 34, height - 10)
            box = CreateFrame("EditBox", name .. "_" .. field.key, scroll)
            box:SetWidth(WIDTH - 36 - 34)
            box:SetHeight(height - 10)
            scroll:SetScrollChild(box)
            -- Keep the cursor's line in view while typing or moving with the arrows.
            box:SetScript("OnCursorChanged", function(_, _, cursorY, _, lineHeight)
                local top = -cursorY
                local bottom = top + lineHeight
                local offset = scroll:GetVerticalScroll()
                local view = scroll:GetHeight()
                if top < offset then
                    scroll:SetVerticalScroll(top)
                elseif bottom > offset + view then
                    scroll:SetVerticalScroll(bottom - view)
                end
            end)
        else
            box = CreateFrame("EditBox", name .. "_" .. field.key, holder)
            box:SetPoint("TOPLEFT", holder, "TOPLEFT", 6, -5)
            box:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -6, 5)
        end
        box:SetFontObject(ChatFontNormal or "GameFontHighlight")
        box:SetAutoFocus(false)
        box:SetMaxLetters(field.max)
        box:SetMultiLine(field.multi and true or false)
        box:SetScript("OnEscapePressed", function() dialog:Hide() end)
        if not field.multi then
            box:SetScript("OnEnterPressed", function() onSave(dialog) end)
        end
        -- Clicking anywhere in the box's frame focuses it.
        holder:EnableMouse(true)
        holder:SetScript("OnMouseDown", function() box:SetFocus() end)
        dialog.boxes[field.key] = box
        order[#order + 1] = box
        y = y - height - 10
    end
    for i, box in ipairs(order) do
        box:SetScript("OnTabPressed", function()
            local step = (IsShiftKeyDown and IsShiftKeyDown()) and -1 or 1
            local nextBox = order[(i - 1 + step) % #order + 1]
            nextBox:SetFocus()
        end)
    end

    local err = dialog:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    err:SetPoint("TOPLEFT", dialog, "TOPLEFT", 18, y - 2)
    err:SetTextColor(1, 0.3, 0.3)
    err:Hide()
    dialog.errorText = err

    local save = CreateFrame("Button", name .. "Save", dialog, "UIPanelButtonTemplate")
    save:SetSize(110, 24)
    save:SetText("Save")
    save:SetPoint("BOTTOMRIGHT", dialog, "BOTTOMRIGHT", -18, 14)
    save:SetScript("OnClick", function() onSave(dialog) end)
    local cancel = CreateFrame("Button", name .. "Cancel", dialog, "UIPanelButtonTemplate")
    cancel:SetSize(110, 24)
    cancel:SetText("Cancel")
    cancel:SetPoint("RIGHT", save, "LEFT", -8, 0)
    cancel:SetScript("OnClick", function() dialog:Hide() end)

    dialog:SetSize(WIDTH, -y + 60)
    dialog:SetScript("OnHide", function()
        for _, box in pairs(dialog.boxes) do box:ClearFocus() end
    end)
    dialog:Hide()
    return dialog
end

local function SaveReason(dialog)
    local values = {}
    for key, box in pairs(dialog.boxes) do values[key] = box:GetText() or "" end
    if Trim(values.title) == "" then
        dialog.errorText:SetText("A reason needs a title.")
        dialog.errorText:Show()
        return
    end
    if dialog.reasonId then
        if not A:UpdateReason(dialog.reasonId, values) then
            A:Print("That reason was deleted, so the changes weren't saved.")
        end
    else
        A:AddReason(values)
    end
    dialog:Hide()
    A:RefreshUI()
end

local function SaveSettings(dialog)
    local db = A.db
    local heading = Trim(dialog.boxes.heading:GetText())
    db.heading = heading ~= "" and heading or A.DEFAULT_SETTINGS.heading
    db.subtitle = Trim(dialog.boxes.subtitle:GetText())
    db.tag = Trim(dialog.boxes.tag:GetText())
    dialog:Hide()
    A:RefreshUI()
end

function A:CreateEditor()
    self.editor = CreateDialog("ForeverAFKEditor", "Edit reason", REASON_FIELDS, SaveReason)
    self.editorError = self.editor.errorText
    self.settingsDialog = CreateDialog("ForeverAFKSettings", "Forever AFK settings", SETTINGS_FIELDS, SaveSettings)
end

-- id = the reason to edit, or nil for a new one.
function A:OpenEditor(id)
    if not self.editor then return end
    local reason = id and self:GetReason(id)
    local dialog = self.editor
    self.settingsDialog:Hide()
    dialog.reasonId = reason and reason.id or nil
    dialog.heading:SetText(reason and "Edit reason" or "New reason")
    for _, field in ipairs(REASON_FIELDS) do
        dialog.boxes[field.key]:SetText(reason and reason[field.key] or "")
    end
    dialog.errorText:Hide()
    dialog:Show()
    dialog.boxes.title:SetFocus()
end

function A:OpenSettingsEditor()
    if not self.settingsDialog then return end
    local dialog = self.settingsDialog
    self.editor:Hide()
    for _, field in ipairs(SETTINGS_FIELDS) do
        dialog.boxes[field.key]:SetText(self.db[field.key] or "")
    end
    dialog.errorText:Hide()
    dialog:Show()
end
