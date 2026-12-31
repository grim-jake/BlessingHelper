-- The minimap button: left click opens the settings, right click turns the icons on or off,
-- dragging moves it around the edge of the minimap.

local _, ns = ...
local button

local function Place(db)
    local radius = (Minimap:GetWidth() or 140) / 2 + 6
    local a = math.rad(db.minimapAngle)
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * radius, math.sin(a) * radius)
end

function ns.UpdateMinimapButton(db)
    if not Minimap then return end
    if not button then
        button = CreateFrame("Button", "BlessingHelperMinimapButton", Minimap)
        button:SetSize(32, 32)
        button:SetFrameStrata("MEDIUM")
        button:SetFrameLevel(8)
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:RegisterForDrag("LeftButton")

        local art = button:CreateTexture(nil, "ARTWORK")
        art:SetAllPoints()
        art:SetTexture("Interface\\AddOns\\BlessingHelper\\media\\minimap.tga")
        local glow = button:CreateTexture(nil, "HIGHLIGHT")
        glow:SetAllPoints()
        glow:SetTexture("Interface\\AddOns\\BlessingHelper\\media\\minimap.tga")
        glow:SetBlendMode("ADD")
        glow:SetAlpha(0.35)

        function button.Dim() art:SetDesaturated(not db.enabled) end

        button:SetScript("OnClick", function(_, which)
            if which == "RightButton" then ns.SetEnabled(not db.enabled) else ns.OpenSettings() end
        end)
        button:SetScript("OnDragStart", function(self)
            if GameTooltip then GameTooltip:Hide() end
            self:SetScript("OnUpdate", function()
                local x, y = GetCursorPosition()
                local scale = Minimap:GetEffectiveScale()
                local cx, cy = Minimap:GetCenter()
                db.minimapAngle = math.deg(math.atan2(y / scale - cy, x / scale - cx))
                Place(db)
            end)
        end)
        button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
        button:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine("Blessing Helper", 1, 0.82, 0.3)
            GameTooltip:AddLine(db.enabled and "Icons are on" or "Icons are off", 1, 1, 1)
            GameTooltip:AddLine("Left click: settings", 0.7, 0.7, 0.7)
            GameTooltip:AddLine("Right click: icons on or off", 0.7, 0.7, 0.7)
            GameTooltip:AddLine("Drag: move this button", 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    Place(db)
    button.Dim()
    button:SetShown(db.minimap)
end
