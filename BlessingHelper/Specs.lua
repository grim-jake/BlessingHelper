-- Finds out which talent tree a nearby player has put the most points in, and which
-- blessing suits it. The game answers a quiet inspect request in the background; no
-- window opens.

local _, ns = ...

-- Tree names in the game's order, and the blessing for each.
local M, W, K = "might", "wisdom", "kings"
ns.CLASSES = {
    { key = "WARRIOR", name = "Warrior", color = { 0.78, 0.61, 0.43 }, trees = { "Arms", "Fury", "Protection" },             picks = { M, M, K } },
    { key = "PALADIN", name = "Paladin", color = { 0.96, 0.55, 0.73 }, trees = { "Holy", "Protection", "Retribution" },      picks = { W, K, M } },
    { key = "HUNTER",  name = "Hunter",  color = { 0.67, 0.83, 0.45 }, trees = { "Beast Mastery", "Marksmanship", "Survival" }, picks = { M, M, M } },
    { key = "ROGUE",   name = "Rogue",   color = { 1.00, 0.96, 0.41 }, trees = { "Assassination", "Combat", "Subtlety" },    picks = { M, M, M } },
    { key = "PRIEST",  name = "Priest",  color = { 1.00, 1.00, 1.00 }, trees = { "Discipline", "Holy", "Shadow" },           picks = { W, W, W } },
    { key = "SHAMAN",  name = "Shaman",  color = { 0.25, 0.55, 0.95 }, trees = { "Elemental", "Enhancement", "Restoration" }, picks = { W, M, W } },
    { key = "MAGE",    name = "Mage",    color = { 0.41, 0.80, 0.94 }, trees = { "Arcane", "Fire", "Frost" },                picks = { W, W, W } },
    { key = "WARLOCK", name = "Warlock", color = { 0.58, 0.51, 0.79 }, trees = { "Affliction", "Demonology", "Destruction" }, picks = { W, W, W } },
    { key = "DRUID",   name = "Druid",   color = { 1.00, 0.49, 0.04 }, trees = { "Balance", "Feral Combat", "Restoration" }, picks = { W, M, W } },
}
local byKey = {}
for _, class in ipairs(ns.CLASSES) do byKey[class.key] = class end

local GAP, TIMEOUT = 2, 4               -- seconds between requests, and to wait for an answer
local RETRY, KEEP = 15, 600             -- before asking again: after no answer, after an answer

local seen = {}                         -- [guid] = { tree = 1..3 or false (no points), at = time }
local tried = {}                        -- [guid] = when we last asked
local lastAsked, lastAt, waiting = nil, -100, nil

local function Readable(v)
    return v ~= nil and not (issecretvalue and issecretvalue(v))
end
local function Ask(fn, ...)
    if not fn then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok and Readable(a) then return a, Readable(b) and b or nil end
end

function ns.Pick(db, class, tree)
    return db.picks[class.key .. tree] or class.picks[tree]
end

-- The blessing to suggest, plus a description of the player. nil while it is unknown.
function ns.Suggest(db, unit)
    local _, key = Ask(UnitClass, unit)
    local class = key and byKey[key]
    if not class then return nil end
    local guid = Ask(UnitGUID, unit)
    local info = guid and seen[guid]
    if info and info.tree then
        return ns.Pick(db, class, info.tree), class.trees[info.tree] .. " " .. class.name
    end
    -- Every spec of this class gets the same one: no need to know the talents.
    local first = ns.Pick(db, class, 1)
    if first == ns.Pick(db, class, 2) and first == ns.Pick(db, class, 3) then return first, class.name end
    return nil, class.name .. (info and ", no talents yet" or ", reading talents...")
end

-- Points per tree of the player whose inspect answer just arrived.
local function ReadTree(class)
    local config = Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID or -1
    if C_Traits.HasValidInspectData and not C_Traits.HasValidInspectData() then return nil end
    local tree = C_Traits.GetConfigInfo(config).treeIDs[1]
    local groups, ids = {}, {}
    for _, g in ipairs(C_Traits.GetGroupDisplayInfoByTreeID(tree)) do groups[#groups + 1] = g end
    if #groups ~= 3 then return nil end
    table.sort(groups, function(a, b)
        if a.orderIndex ~= b.orderIndex then return (a.orderIndex or 0) < (b.orderIndex or 0) end
        return a.groupID < b.groupID
    end)
    for i, g in ipairs(groups) do ids[i] = g.groupID end
    local spent = {}
    for _, row in ipairs(C_Traits.GetGroupCurrencyInfo(config, ids)) do
        local money = row.currencyInfos and row.currencyInfos[1]
        spent[row.traitNodeGroupID] = money and money.spent or 0
    end
    local best, points = false, 0
    for i, g in ipairs(groups) do
        if (spent[g.groupID] or 0) > points then
            best, points = i, spent[g.groupID]
            -- trust the tree's own name over its place in the list
            for n, name in ipairs(class.trees) do if g.displayName == name then best = n end end
        end
    end
    return best
end

-- You are inspecting somebody yourself: stay out of the way.
local function Busy()
    if InspectFrame and InspectFrame:IsShown() then return true end
    return PlayerSpellsFrame and PlayerSpellsFrame.IsInspecting and PlayerSpellsFrame:IsShown()
        and PlayerSpellsFrame:IsInspecting() or false
end

-- Called out of combat with the players who have icons; asks about one at a time.
function ns.InspectNearby(db, units)
    local now = GetTime()
    if not C_Traits or not C_Traits.GetGroupCurrencyInfo or not NotifyInspect then return end
    if waiting and now - lastAt > TIMEOUT then waiting = nil end
    if waiting or now - lastAt < GAP or Busy() then return end
    for unit in pairs(units) do
        local guid = Ask(UnitGUID, unit)
        local _, key = Ask(UnitClass, unit)
        local class = key and byKey[key]
        if guid and class then
            local same = ns.Pick(db, class, 1) == ns.Pick(db, class, 2) and ns.Pick(db, class, 1) == ns.Pick(db, class, 3)
            local fresh = seen[guid] and now - seen[guid].at < KEEP
            local recent = tried[guid] and now - tried[guid] < RETRY
            if not same and not fresh and not recent and Ask(CanInspect, unit, false) then
                tried[guid] = now
                waiting = guid
                NotifyInspect(unit)
                return
            end
        end
    end
end

function ns.InspectReady(guid)
    if not Readable(guid) then return end
    if waiting == guid then waiting = nil end
    if guid ~= lastAsked then return end          -- the data on hand belongs to somebody else
    local _, key = Ask(GetPlayerInfoByGUID, guid)
    local class = key and byKey[key]
    if not class then return end
    local ok, tree = pcall(ReadTree, class)
    if ok and tree ~= nil then seen[guid] = { tree = tree, at = GetTime() } end
end

-- Notices every request, also from the game and other addons, so that answers are never
-- mixed up and requests are never sent too close together.
if hooksecurefunc and NotifyInspect then
    hooksecurefunc("NotifyInspect", function(unit)
        lastAsked, lastAt = Ask(UnitGUID, unit), GetTime()
    end)
end
