-- The building blocks of the settings window: colors, text, rounded shapes, switches, sliders.

local _, ns = ...
local MEDIA = "Interface\\AddOns\\BlessingHelper\\media\\"
local FONTS = "Interface\\AddOns\\BlessingHelper\\fonts\\"

local function Hex(code)
    return { tonumber(code:sub(1, 2), 16) / 255, tonumber(code:sub(3, 4), 16) / 255, tonumber(code:sub(5, 6), 16) / 255 }
end

local UI = {
    MEDIA = MEDIA,
    SIDE = Hex("151824"),         -- the edge and the menu
    PAGE = Hex("1D2130"),         -- the page
    RAISED = Hex("2A3044"),       -- buttons and empty tracks
    LIFTED = Hex("3D455E"),       -- the same, pointed at or chosen
    TEXT = Hex("F1F2F7"),
    DIM = Hex("A3AAC0"),
    ACCENT = Hex("F58CBA"),       -- the paladin class color
    WARN = Hex("FFC46B"),
}
ns.UI = UI

function UI.Fill(parent, layer, color, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub or 0)
    t:SetColorTexture(color[1], color[2], color[3], 1)
    return t
end

function UI.Picture(parent, layer, file, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub or 0)
    t:SetTexture(MEDIA .. file)
    return t
end

---------------------------------------------------------------- fonts

-- The game reads an addon's own font only when something is first drawn in it, and text drawn
-- before it has finished stays blank until it is written again. So every size is drawn once
-- at login, on a frame that is shown but off the screen (a hidden one would load nothing).
local FACES = { [false] = FONTS .. "FiraSans-Regular.ttf", [true] = FONTS .. "FiraSans-SemiBold.ttf" }
local SAMPLE = "The quick brown fox jumps over the lazy dog, 0123456789 (%)"
local loader = CreateFrame("Frame", nil, UIParent)
loader:SetSize(600, 20)
loader:SetPoint("TOP", UIParent, "BOTTOM", 0, -200)
local samples = {}
for _, face in pairs(FACES) do
    for _, size in ipairs({ 12, 13, 14, 15, 18 }) do
        local f = loader:CreateFontString(nil, "OVERLAY")
        f:SetPoint("CENTER")
        f:SetWidth(600)
        f:SetFont(face, size, "")
        if f:GetFont() then
            f:SetText(SAMPLE)
            samples[#samples + 1] = f
        end
    end
end
pcall(loader.RegisterEvent, loader, "LOADING_SCREEN_DISABLED")
loader:SetScript("OnEvent", function() for _, f in ipairs(samples) do f:SetText(SAMPLE .. ".") end end)

-- The safety net: writes every text again, a moment after a window has opened. It has to be a
-- different text to count, so a space is added and taken away again.
local texts = {}
local function WriteAgain()
    local written = {}
    for _, f in ipairs(texts) do
        local words = f:GetText()
        if words and words ~= "" then
            written[f] = words
            f:SetText(words .. " ")
        end
    end
    C_Timer.After(0, function()
        for f, words in pairs(written) do
            if f:GetText() == words .. " " then f:SetText(words) end     -- unless it has changed since
        end
    end)
end
function UI.Settle()
    if not (C_Timer and C_Timer.After) then return end
    for _, seconds in ipairs({ 0, 0.2, 1, 3 }) do C_Timer.After(seconds, WriteAgain) end
end

-- width: the room for the text. align: the side it starts from.
function UI.Text(parent, size, color, words, bold, width, align)
    local f = parent:CreateFontString(nil, "OVERLAY")
    f:SetFont(FACES[bold and true or false], size, "")
    if not f:GetFont() then f:SetFont(STANDARD_TEXT_FONT, size, "") end
    f:SetWidth(width)
    f:SetJustifyH(align or "LEFT")
    f:SetWordWrap(words:find("\n") ~= nil)
    f:SetTextColor(color[1], color[2], color[3])
    f:SetText(words)
    texts[#texts + 1] = f
    return f
end

-- A filled shape with round corners that covers the frame: two crossed bars and four corners.
-- owner: draw it as part of this frame instead, to control what ends up on top.
function UI.Rounded(frame, layer, radius, color, sub, owner)
    local parts = {}
    owner = owner or frame
    for i, inset in ipairs({ { radius - 0.5, 0 }, { 0, radius - 0.5 } }) do
        local bar = UI.Fill(owner, layer, color, sub)
        bar:SetPoint("TOPLEFT", frame, "TOPLEFT", inset[1], -inset[2])
        bar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset[1], inset[2])
        parts[i] = bar
    end
    for _, corner in ipairs({ { "TOPLEFT", 0, 0 }, { "TOPRIGHT", 0.5, 0 }, { "BOTTOMLEFT", 0, 0.5 }, { "BOTTOMRIGHT", 0.5, 0.5 } }) do
        local t = UI.Picture(owner, layer, "dot.tga", sub)
        t:SetTexCoord(corner[2], corner[2] + 0.5, corner[3], corner[3] + 0.5)
        t:SetSize(radius, radius)
        t:SetPoint(corner[1], frame, corner[1])
        parts[#parts + 1] = t
    end
    local shape = {}
    function shape.Color(c)
        for i, t in ipairs(parts) do
            if i <= 2 then t:SetColorTexture(c[1], c[2], c[3], 1) else t:SetVertexColor(c[1], c[2], c[3]) end
        end
    end
    function shape.Show(on) for _, t in ipairs(parts) do t:SetShown(on) end end
    shape.Color(color)
    return shape
end

function UI.Dot(parent, layer, size, color, sub)
    local t = UI.Picture(parent, layer, "dot.tga", sub)
    t:SetSize(size, size)
    t:SetVertexColor(color[1], color[2], color[3])
    return t
end

function UI.Button(parent, words, width, onClick, strong)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 28)
    local shape = UI.Rounded(b, "BACKGROUND", 7, strong and UI.ACCENT or UI.RAISED)
    b.label = UI.Text(b, 13, strong and UI.SIDE or UI.TEXT, words, strong, width, "CENTER")
    b.label:SetPoint("CENTER")
    b:SetScript("OnEnter", function() shape.Color(strong and UI.TEXT or UI.LIFTED) end)
    b:SetScript("OnLeave", function() shape.Color(strong and UI.ACCENT or UI.RAISED) end)
    b:SetScript("OnClick", onClick)
    return b
end

-- A round button with a cross.
function UI.Close(parent, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(26, 26)
    local back = UI.Dot(b, "BACKGROUND", 26, UI.SIDE)
    back:SetPoint("CENTER")
    local cross = UI.Picture(b, "ARTWORK", "close.tga")
    cross:SetSize(16, 16)
    cross:SetPoint("CENTER")
    b:SetScript("OnEnter", function() back:SetVertexColor(UI.LIFTED[1], UI.LIFTED[2], UI.LIFTED[3]) end)
    b:SetScript("OnLeave", function() back:SetVertexColor(UI.SIDE[1], UI.SIDE[2], UI.SIDE[3]) end)
    b:SetScript("OnClick", onClick)
    return b
end

-- The sliding switch. Returns a function that shows on or off, sliding there if asked to.
function UI.Switch(parent)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(38, 20)
    s:SetPoint("RIGHT")
    local shape = UI.Rounded(s, "BACKGROUND", 10, UI.LIFTED)
    local knob = UI.Dot(s, "ARTWORK", 14, UI.TEXT)
    local at = 0
    local function Move(to)
        at = to
        knob:SetPoint("CENTER", s, "LEFT", 10 + 18 * to, 0)
    end
    return function(on, slide)
        local goal = on and 1 or 0
        shape.Color(on and UI.ACCENT or UI.LIFTED)
        if not slide then
            s:SetScript("OnUpdate", nil)
            Move(goal)
            return
        end
        s:SetScript("OnUpdate", function(_, passed)
            local step = passed / 0.12
            Move(goal > at and math.min(goal, at + step) or math.max(goal, at - step))
            if at == goal then s:SetScript("OnUpdate", nil) end
        end)
    end
end

-- A slider whose track fills up. color is the filled part. set runs only when a person moves it.
function UI.Slider(parent, width, low, high, step, color, set)
    local s = CreateFrame("Slider", nil, parent)
    s:SetSize(width, 20)
    s:SetOrientation("HORIZONTAL")
    s:EnableMouse(true)
    s:EnableMouseWheel(true)
    local track = CreateFrame("Frame", nil, s)
    track:SetPoint("LEFT")
    track:SetSize(width, 6)
    UI.Rounded(track, "BACKGROUND", 3, UI.LIFTED, 0, s)
    local filled = CreateFrame("Frame", nil, s)
    filled:SetPoint("LEFT")
    filled:SetSize(8, 6)
    UI.Rounded(filled, "BACKGROUND", 3, color, 1, s)
    -- The game draws the knob as part of the slider, so both tracks must be too, further down.
    local knob = UI.Dot(s, "OVERLAY", 16, UI.TEXT)
    s:SetThumbTexture(knob)
    s:SetMinMaxValues(low, high)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    local loading, now = false, low
    local function Show(v)
        now = v
        filled:SetSize(8 + (width - 16) * (v - low) / (high - low), 6)
    end
    s:SetScript("OnValueChanged", function(_, v)
        v = math.floor(v / step + 0.5) * step
        Show(v)
        if not loading then set(v) end
    end)
    s:SetScript("OnMouseWheel", function(_, dir) s:SetValue(math.max(low, math.min(high, now + step * dir))) end)
    function s.Load(v)
        loading = true
        s:SetValue(v)
        loading = false
        Show(v)
    end
    return s
end
