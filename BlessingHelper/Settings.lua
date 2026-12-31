-- The settings window: the minimap button, /blessings, or Options > AddOns.
-- A menu on the left, a live sample that stays in view, and one short page at a time.

local _, ns = ...
local UI = ns.UI
local WIDTH, HEIGHT = 780, 580
local MENU, STAGE = 184, 168                 -- width of the menu, height of the sample
local PAGE = WIDTH - MENU - 8                -- width of the page
local INSET, ROW = 24, 36
local INNER = PAGE - 2 * INSET

local window, content, db, blessings
local refreshers = {}
local function OnRefresh(f) refreshers[#refreshers + 1] = f end

local function Changed()
    ns.Changed()
    ns.RefreshSample()
end

-- Reads and writes one setting, as a percentage if scale is 100.
local function Saved(key, scale)
    return function() return scale and db[key] * scale or db[key] end,
        function(v) db[key] = scale and v / scale or v Changed() end
end

---------------------------------------------------------------- rows

-- Pages are filled from the top. page.y is where the next row goes.
local function Row(page, words, kind, height)
    local row = CreateFrame(kind or "Frame", nil, page)
    row:SetPoint("TOPLEFT", INSET, page.y)
    row:SetSize(INNER, height or ROW)
    page.y = page.y - (height or ROW)
    row.words = UI.Text(row, 14, UI.TEXT, words, false, INNER)
    row.words:SetPoint("LEFT")
    return row
end

local function SwitchRow(page, words, get, set, note)
    local row = Row(page, words, "Button", note and 48)
    if note then
        row.words:ClearAllPoints()
        row.words:SetPoint("TOPLEFT", 0, -8)
        UI.Text(row, 12, UI.DIM, note, false, INNER):SetPoint("BOTTOMLEFT", 0, 6)
    end
    local Show = UI.Switch(row)
    row:SetScript("OnClick", function()
        set(not get())
        Show(get() and true or false, true)
    end)
    OnRefresh(function() Show(get() and true or false) end)
end

local function SliderRow(page, words, low, high, step, unit, get, set, active)
    local row = Row(page, words)
    local value = UI.Text(row, 14, UI.TEXT, "", true, 60, "RIGHT")
    value:SetPoint("RIGHT")
    local function Label(v) value:SetText(math.floor(v + 0.5) .. unit) end
    local s = UI.Slider(row, 220, low, high, step, UI.ACCENT, function(v) Label(v) set(v) end)
    s:SetPoint("RIGHT", -64, 0)
    OnRefresh(function()
        s.Load(get())
        Label(get())
        if active then                       -- faded and locked while its switch is off
            local on = active() and true or false
            row:SetAlpha(on and 1 or 0.35)
            s:EnableMouse(on)
            s:EnableMouseWheel(on)
        end
    end)
end

-- Two or three choices side by side. options: { value, label }
local function ChoiceRow(page, words, options, get, set)
    local row = Row(page, words)
    local bar = CreateFrame("Frame", nil, row)
    bar:SetSize(#options * 84 + 4, 28)
    bar:SetPoint("RIGHT")
    UI.Rounded(bar, "BACKGROUND", 8, UI.RAISED)
    local marks = {}
    local function Refresh()
        for i, o in ipairs(options) do
            local on = o[1] == get()
            marks[i].Show(on)
            marks[i].words:SetTextColor(unpack(on and UI.TEXT or UI.DIM))
        end
    end
    for i, o in ipairs(options) do
        local b = CreateFrame("Button", nil, bar)
        b:SetSize(84, 24)
        b:SetPoint("LEFT", 2 + (i - 1) * 84, 0)
        marks[i] = UI.Rounded(b, "BACKGROUND", 6, UI.LIFTED)
        marks[i].words = UI.Text(b, 13, UI.DIM, o[2], false, 84, "CENTER")
        marks[i].words:SetPoint("CENTER")
        b:SetScript("OnClick", function() set(o[1]) Refresh() end)
    end
    OnRefresh(Refresh)
end

-- A dot for every color in ns.COLORS, with a ring around the chosen one.
local function DotsRow(page, words, get, set)
    local row = Row(page, words)
    local rings = {}
    local function Refresh() for i, c in ipairs(ns.COLORS) do rings[i]:SetShown(c.key == get()) end end
    for i, c in ipairs(ns.COLORS) do
        local b = CreateFrame("Button", nil, row)
        b:SetSize(28, 28)
        b:SetPoint("RIGHT", -(#ns.COLORS - i) * 32 + 2, 0)
        rings[i] = UI.Dot(b, "BACKGROUND", 26, UI.TEXT)
        rings[i]:SetPoint("CENTER")
        UI.Dot(b, "BORDER", 22, UI.PAGE):SetPoint("CENTER")
        UI.Dot(b, "ARTWORK", 18, c):SetPoint("CENTER")
        b:SetScript("OnClick", function() set(c.key) Refresh() end)
    end
    OnRefresh(Refresh)
end

-- The current color and a paint palette. Either one opens the color picker.
local function ColorRow(page, words, key)
    local row = Row(page, words)
    local current
    local function Refresh() current.Color(db[key]) end
    local function Open()
        ns.OpenPicker(words, db[key], function(red, green, blue)
            db[key] = { red, green, blue }   -- always a new table: the defaults stay untouched
            Refresh()
            Changed()
        end, content, -(STAGE + 8))
    end
    local palette = UI.Button(row, "", 34, Open)
    palette:SetPoint("RIGHT")
    local art = UI.Picture(palette, "ARTWORK", "palette.tga")
    art:SetPoint("CENTER")
    art:SetSize(24, 24)
    local swatch = CreateFrame("Button", nil, row)
    swatch:SetSize(52, 28)
    swatch:SetPoint("RIGHT", -40, 0)
    current = UI.Rounded(swatch, "ARTWORK", 7, UI.TEXT)
    swatch:SetScript("OnClick", Open)
    OnRefresh(Refresh)
end

---------------------------------------------------------------- pages

local PICKS = {
    might = { "Might", { 1.00, 0.55, 0.45 }, "wisdom" },
    wisdom = { "Wisdom", { 0.50, 0.78, 1.00 }, "kings" },
    kings = { "Kings", { 1.00, 0.82, 0.35 }, "might" },
}

-- Which blessing suits which spec: a line per class, and a click moves a spec to the next one.
local function SpecTable(page)
    local top = Row(page, "Click a spec to change its blessing", nil, 40)
    top.words:SetTextColor(unpack(UI.DIM))
    UI.Button(top, "Reset list", 92, function()
        wipe(db.picks)
        ns.Changed()
        ns.RefreshSettings()
    end):SetPoint("RIGHT")
    for _, class in ipairs(ns.CLASSES) do
        local row = Row(page, class.name, nil, 28)
        row.words:SetTextColor(unpack(class.color))
        for tree, name in ipairs(class.trees) do
            local b = CreateFrame("Button", nil, row)
            b.specKey = class.key .. tree
            b:SetSize(148, 24)
            b:SetPoint("LEFT", 88 + (tree - 1) * 152, 0)
            local shape = UI.Rounded(b, "BACKGROUND", 6, UI.RAISED)
            UI.Text(b, 12, UI.TEXT, name, false, 120):SetPoint("LEFT", 9, 0)
            b.label = UI.Text(b, 12, UI.TEXT, "", true, 90, "RIGHT")
            b.label:SetPoint("RIGHT", -9, 0)
            local function Refresh()
                local p = PICKS[ns.Pick(db, class, tree)]
                b.label:SetText(p[1])
                b.label:SetTextColor(unpack(p[2]))
            end
            b:SetScript("OnEnter", function() shape.Color(UI.LIFTED) end)
            b:SetScript("OnLeave", function() shape.Color(UI.RAISED) end)
            b:SetScript("OnClick", function()
                local nextUp = PICKS[ns.Pick(db, class, tree)][3]
                db.picks[b.specKey] = nextUp ~= class.picks[tree] and nextUp or nil
                Refresh()
                ns.Changed()
            end)
            OnRefresh(Refresh)
        end
    end
end

local PAGES = {
    { "Who gets icons", function(page)
        SwitchRow(page, "Only my party or raid", Saved("groupOnly"))
        SwitchRow(page, "Skip players flagged for PvP", Saved("skipPvP"))
        SliderRow(page, "Show icons within", 1, 40, 1, " yd", Saved("range"))
        SwitchRow(page, "Use a different distance in cities", function() return db.cityOn end,
            function(v) db.cityOn = v Changed() ns.RefreshSettings() end)
        local get, set = Saved("cityRange")
        SliderRow(page, "In cities, show icons within", 1, 40, 1, " yd", get, set, function() return db.cityOn end)
        SwitchRow(page, "Friendly nameplates", ns.PlatesOn, function(v) ns.SetPlates(v) ns.RefreshSettings() end,
            "Icons sit on top of nameplates, so these need to be on.")
    end },
    { "Appearance", function(page)
        ChoiceRow(page, "Icon shape", { { "round", "Round" }, { "square", "Square" } }, Saved("shape"))
        SliderRow(page, "Icon size", 50, 200, 5, "%", Saved("size", 100))
        SliderRow(page, "Icon opacity", 20, 100, 5, "%", Saved("opacity", 100))
        SliderRow(page, "Space between icons", 0, 24, 1, "", Saved("gap"))
        SliderRow(page, "Height above the name", -40, 100, 5, "", Saved("height"))
        SliderRow(page, "Timer text size", 10, 26, 1, "", Saved("text"))
        DotsRow(page, "Timer color in the last minute", Saved("urgentColor"))
        ColorRow(page, "Pulse color", "pulseColor")
        SwitchRow(page, "Bolder, higher-contrast timers", Saved("bold"))
        SwitchRow(page, "Letters above icons (M, W, K)", Saved("letters"))
    end },
    { "Suggestions", function(page)
        SwitchRow(page, "Pulse the best blessing for their spec", Saved("suggest"))
        SpecTable(page)
    end },
    { "General", function(page)
        SwitchRow(page, "Tooltips when I point at an icon", Saved("tooltips"))
        local get, set = Saved("bigClicks")
        SwitchRow(page, "Bigger click area", get, set, "Easier to hit: each icon also reacts just outside its edge.")
        SwitchRow(page, "Minimap button", Saved("minimap"))
        ChoiceRow(page, "Size of this window", { { 1, "Normal" }, { 1.2, "Large" }, { 1.4, "Largest" } },
            function() return db.windowSize end, function(v) db.windowSize = v ns.RefreshSettings() end)
        UI.Button(Row(page, "Put every setting back, except the spec list"), "Reset to defaults", 140,
            function() ns.Reset() end):SetPoint("RIGHT")
        page.y = page.y - 16
        local about = Row(page, "A gold edge means you cast it. Each player can only have one blessing\nfrom you, so a new one replaces your last.", nil, 40)
        about.words:SetTextColor(unpack(UI.DIM))
    end },
}

---------------------------------------------------------------- the sample

local function BuildStage()
    local stage = CreateFrame("Frame", nil, content)
    stage:SetPoint("TOPLEFT")
    stage:SetSize(PAGE, STAGE)
    if stage.SetClipsChildren then stage:SetClipsChildren(true) end
    UI.Picture(stage, "BACKGROUND", "scene.tga"):SetAllPoints()

    local world = CreateFrame("Frame", nil, stage)      -- shrinks if big icons would not fit
    world:SetSize(10, 10)
    local bar = CreateFrame("Frame", nil, world)
    bar:SetSize(104, 7)
    bar:SetPoint("BOTTOM")
    UI.Rounded(bar, "BACKGROUND", 3.5, { 0.36, 0.80, 0.47 })
    local name = UI.Text(world, 13, UI.TEXT, "Nearby player", true, 200, "CENTER")
    name:SetPoint("BOTTOM", bar, "TOP", 0, 3)
    local set = CreateFrame("Frame", nil, world)
    local states = { { has = false }, { has = true, left = 42 * 60 }, { has = true, left = 35, mine = true } }
    local icons = {}
    for i, state in ipairs(states) do
        local b = ns.NewIcon(set, nil, blessings[i].letter)
        b:EnableMouse(false)
        b.state = state
        icons[i] = b
    end

    local warning = CreateFrame("Frame", nil, stage)
    warning:SetSize(386, 28)
    warning:SetPoint("TOPLEFT", 12, -12)
    UI.Rounded(warning, "BACKGROUND", 7, UI.SIDE)
    UI.Text(warning, 13, UI.WARN, "Friendly nameplates are off, so no icons can show.", false, 340):SetPoint("LEFT", 12, 0)
    local fix = UI.Button(warning, "Turn on", 66, function() ns.SetPlates(true) ns.RefreshSettings() end)
    fix:SetPoint("RIGHT")

    function ns.RefreshSample()
        local size = ns.ICON_SIZE
        local tall = 28 + db.height + (size + (db.letters and 20 or 4)) * db.size
        local fit = math.min(1, (STAGE - 84) / math.max(tall, 1))
        world:SetScale(fit)
        world:ClearAllPoints()
        world:SetPoint("BOTTOM", stage, "BOTTOM", 0, 78 / fit)
        set:SetSize(3 * size + 2 * db.gap, size)
        set:SetScale(db.size)
        set:SetAlpha(db.enabled and db.opacity or 0)
        set:ClearAllPoints()
        set:SetPoint("BOTTOM", world, "BOTTOM", 0, (28 + db.height) / db.size)
        for i, b in ipairs(icons) do
            b:ClearAllPoints()
            b:SetPoint("LEFT", (i - 1) * (size + db.gap), 0)
            b.icon:SetTexture(blessings[i].icon or 134400)
            b.Style(db)
            b.Paint(b.state, db.suggest and not b.state.has)
        end
        warning:SetShown(not ns.PlatesOn())
    end
    OnRefresh(ns.RefreshSample)
    UI.Close(stage, function() window:Hide() end):SetPoint("TOPRIGHT", -12, -12)
end

---------------------------------------------------------------- the window

local function BuildMenu()
    UI.Text(window, 18, UI.TEXT, "Blessing Helper", true, MENU - 22):SetPoint("TOPLEFT", 20, -24)
    local items, frames = {}, {}
    local function Open(which)
        ns.ClosePicker()
        for i, item in ipairs(items) do
            item.shape.Show(i == which)
            item.words:SetTextColor(unpack(i == which and UI.TEXT or UI.DIM))
            frames[i]:SetShown(i == which)
        end
    end
    for i, entry in ipairs(PAGES) do
        local page = CreateFrame("Frame", nil, content)
        page:SetPoint("TOPLEFT", 0, -STAGE)
        page:SetSize(PAGE, HEIGHT - 16 - STAGE)
        page.y = -14
        entry[2](page)
        frames[i] = page

        local b = CreateFrame("Button", nil, window)
        b:SetSize(MENU - 20, 34)
        b:SetPoint("TOPLEFT", 10, -64 - (i - 1) * 38)
        local item = { shape = UI.Rounded(b, "BACKGROUND", 8, UI.RAISED), words = UI.Text(b, 14, UI.DIM, entry[1], false, MENU - 36) }
        item.words:SetPoint("LEFT", 12, 0)
        b:SetScript("OnEnter", function() item.words:SetTextColor(unpack(UI.TEXT)) end)
        b:SetScript("OnLeave", function() if not frames[i]:IsShown() then item.words:SetTextColor(unpack(UI.DIM)) end end)
        b:SetScript("OnClick", function() Open(i) end)
        items[i] = item
    end
    ns.OpenPage = Open
    Open(1)

    -- the main switch, always in reach
    local main = CreateFrame("Button", nil, window)
    main:SetSize(MENU - 40, 36)
    main:SetPoint("BOTTOMLEFT", 22, 12)
    UI.Text(main, 14, UI.TEXT, "Show icons", false, 100):SetPoint("LEFT")
    local Show = UI.Switch(main)
    main:SetScript("OnClick", function()
        db.enabled = not db.enabled
        Changed()
        Show(db.enabled, true)
    end)
    OnRefresh(function() Show(db.enabled) end)
end

local function Build()
    window = CreateFrame("Frame", "BlessingHelperSettings", UIParent)
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    UI.Rounded(window, "BACKGROUND", 16, UI.SIDE)
    if UISpecialFrames then table.insert(UISpecialFrames, "BlessingHelperSettings") end  -- Esc closes it

    content = CreateFrame("Frame", nil, window)
    content:SetPoint("TOPLEFT", MENU, -8)
    content:SetSize(PAGE, HEIGHT - 16)
    UI.Rounded(content, "BACKGROUND", 12, UI.PAGE)
    BuildStage()
    BuildMenu()

    window:SetScript("OnShow", function() ns.RefreshSettings() UI.Settle() end)
    window:SetScript("OnHide", function() ns.ClosePicker() end)
    window:Hide()
end

function ns.RefreshSettings()
    if not window then return end
    -- never larger than the screen
    local wide, tall = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
    local most = wide > 0 and tall > 0 and math.min(wide / WIDTH, tall / HEIGHT) * 0.97 or db.windowSize
    window:SetScale(math.min(db.windowSize, most))
    for _, f in ipairs(refreshers) do f() end
end

function ns.CloseSettings()
    if window then window:Hide() end
end

function ns.ToggleSettings(saved, list)
    db, blessings = saved, list
    if not window then Build() end
    window:SetShown(not window:IsShown())
end

-- A page under Options > AddOns with a button that opens the window.
function ns.AddToGameOptions(open)
    if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    pcall(function()
        local page = CreateFrame("Frame")
        page:Hide()
        UI.Text(page, 18, UI.TEXT, "Blessing Helper", true, 300):SetPoint("TOPLEFT", 16, -16)
        UI.Button(page, "Open settings", 130, function()
            if SettingsPanel and not InCombatLockdown() then HideUIPanel(SettingsPanel) end
            open()
        end, true):SetPoint("TOPLEFT", 16, -48)
        Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(page, "Blessing Helper"))
    end)
end
