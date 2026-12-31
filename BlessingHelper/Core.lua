-- Blessing Helper: Might, Wisdom and Kings above the head of every player within the
-- distance you choose, while nobody involved is fighting. Click an icon to give that blessing.
--
-- What the game allows shapes how this works:
--   * An addon can only place things above a player through that player's nameplate, so
--     friendly nameplates must be on. Dungeons and raids keep them off limits to addons.
--   * A click cannot cast "at a nameplate". Group members are cast on directly. Anyone
--     else is targeted by name, blessed, and then you get your old target back.
--   * None of it can change in combat, so everything is put away when a fight starts.

local ADDON, ns = ...

local BLESSINGS = {
    { key = "might", letter = "M", ids = { 19740, 19834, 19835, 19836, 19837, 19838, 25291 },
      levels = { 4, 12, 22, 32, 42, 52, 60 }, greater = { 25782, 25916 } },
    { key = "wisdom", letter = "W", ids = { 19742, 19850, 19852, 19853, 19854, 25290 },
      levels = { 14, 24, 34, 44, 54, 60 }, greater = { 25894, 25918 } },
    { key = "kings", letter = "K", ids = { 20217 }, levels = { 20 }, greater = { 25898 } },
}
local NAME_DROP = 25            -- a nameplate reaches this far above the name written on it
local LEVEL_GAP = 10           -- a rank only works on players up to 10 levels below it
-- For anyone outside your group the game only answers "is this item in range?", so these
-- are the distances that can be checked, longest first, each with items that reach that far.
-- (Item list from LibRangeCheck-3.0, MIT licence.) 8 yards is the duel distance.
local STEPS = {
    { 40, { 1713, 5205, 5323, 8346, 11562, 18640 } },
    { 35, { 18904 } },
    { 30, { 954, 955, 1180, 1181, 1477, 1478 } },
    { 25, { 13289 } },
    { 20, { 12450, 12451, 12455, 12457, 12458, 12460 } },
    { 15, { 1251, 2581, 3530, 3531, 6450, 6451 } },
    { 10, { 21267, 17626, 17689, 23164 } },
    { 8, {} },
    { 5, { 1970, 8149, 15826, 16308, 16991, 17117 } },
}
local DEFAULTS = {
    shape = "round", enabled = true, range = 10, cityOn = false, cityRange = 5, groupOnly = false, skipPvP = false, tooltips = true,
    size = 1, opacity = 1, gap = 6, height = 0, text = 15,
    letters = false, bold = false, bigClicks = false, urgentColor = "orange",
    suggest = true, pulseColor = { 0.55, 0.88, 1 }, windowSize = 1, minimap = true, minimapAngle = 215,
}

local db
local plates = {}              -- [unit] = true for every nameplate on screen
local sets, spare = {}, {}     -- [unit] = the three icons above that player
local byName, byID = {}, {}    -- which blessing a buff is
local rangeBy = "nothing yet"
local reach, inCity = 10, false    -- the distance in use right now, and whether you are in a city

local function Print(msg) print("|cffffd36bBlessing Helper:|r " .. msg) end

local function Readable(v)
    return v ~= nil and not (issecretvalue and issecretvalue(v))
end

-- The answers of a game function, or nil if it is missing, hidden from addons or fails.
local function Ask(fn, ...)
    if not fn then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok and Readable(a) then return a, Readable(b) and b or nil end
end

---------------------------------------------------------------- your blessings

local function Knows(id)
    return Ask(IsPlayerSpell, id) or Ask(C_SpellBook and C_SpellBook.IsSpellKnown, id) or false
end

local function LoadSpells()
    for _, blessing in ipairs(BLESSINGS) do
        blessing.known = 0
        for rank, id in ipairs(blessing.ids) do
            byID[id] = blessing
            if Knows(id) then blessing.known = rank end
        end
        blessing.name = Ask(C_Spell.GetSpellName, blessing.ids[1])
        blessing.icon = Ask(C_Spell.GetSpellTexture, blessing.ids[1])
        if blessing.name then byName[blessing.name] = blessing end
        for _, id in ipairs(blessing.greater) do
            byID[id] = blessing
            local name = Ask(C_Spell.GetSpellName, id)
            if name then byName[name] = blessing end
        end
    end
end

-- The spell to write in the cast line for somebody of this level, or nil and why not.
local function SpellFor(blessing, level)
    if blessing.known == 0 or not blessing.name then return nil, "You have not learned this yet." end
    local rank = blessing.known
    if level and level > 0 then
        while rank > 0 and blessing.levels[rank] - LEVEL_GAP > level do rank = rank - 1 end
        if rank == 0 then return nil, "This player's level is too low." end
    end
    if rank == blessing.known then return blessing.name end        -- no rank means your best
    local words = Ask(C_Spell.GetSpellSubtext, blessing.ids[rank])
    if not words or words == "" then words = "Rank " .. rank end
    return ("%s(%s)"):format(blessing.name, words)
end

---------------------------------------------------------------- other players

-- Forever gives players a surname, which comes back second. Targeting needs both.
local function FullName(unit)
    local first, last = Ask(UnitName, unit)
    if first and last and last ~= "" then return first .. " " .. last end
    return first
end

local function GroupUnit(unit)
    if not (Ask(UnitInParty, unit) or Ask(UnitInRaid, unit)) then return nil end
    local size = Ask(GetNumGroupMembers) or 0
    if size == 0 then return nil end
    local raid = Ask(IsInRaid)
    for i = 1, raid and size or size - 1 do
        local member = (raid and "raid" or "party") .. i
        if Ask(UnitIsUnit, unit, member) then return member end
    end
end

-- Cities are recognized by Trade chat: the game connects it when you walk into a city and
-- disconnects it when you leave. (Resting is no help: inns count as resting too.)
local TRADE = 2                    -- the game's own number for Trade, the same in every language
local tradeHeard                   -- the last connect (true) or disconnect (false) notice
local cityBy = "Trade chat"

-- true or false for connected, nil if you have left the Trade channel altogether
local function TradeConnected()
    local list = { pcall(GetChannelList) }          -- worked, then number, name, disabled, ...
    if not list[1] then return nil end
    for i = 3, #list, 3 do
        local name = list[i]
        if Readable(name) and type(name) == "string" then
            local info = Ask(C_ChatInfo and C_ChatInfo.GetChannelInfoFromIdentifier, name)
            local id = info and Readable(info.zoneChannelID) and info.zoneChannelID
            if id == TRADE or (not id or id == 0) and name:find("^Trade %- ") then
                return not list[i + 1] and tradeHeard ~= false
            end
        end
    end
end

-- Only for people who have left Trade: the maps of the six old capitals.
local CITY_MAPS = { [1453] = true, [1454] = true, [1455] = true, [1456] = true, [1457] = true, [1458] = true }
local function OnCityMap()
    local map = Ask(C_Map and C_Map.GetBestMapForUnit, "player")
    for _ = 1, 4 do                                 -- part of a city can have its own map
        if not map or map == 0 then return false end
        if CITY_MAPS[map] then return true end
        local info = Ask(C_Map.GetMapInfo, map)
        map = info and info.parentMapID
    end
    return false
end

local function UpdateReach()
    inCity = TradeConnected()
    cityBy = inCity == nil and "map, you are not in Trade chat" or "Trade chat"
    if inCity == nil then inCity = OnCityMap() end
    reach = db.cityOn and inCity and db.cityRange or db.range
end

local function Dueling(unit) return Ask(CheckInteractDistance, unit, 3) and true or false end

local function InRange(unit, member)
    if member and UnitPosition then      -- the game gives positions for your own group
        local ok, y1, x1, _, map1 = pcall(UnitPosition, "player")
        local ok2, y2, x2, _, map2 = pcall(UnitPosition, member)
        if ok and ok2 and Readable(y1) and Readable(x1) and Readable(y2) and Readable(x2) and map1 == map2 then
            rangeBy = "position"
            return (x1 - x2) ^ 2 + (y1 - y2) ^ 2 <= reach * reach
        end
    end
    -- The longest distance that fits your setting and that the game answers for.
    local wanted = math.max(reach, 5)
    for _, step in ipairs(STEPS) do
        local yards = step[1]
        if yards <= wanted then
            for _, item in ipairs(step[2]) do
                local near = Ask(C_Item and C_Item.IsItemInRange, item, unit)
                if near ~= nil then
                    rangeBy = ("item %d, %d yards"):format(item, yards)
                    return near or yards >= 8 and Dueling(unit)
                end
            end
            if yards == 8 then break end
        end
    end
    rangeBy = "duel distance"
    return Dueling(unit)
end

-- nil if this player should get icons, otherwise the reason they do not.
local function WhyNot(unit)
    if not Ask(UnitIsPlayer, unit) then return "not a player" end
    if Ask(UnitIsUnit, unit, "player") then return "that is you" end
    if not Ask(UnitCanAssist, "player", unit) then return "cannot be blessed by you" end
    if Ask(UnitIsDeadOrGhost, unit) then return "dead" end
    if Ask(UnitAffectingCombat, unit) then return "in combat" end
    local member = GroupUnit(unit)
    if db.groupOnly and not member then return "not in your group" end
    if db.skipPvP and Ask(UnitIsPVP, unit) and not Ask(UnitIsPVP, "player") then return "flagged for PvP" end
    if not InRange(unit, member) then return ("more than %d yards away"):format(reach) end
    return nil, member
end

-- Which blessings are on this player. nil if the game is hiding buffs right now.
local function ReadBlessings(unit)
    local found, now = {}, GetTime()
    for i = 1, 80 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
        if not ok then return nil end
        if aura == nil then break end
        if not Readable(aura) or not (Readable(aura.name) or Readable(aura.spellId)) then return nil end
        local blessing = Readable(aura.spellId) and byID[aura.spellId]
            or Readable(aura.name) and byName[aura.name]
        if blessing then
            local ends = Readable(aura.expirationTime) and aura.expirationTime > 0 and aura.expirationTime or nil
            local old = found[blessing]
            if not old or (ends or 0) > (old.ends or 0) then
                local source = Readable(aura.sourceUnit) and aura.sourceUnit
                found[blessing] = { has = true, ends = ends, mine = source and Ask(UnitIsUnit, source, "player") or false }
            end
        end
    end
    for _, state in pairs(found) do state.left = state.ends and math.max(0, state.ends - now) or nil end
    return found
end

---------------------------------------------------------------- clicking

local function Macro(set, blessing)
    local spell = SpellFor(blessing, Ask(UnitLevel, set.unit))
    local name = FullName(set.unit)
    if not spell or not name then return "" end
    if set.member then
        return ("/cast [@%s,help,nodead] %s"):format(set.member, spell)
    end
    if Ask(UnitIsUnit, set.unit, "target") then
        return "/cast [help,nodead] " .. spell
    end
    return table.concat({
        "/cleartarget",
        "/targetexact " .. name,
        "/target [noexists] " .. name,
        "/cast [help,nodead] " .. spell,
        Ask(UnitExists, "target") and "/targetlasttarget" or "/cleartarget",
    }, "\n")
end

local function ShowTooltip(button)
    local set, blessing = button.set, button.blessing
    if not set.unit or not GameTooltip or not db.tooltips then return end
    -- Attached to the cursor: a tooltip attached to anything on a nameplate breaks later.
    GameTooltip:SetOwner(UIParent, "ANCHOR_CURSOR")
    GameTooltip:AddLine(blessing.name or blessing.key, 1, 0.82, 0.3)
    GameTooltip:AddLine(FullName(set.unit) or "?", 1, 1, 1)
    if db.suggest then
        local best, who = ns.Suggest(db, set.unit)
        if who then GameTooltip:AddLine(who, 0.7, 0.7, 0.7) end
        if best == blessing.key then GameTooltip:AddLine("Suggested for this player", 1, 0.82, 0.3) end
    end
    local state = button.state
    if state and state.has then
        GameTooltip:AddLine(state.mine and "Cast by you" or "Cast by another paladin", 0.7, 0.7, 0.7)
    end
    local _, problem = SpellFor(blessing, Ask(UnitLevel, set.unit))
    local reach = Ask(C_Spell.IsSpellInRange, blessing.name, set.unit)
    if not problem and (reach == false or reach == 0) then problem = "Too far away to bless. Move closer." end
    if problem then GameTooltip:AddLine(problem, 1, 0.4, 0.3)
    else GameTooltip:AddLine("Click to bless", 0.5, 1, 0.5) end
    if Ask(UnitIsPVP, set.unit) and not Ask(UnitIsPVP, "player") then
        GameTooltip:AddLine("Flagged for PvP: blessing them can flag you too.", 1, 0.4, 0.3)
    end
    GameTooltip:Show()
end

---------------------------------------------------------------- icons above heads

local function NewSet()
    local set = CreateFrame("Frame", nil, UIParent)
    set:SetFrameStrata("LOW")
    set.icons = {}
    for i, blessing in ipairs(BLESSINGS) do
        local b = ns.NewIcon(set, "SecureActionButtonTemplate", blessing.letter)
        b.set, b.blessing = set, blessing
        -- Forever's secure buttons only act when the mouse button goes down.
        b:RegisterForClicks("LeftButtonDown")
        b:SetAttribute("useOnKeyDown", true)
        b:SetAttribute("type1", "macro")
        if b.SetPassThroughButtons then pcall(b.SetPassThroughButtons, b, "RightButton") end  -- keep turning the camera
        b:SetScript("PreClick", function(self)
            if not InCombatLockdown() and set.unit then
                self:SetAttribute("macrotext1", Macro(set, blessing))
            end
        end)
        b:SetScript("OnEnter", ShowTooltip)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        set.icons[i] = b
    end
    return set
end

local function Release(unit)
    local set = sets[unit]
    if not set then return end
    sets[unit] = nil
    for _, b in ipairs(set.icons) do b:SetAttribute("macrotext1", "") end
    set:Hide()
    set:ClearAllPoints()
    set.unit, set.member, set.plate = nil, nil, nil
    spare[#spare + 1] = set
end

local function ReleaseAll()
    for unit in pairs(sets) do Release(unit) end
end

local function Place(set)
    local step = ns.ICON_SIZE + db.gap
    set:SetSize(3 * ns.ICON_SIZE + 2 * db.gap, ns.ICON_SIZE)
    for i, b in ipairs(set.icons) do
        b:ClearAllPoints()
        b:SetPoint("LEFT", set, "LEFT", (i - 1) * step, 0)
        -- A bigger click area reaches halfway to the next icon, and a bit above and below.
        local side, tall = db.bigClicks and -db.gap / 2 or 0, db.bigClicks and -10 or 0
        b:SetHitRectInsets(side, side, tall, tall)
        b.Style(db)
    end
    set:SetScale(db.size)
    set:SetAlpha(db.opacity)
    set:ClearAllPoints()
    set:SetPoint("BOTTOM", set.plate, "TOP", 0, (4 + db.height - NAME_DROP) / db.size)
end

local function Paint(set, found)
    local best = db.suggest and ns.Suggest(db, set.unit)
    for _, b in ipairs(set.icons) do
        b.icon:SetTexture(b.blessing.icon or 134400)
        b.state = found[b.blessing] or { has = false }
        b.Paint(b.state, best == b.blessing.key and not b.state.has and b.blessing.known > 0)
    end
end

local function UpdateUnit(unit)
    local reason, member = WhyNot(unit)
    local plate = not reason and Ask(C_NamePlate.GetNamePlateForUnit, unit)
    local found = plate and ReadBlessings(unit)
    if not found then Release(unit) return end
    local set = sets[unit]
    if not set then
        set = table.remove(spare) or NewSet()
        sets[unit] = set
        set.unit = unit
    end
    set.member = member
    if set.plate ~= plate then
        set.plate = plate
        Place(set)
    end
    Paint(set, found)
    set:Show()
end

local function Update()
    if InCombatLockdown() then return end          -- already put away when the fight began
    if not db.enabled or Ask(UnitIsDeadOrGhost, "player") then ReleaseAll() return end
    UpdateReach()
    for unit in pairs(sets) do if not plates[unit] then Release(unit) end end
    for unit in pairs(plates) do UpdateUnit(unit) end
    if db.suggest then ns.InspectNearby(db, sets) end
end

---------------------------------------------------------------- friendly nameplates

local function PlateSetting()
    for _, name in ipairs({ "nameplateShowFriendlyPlayers", "nameplateShowFriends" }) do
        local value = Ask(C_CVar and C_CVar.GetCVar or GetCVar, name)
        if value then return name, value ~= "0" end
    end
end

function ns.PlatesOn()
    local _, on = PlateSetting()
    return on or false
end

function ns.SetPlates(on)
    if InCombatLockdown() then Print("that can only be changed out of combat") return end
    local name = PlateSetting()
    if name then pcall(C_CVar and C_CVar.SetCVar or SetCVar, name, on and "1" or "0") end
end

---------------------------------------------------------------- commands and startup

function ns.Changed()              -- a setting was changed
    ns.UpdateMinimapButton(db)
    if InCombatLockdown() then return end
    for _, set in pairs(sets) do Place(set) end
    Update()
end

local function Status()
    local seen, shown = 0, 0
    for _ in pairs(plates) do seen = seen + 1 end
    for _ in pairs(sets) do shown = shown + 1 end
    Print(("friendly nameplates %s | nameplates seen %d | players with icons %d | range by %s"):format(
        ns.PlatesOn() and "on" or "OFF", seen, shown, rangeBy))
    UpdateReach()
    Print(("showing icons within %d yards | in a city: %s (by %s)"):format(reach, inCity and "yes" or "no", cityBy))
    for _, blessing in ipairs(BLESSINGS) do
        Print(("%s: %s"):format(blessing.name or blessing.key, blessing.known > 0 and "rank " .. blessing.known or "not learned"))
    end
    if not Ask(UnitExists, "target") then Print("target a player and run this again to see why they have no icons") return end
    local unit
    for u in pairs(plates) do if Ask(UnitIsUnit, u, "target") then unit = u end end
    if not unit then Print("target: the game shows no nameplate for them") return end
    local reason = WhyNot(unit)
    if not reason and not Ask(C_NamePlate.GetNamePlateForUnit, unit) then reason = "their nameplate is off limits to addons here" end
    if not reason and not ReadBlessings(unit) then reason = "the game is hiding their buffs right now" end
    Print("target: " .. (reason or "gets icons"))
    local best, who = ns.Suggest(db, unit)
    if who then Print(("target: %s, suggested blessing: %s"):format(who, best or "not known yet")) end
end

function ns.OpenSettings() if ns.active then ns.ToggleSettings(db, BLESSINGS) end end
BlessingHelper_OpenSettings = ns.OpenSettings

function ns.SetEnabled(on)
    db.enabled = on
    ns.Changed()
    ns.RefreshSettings()
end

function ns.Reset()
    ns.ClosePicker()
    for k, v in pairs(DEFAULTS) do if k ~= "minimapAngle" then db[k] = v end end
    ns.Changed()
    ns.RefreshSettings()
end

SLASH_BLESSINGHELPER1 = "/blessings"
SLASH_BLESSINGHELPER2 = "/blessinghelper"
SlashCmdList.BLESSINGHELPER = function(msg)
    msg = (msg or ""):lower():match("^%s*(%S*)")
    if not ns.active then Print("only active on paladins")
    elseif msg == "" then ns.OpenSettings()
    elseif msg == "status" then Status()
    elseif msg == "on" or msg == "off" then
        ns.SetEnabled(msg == "on")
        Print(msg)
    elseif msg == "minimap" then
        db.minimap = not db.minimap
        ns.Changed()
        ns.RefreshSettings()
        Print("minimap button " .. (db.minimap and "shown" or "hidden"))
    else Print("/blessings opens the settings. Also: /blessings on | off | minimap | status") end
end

local handlers = {}
function handlers.NAME_PLATE_UNIT_ADDED(unit) if Readable(unit) then plates[unit] = true end end
function handlers.NAME_PLATE_UNIT_REMOVED(unit)
    if not Readable(unit) then return end
    plates[unit] = nil
    if not InCombatLockdown() then Release(unit) end
end
-- Fires just before the game locks secure buttons, so they can still be put away.
function handlers.PLAYER_REGEN_DISABLED()
    ReleaseAll()
    ns.CloseSettings()
end
handlers.SPELLS_CHANGED = LoadSpells
handlers.INSPECT_READY = ns.InspectReady
function handlers.CHAT_MSG_CHANNEL_NOTICE(notice, _, _, _, _, _, zoneChannel)
    if not (Readable(notice) and Readable(zoneChannel)) or zoneChannel ~= TRADE then return end
    if notice == "YOU_CHANGED" or notice == "YOU_JOINED" then tradeHeard = true
    elseif notice == "YOU_LEFT" or notice == "SUSPENDED" then tradeHeard = false end
end
function handlers.PLAYER_ENTERING_WORLD()
    tradeHeard = nil               -- after a loading screen, start from the channel list
    LoadSpells()
    if not InCombatLockdown() then ReleaseAll() end
    if C_Item and C_Item.RequestLoadItemDataByID then
        for _, step in ipairs(STEPS) do
            for _, item in ipairs(step[2]) do pcall(C_Item.RequestLoadItemDataByID, item) end
        end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, ...)
    if event ~= "ADDON_LOADED" then return handlers[event](...) end
    if ... ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    BlessingHelperDB = BlessingHelperDB or {}
    db = BlessingHelperDB
    -- Up to 1.6.1 a height of 0 was too high and -25 sat right above the name. Now 0 does.
    if not db.heightFromName then
        if db.height and db.height ~= 0 then db.height = math.min(100, db.height + NAME_DROP) end
        db.heightFromName = true
    end
    for k, v in pairs(DEFAULTS) do if db[k] == nil then db[k] = v end end
    db.picks = db.picks or {}          -- your own choices per spec
    local _, class = UnitClass("player")
    if class ~= "PALADIN" then return end
    ns.active = true
    LoadSpells()
    for name in pairs(handlers) do self:RegisterEvent(name) end
    ns.AddToGameOptions(ns.OpenSettings)
    ns.UpdateMinimapButton(db)
    if not ns.PlatesOn() then
        Print("friendly nameplates are off, so no icons can show. Turn them on in /blessings.")
    end
    local wait = 0
    self:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - elapsed
        if wait > 0 then return end
        wait = 0.2
        Update()
    end)
end)
