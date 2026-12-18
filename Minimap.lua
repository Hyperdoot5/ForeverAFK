local _, ns = ...
local A = ns.ForeverAFK

local RADIUS = 80

local function PlaceAt(button, degrees)
    button:ClearAllPoints()
    local r = math.rad(degrees)
    button:SetPoint("CENTER", Minimap, "CENTER", RADIUS * math.cos(r), RADIUS * math.sin(r))
end

-- Angle in degrees from the minimap's center to the cursor, or nil.
local function CursorDegrees()
    local cx, cy = Minimap:GetCenter()
    local x, y = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    if not (cx and cy and x and y and scale) or scale == 0 then return nil end
    local dx, dy = x / scale - cx, y / scale - cy
    if dx == 0 and dy == 0 then return nil end
    local degrees
    if math.atan2 then
        degrees = math.deg(math.atan2(dy, dx))
    else
        degrees = math.deg(math.atan(dy / (dx == 0 and 1e-5 or dx)))
        if dx < 0 then degrees = degrees + 180 end
    end
    return degrees % 360
end

function A:CreateMinimapButton()
    if not Minimap then return end
    local button = CreateFrame("Button", "ForeverAFKMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(20, 20)
    background:SetPoint("TOPLEFT", button, "TOPLEFT", 7, -5)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", button, "TOPLEFT", 7, -5)
    icon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", button, "TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    button:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then A:ToggleSilent() else A:Toggle() end
    end)
    button:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Forever AFK", 1, 0.78, 0.45)
        GameTooltip:AddLine("Left-click: open or close the panel", 1, 1, 1)
        GameTooltip:AddLine("Right-click: Silent Mode on/off", 1, 1, 1)
        GameTooltip:AddLine("Drag: move around the minimap", 0.72, 0.72, 0.72)
        GameTooltip:AddLine(A.db.silent and "Silent Mode: ON" or "Silent Mode: OFF", 0.87, 0.77, 0.53)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    button:SetScript("OnDragStart", function(self)
        if GameTooltip then GameTooltip:Hide() end
        self:SetScript("OnUpdate", function(target)
            local degrees = CursorDegrees()
            if degrees then
                A.db.minimapAngle = degrees
                PlaceAt(target, degrees)
            end
        end)
    end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)

    self.minimapButton = button
    -- Placed once here, then only by our own drag: minimap addons (e.g. EllesmereUI with the
    -- button ungrouped) move it to their own spot, and re-placing it on every refresh (each
    -- click) pulled it back out of that spot.
    PlaceAt(button, self.db.minimapAngle)
    self:UpdateMinimap()
end

-- Show or hide only; never re-anchors the button.
function A:UpdateMinimap()
    local button = self.minimapButton
    if not button then return end
    if self.db.minimapHidden then button:Hide() else button:Show() end
end
