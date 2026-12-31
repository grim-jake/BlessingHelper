-- One blessing icon: how it looks when the blessing is there and when it is missing.

local _, ns = ...
local MEDIA = "Interface\\AddOns\\BlessingHelper\\media\\"
local SIZE = 28

ns.ICON_SIZE = SIZE

ns.COLORS = {
    { key = "red",    name = "Red",    0.91, 0.13, 0.11 },
    { key = "orange", name = "Orange", 1.00, 0.45, 0.25 },
    { key = "yellow", name = "Yellow", 1.00, 0.90, 0.10 },
    { key = "blue",   name = "Blue",   0.35, 0.70, 1.00 },
    { key = "white",  name = "White",  1.00, 1.00, 1.00 },
}
function ns.Color(key)
    for i, c in ipairs(ns.COLORS) do if c.key == key then return c, i end end
    return ns.COLORS[1], 1
end

-- 60:00 down to 1:01 shows minutes, the last minute shows seconds.
function ns.TimeText(left)
    if left <= 0 then return "00", true end
    if left > 60 then return ("%02d"):format(math.ceil(left / 60)), false end
    return ("%02d"):format(math.ceil(left)), true
end

-- template: "SecureActionButtonTemplate" for icons that cast, nil for the sample in the settings
function ns.NewIcon(parent, template, letter)
    local b = CreateFrame("Button", nil, parent, template)
    b:SetSize(SIZE, SIZE)

    -- the soft pulse around the blessing that suits this player
    local halo = b:CreateTexture(nil, "BACKGROUND", nil, -1)
    halo:SetPoint("TOPLEFT", -11, 11)
    halo:SetPoint("BOTTOMRIGHT", 11, -11)
    halo:SetBlendMode("BLEND")          -- shows your color as picked, even over grass or snow
    halo:Hide()
    local pulse = halo:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(0.10)
    fade:SetToAlpha(0.65)
    fade:SetDuration(1.2)
    fade:SetSmoothing("IN_OUT")
    local pulsing = false

    local border = b:CreateTexture(nil, "BACKGROUND", nil, 0)
    border:SetPoint("TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", 2, -2)

    local icon = b:CreateTexture(nil, "ARTWORK", nil, 0)
    icon:SetAllPoints()
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.icon = icon

    local shade = b:CreateTexture(nil, "ARTWORK", nil, 1)
    shade:SetAllPoints()

    local time = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    time:SetPoint("CENTER", 0, 0)
    time:SetWidth(80)                -- room to spare: text that sizes itself can vanish on Forever
    time:SetWordWrap(false)

    local tag = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    tag:SetPoint("BOTTOM", b, "TOP", 0, 3)
    tag:SetWidth(40)
    tag:SetWordWrap(false)
    tag:SetText(letter or "")
    tag:SetTextColor(1, 1, 1)

    local glow = b:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints()

    local circle = b:CreateMaskTexture()
    circle:SetAllPoints()
    circle:SetTexture(MEDIA .. "disc.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    local round = false

    -- A plain colored area in the current shape.
    local function Shape(texture, r, g, b2, a)
        if round then
            texture:SetTexture(MEDIA .. "disc.tga")
            texture:SetVertexColor(r, g, b2, a)
        else
            texture:SetVertexColor(1, 1, 1, 1)
            texture:SetColorTexture(r, g, b2, a)
        end
    end

    local font = time:GetFont()
    local urgentColor = ns.COLORS[2]

    -- Applies the settings that change the look.
    function b.Style(db)
        local outline = db.bold and "THICKOUTLINE" or "OUTLINE"
        if font then
            time:SetFont(font, db.text, outline)
            tag:SetFont(font, 14, outline)
        end
        tag:SetShown(db.letters)
        if round ~= (db.shape == "round") then
            round = not round
            if round then icon:AddMaskTexture(circle) else icon:RemoveMaskTexture(circle) end
        end
        halo:SetTexture(MEDIA .. (round and "halo_round.tga" or "halo_square.tga"))
        halo:SetVertexColor(db.pulseColor[1], db.pulseColor[2], db.pulseColor[3])
        Shape(glow, 1, 1, 1, 0.25)
        urgentColor = ns.Color(db.urgentColor)
        Shape(shade, 0, 0, 0, db.bold and 0.6 or 0.35)
    end

    -- state: { has = true/false, left = seconds or nil, mine = true if you cast it }
    -- best: this is the blessing to give, and it is still missing
    function b.Paint(state, best)
        best = best and true or false
        if best ~= pulsing then
            pulsing = best
            halo:SetShown(best)
            if best then pulse:Play() else pulse:Stop() end
        end
        icon:SetDesaturated(not state.has)
        if state.has then icon:SetVertexColor(1, 1, 1) else icon:SetVertexColor(0.6, 0.6, 0.6) end
        shade:SetShown(state.has and state.left ~= nil or false)
        if state.has and state.mine then Shape(border, 1, 0.82, 0.30, 1)
        else Shape(border, 0, 0, 0, 0.9) end
        if state.has and state.left then
            local words, urgent = ns.TimeText(state.left)
            time:SetText(words)
            if urgent then time:SetTextColor(urgentColor[1], urgentColor[2], urgentColor[3])
            else time:SetTextColor(1, 1, 1) end
        else
            time:SetText("")
        end
    end
    return b
end
