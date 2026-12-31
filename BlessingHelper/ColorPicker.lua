-- A small color picker: a square of shades, a strip of hues, and red, green and blue sliders.

local _, ns = ...
local UI = ns.UI
local PAD, WIDE, TALL = 18, 204, 136          -- WIDE x TALL is the square of shades

local box, title, shadeBase, shadeMark, hueMark, newFill, oldFill
local sliders = {}
local hue, sat, val = 0, 0, 1                 -- the color, 0 to 1 each. Kept this way so that
local red, green, blue = 1, 1, 1              -- passing through gray does not lose the hue.
local old, apply

local function ToRGB(h, s, v)
    local function Part(n)
        local k = (n + h * 6) % 6
        return v - v * s * math.max(0, math.min(k, 4 - k, 1))
    end
    return Part(5), Part(3), Part(1)
end

local function ToHSV(r, g, b)
    local high, low = math.max(r, g, b), math.min(r, g, b)
    local d = high - low
    if d == 0 then return nil, 0, high end    -- a gray has no hue of its own
    local h
    if high == r then h = ((g - b) / d) % 6
    elseif high == g then h = (b - r) / d + 2
    else h = (r - g) / d + 4 end
    return h / 6, d / high, high
end

local function Refresh()
    shadeBase:SetColorTexture(ToRGB(hue, 1, 1))
    shadeMark:SetPoint("CENTER", shadeBase, "BOTTOMLEFT", sat * WIDE, val * TALL)
    hueMark:SetPoint("CENTER", hueMark.strip, "TOP", 0, -hue * TALL)
    newFill.Color({ red, green, blue })
    sliders[1].Load(red)
    sliders[2].Load(green)
    sliders[3].Load(blue)
end

local function UseHSV(h, s, v)
    if h == hue and s == sat and v == val then return end
    hue, sat, val = h, s, v
    red, green, blue = ToRGB(h, s, v)
    Refresh()
    apply(red, green, blue)
end

local function UseRGB(r, g, b, quiet)
    red, green, blue = r, g, b
    local h, s, v = ToHSV(r, g, b)
    hue, sat, val = h or hue, s, v
    Refresh()
    if not quiet then apply(r, g, b) end
end

-- Follows the mouse while the left button is held. onMove gets 0-1 from the left and top.
local function Draggable(frame, onMove)
    local function Follow()
        if not IsMouseButtonDown("LeftButton") then frame:SetScript("OnUpdate", nil) return end
        local x, y = GetCursorPosition()
        local scale = frame:GetEffectiveScale()
        x = (x / scale - frame:GetLeft()) / frame:GetWidth()
        y = (frame:GetTop() - y / scale) / frame:GetHeight()
        onMove(math.max(0, math.min(1, x)), math.max(0, math.min(1, y)))
    end
    frame:EnableMouse(true)
    frame:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then frame:SetScript("OnUpdate", Follow) Follow() end
    end)
    frame:SetScript("OnHide", function() frame:SetScript("OnUpdate", nil) end)
end

local function Channel(i, words, color, set)
    local y = -(50 + TALL + 12 + (i - 1) * 28)
    UI.Text(box, 13, UI.TEXT, words, false, 52):SetPoint("TOPLEFT", PAD, y - 2)
    local value = UI.Text(box, 13, UI.TEXT, "", true, 48, "RIGHT")
    value:SetPoint("TOPRIGHT", -PAD, y - 2)
    local s = UI.Slider(box, 204, 0, 255, 1, color, function(v) set(v / 255) end)
    s:SetPoint("TOPLEFT", PAD + 54, y)
    sliders[i] = { Load = function(v)
        v = math.floor(v * 255 + 0.5)
        value:SetText(v)
        s.Load(v)
    end }
end

local function Build(parent)
    box = CreateFrame("Frame", "BlessingHelperColor", parent)
    box:SetSize(340, 338)
    box:SetFrameStrata("FULLSCREEN_DIALOG")
    box:SetClampedToScreen(true)
    box:EnableMouse(true)
    box:SetMovable(true)
    box:RegisterForDrag("LeftButton")
    box:SetScript("OnDragStart", box.StartMoving)
    box:SetScript("OnDragStop", box.StopMovingOrSizing)
    UI.Rounded(box, "BACKGROUND", 12, UI.SIDE)
    if UISpecialFrames then table.insert(UISpecialFrames, "BlessingHelperColor") end
    title = UI.Text(box, 15, UI.TEXT, "", true, 260)
    title:SetPoint("TOPLEFT", PAD, -16)
    UI.Close(box, function() box:Hide() end):SetPoint("TOPRIGHT", -10, -11)

    -- shades of the current hue: white at the left, full color at the right, black at the bottom
    local square = CreateFrame("Frame", nil, box)
    square:SetPoint("TOPLEFT", PAD, -48)
    square:SetSize(WIDE, TALL)
    shadeBase = UI.Fill(square, "BACKGROUND", UI.TEXT)
    shadeBase:SetAllPoints()
    UI.Picture(square, "ARTWORK", "shade_white.tga", 1):SetAllPoints()
    UI.Picture(square, "ARTWORK", "shade_black.tga", 2):SetAllPoints()
    shadeMark = CreateFrame("Frame", nil, square)
    shadeMark:SetSize(16, 16)
    UI.Picture(shadeMark, "OVERLAY", "ring.tga"):SetAllPoints()
    Draggable(square, function(x, y) UseHSV(hue, x, 1 - y) end)

    local strip = CreateFrame("Frame", nil, box)
    strip:SetPoint("TOPLEFT", PAD + WIDE + 12, -48)
    strip:SetSize(22, TALL)
    UI.Picture(strip, "ARTWORK", "hue.tga"):SetAllPoints()
    hueMark = CreateFrame("Frame", nil, strip)
    hueMark:SetSize(16, 16)
    hueMark.strip = strip
    UI.Picture(hueMark, "OVERLAY", "ring.tga"):SetAllPoints()
    Draggable(strip, function(_, y) UseHSV(y, sat, val) end)

    for i, words in ipairs({ "New", "Before" }) do
        local top = -48 - (i - 1) * 71
        UI.Text(box, 12, UI.DIM, words, false, 64):SetPoint("TOPLEFT", PAD + WIDE + 48, top)
        local swatch = CreateFrame("Frame", nil, box)
        swatch:SetSize(52, 46)
        swatch:SetPoint("TOPLEFT", PAD + WIDE + 48, top - 18)
        local shape = UI.Rounded(swatch, "ARTWORK", 7, UI.TEXT)
        if i == 1 then newFill = shape else oldFill = shape end
    end

    Channel(1, "Red", { 0.90, 0.30, 0.28 }, function(v) UseRGB(v, green, blue) end)
    Channel(2, "Green", { 0.34, 0.76, 0.42 }, function(v) UseRGB(red, v, blue) end)
    Channel(3, "Blue", { 0.36, 0.56, 0.97 }, function(v) UseRGB(red, green, v) end)

    UI.Button(box, "Cancel", 96, function()
        UseRGB(old[1], old[2], old[3])
        box:Hide()
    end):SetPoint("BOTTOMLEFT", PAD, 16)
    UI.Button(box, "Done", 96, function() box:Hide() end, true):SetPoint("BOTTOMRIGHT", -PAD, 16)
    box:Hide()
end

function ns.ClosePicker() if box then box:Hide() end end

-- color: { r, g, b }. onChange(r, g, b) runs while the color is being changed.
function ns.OpenPicker(words, color, onChange, parent, y)
    if not box then Build(parent) end
    if box:IsShown() then box:Hide() return end
    old, apply = { color[1], color[2], color[3] }, onChange
    title:SetText(words)
    oldFill.Color(old)
    UseRGB(old[1], old[2], old[3], true)
    box:ClearAllPoints()
    box:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -16, y)
    box:Show()
    UI.Settle()
end
