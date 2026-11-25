-- Stonedeep: an idle mining game for travel downtime.
-- Click the rock to mine it, buy upgrades with ore, dig deeper.
-- Drills keep working while the window is closed (and while you're offline).

local ADDON, ns = ...
local floor, min, max, random = math.floor, math.min, math.max, math.random

--------------------------------------------------------------------
-- Tuning: tweak these to change the game's pacing
--------------------------------------------------------------------
local T = {
    hpBase = 8,     hpGrowth = 1.10,   -- block HP = hpBase * hpGrowth^(depth-1)
    oreBase = 1,    oreGrowth = 1.12,  -- block ore = oreBase * oreGrowth^(depth-1)
    tierSize = 25,                      -- depths per ore layer
    oozeEvery = 10, oozeHP = 5, oozeOre = 10,      -- every 10th block is a tough Ooze Covered vein
    rareChance = 0.08, rareHP = 1.5, rareOre = 6,  -- rare vein (Silver, Gold, Truesilver) in some layers
    gemChance = 0.03, gemOre = 15,                  -- random Gem Pocket: same HP, lots of ore
    critMult = 3,
    shardBonus = 0.10,      -- each Core Shard: +10% damage and ore
    resurfaceDepth = 50,    -- depth needed to Resurface (prestige)
    offlineCap = 8 * 3600,  -- max seconds of offline progress
    offlineEff = 0.5,       -- offline drills work at 50%
    -- XP and level (per run; the level turns into talent points on Resurface)
    xpBase = 10, xpDepthScale = 25,      -- blockXP(d) = xpBase * (1 + d / xpDepthScale)
    xpOoze = 3, xpRare = 2, xpGem = 3,   -- XP multipliers by block kind
    xpGuardian = 10,                     -- Guardian kill XP = xpGuardian * blockXP(d)
    lvlBase = 20, lvlStep = 25,          -- XP from level L to L+1 = lvlBase + lvlStep * L
    tpFreeLevels = 5,                    -- talent points on Resurface = max(0, level - 5)
    tpFirstKill = 2,                     -- instant talent points for a first kill
    -- Guardians (one every tierSize depths)
    gRubble = 0.10, gRubbleCap = 5,      -- ore from damage at 10% rate, max 5 normal blocks per encounter
    gHealFloor = 0.8,                    -- Guardians heal 80% of their rate at full HP, rising to 100% at 0 HP
    gOreBlocks = 30,                     -- kill ore = 30 normal blocks
    gDpsWindow = 5, gStuckTime = 45,     -- seconds
    gLosingTime = 15,                    -- stuck = fight >= gStuckTime and losing for this long
    endlessGrowth = 1.6, endlessRegen = 0.02,
    -- Talents
    respecMaxDepth = 24,
    loreReq = 40, loreBonus = 0.03,
    slamEvery = 20, slamMult = 15, slamPause = 0.75, -- pause is short so it helps fast and slow clickers alike
    rhythmWindow = 1.0, rhythmMax = 10,
    executeAt = 0.20,
    deepWoundsTime = 3,
    foremanEvery = 5, foremanBonus = 0.20,
    satchelBonus = 0.04,
    cartoOre = 20, cartoXP = 5,
}

-- Drill speed multiplier for each way of getting around. Checked top to bottom;
-- the first one that matches wins. Everything except Flight path needs you to be moving.
local TRAVEL = {
    { key = "taxi",    name = "Flight path", mult = 2.5  },
    { key = "ghost",   name = "Corpse run",  mult = 1.5  },
    { key = "epic",    name = "Epic mount",  mult = 2.0  },
    { key = "mount",   name = "Mounted",     mult = 1.75 },
    { key = "swim",    name = "Swimming",    mult = 1.3  },
    { key = "boost",   name = "Speed boost", mult = 1.6  },  -- Travel Form, Cheetah, Sprint...
    { key = "run",     name = "Running",     mult = 1.4  },
    { key = "walk",    name = "Walking",     mult = 1.2  },
    { key = "idle",    name = "Standing",    mult = 1.0  },
}
local TRAVEL_BY_KEY = {}
for _, m in ipairs(TRAVEL) do TRAVEL_BY_KEY[m.key] = m end

-- Reference speeds (yards/sec): walk 2.5, run 7, normal mount 11.2, epic mount 14.
local WALK_MAX, RUN_MAX, EPIC_MIN = 4.0, 7.5, 13.0

-- Ores, by in-game item ID. Icons are read from the game's item data;
-- the icon path is only a fallback if that lookup fails. color tints the ore in the scene.
local ORES = {
    copper     = { item = 2770,  icon = "INV_Ore_Copper_01",     color = { 0.95, 0.55, 0.30 } },
    tin        = { item = 2771,  icon = "INV_Ore_Tin_01",        color = { 0.80, 0.82, 0.76 } },
    silver     = { item = 2775,  icon = "INV_Stone_16",          color = { 0.88, 0.92, 1.00 } },
    iron       = { item = 2772,  icon = "INV_Ore_Iron_01",       color = { 0.75, 0.45, 0.35 } },
    gold       = { item = 2776,  icon = "INV_Ore_Copper_01",     color = { 1.00, 0.82, 0.25 } },
    mithril    = { item = 3858,  icon = "INV_Ore_Mithril_02",    color = { 0.60, 0.85, 0.95 } },
    truesilver = { item = 7911,  icon = "INV_Ore_TrueSilver_01", color = { 0.95, 0.95, 1.00 } },
    thorium    = { item = 10620, icon = "INV_Ore_Thorium_02",    color = { 0.35, 0.85, 0.70 } },
    darkiron   = { item = 11370, icon = "INV_Ore_Mithril_01",    color = { 0.70, 0.25, 0.18 } },
    elementium = { item = 18562, icon = "INV_Ore_Thorium_01",    color = { 0.75, 0.45, 1.00 } },
}

-- Gems that can turn up in a Gem Pocket, by item ID.
local GEMS = {
    [774]   = { name = "Malachite",          color = { 0.30, 0.85, 0.45 } },
    [818]   = { name = "Tigerseye",          color = { 0.90, 0.65, 0.25 } },
    [1210]  = { name = "Shadowgem",          color = { 0.55, 0.40, 0.80 } },
    [1206]  = { name = "Moss Agate",         color = { 0.55, 0.75, 0.45 } },
    [1705]  = { name = "Lesser Moonstone",   color = { 0.80, 0.90, 1.00 } },
    [1529]  = { name = "Jade",               color = { 0.40, 0.90, 0.55 } },
    [3864]  = { name = "Citrine",            color = { 1.00, 0.85, 0.30 } },
    [7909]  = { name = "Aquamarine",         color = { 0.40, 0.90, 1.00 } },
    [7910]  = { name = "Star Ruby",          color = { 1.00, 0.25, 0.30 } },
    [12361] = { name = "Blue Sapphire",      color = { 0.30, 0.45, 1.00 } },
    [12799] = { name = "Large Opal",         color = { 1.00, 0.65, 0.45 } },
    [12364] = { name = "Huge Emerald",       color = { 0.20, 1.00, 0.40 } },
    [12800] = { name = "Azerothian Diamond", color = { 0.90, 1.00, 1.00 } },
    [12363] = { name = "Arcane Crystal",     color = { 0.85, 0.50, 1.00 } },
    [11754] = { name = "Black Diamond",      color = { 0.45, 0.45, 0.55 } },
}

-- Materials your pick and drill are made of. They upgrade every 10 levels,
-- at the same time their power doubles.
local MATERIALS = {
    { name = "Copper",     color = { 0.95, 0.55, 0.30 } },
    { name = "Bronze",     color = { 0.85, 0.62, 0.30 } },
    { name = "Iron",       color = { 0.65, 0.60, 0.56 } },
    { name = "Steel",      color = { 0.78, 0.84, 0.90 } },
    { name = "Mithril",    color = { 0.55, 0.85, 1.00 } },
    { name = "Thorium",    color = { 0.35, 0.90, 0.72 } },
    { name = "Truesilver", color = { 1.00, 1.00, 1.00 } },
    { name = "Dark Iron",  color = { 0.75, 0.28, 0.20 } },
    { name = "Arcanite",   color = { 1.00, 0.45, 0.85 } },
    { name = "Elementium", color = { 1.00, 0.55, 0.15 } },
}
local function materialFor(level)
    return MATERIALS[min(floor(level / 10) + 1, #MATERIALS)]
end

-- One layer every T.tierSize depths, in the order you'd meet them while leveling Mining.
-- rare: a rarer vein that sometimes spawns in that layer. gems: what its Gem Pockets hold.
-- The last layer continues forever (shown as +1, +2...).
-- wall / rock tint the cave and the boulder, so each layer looks different and gets darker.
local LAYERS = {
    { vein = "Copper Vein",        ore = "copper",     gems = { 774, 818, 1210 },
      wall = { 0.62, 0.50, 0.38 }, rock = { 0.95, 0.88, 0.80 } },
    { vein = "Tin Vein",           ore = "tin",        gems = { 1210, 1206, 1705 },
      rare = { vein = "Silver Vein", ore = "silver" },
      wall = { 0.55, 0.50, 0.45 }, rock = { 0.88, 0.86, 0.82 } },
    { vein = "Iron Deposit",       ore = "iron",       gems = { 1705, 1529, 3864 },
      rare = { vein = "Gold Vein", ore = "gold" },
      wall = { 0.50, 0.40, 0.34 }, rock = { 0.82, 0.74, 0.68 } },
    { vein = "Mithril Deposit",    ore = "mithril",    gems = { 3864, 7909, 7910 },
      rare = { vein = "Truesilver Deposit", ore = "truesilver" },
      wall = { 0.40, 0.42, 0.48 }, rock = { 0.74, 0.76, 0.82 } },
    { vein = "Small Thorium Vein", ore = "thorium",    gems = { 7910, 12361, 12799, 12364 },
      rare = { vein = "Truesilver Deposit", ore = "truesilver" },
      wall = { 0.34, 0.42, 0.40 }, rock = { 0.68, 0.76, 0.72 } },
    { vein = "Rich Thorium Vein",  ore = "thorium",    gems = { 12361, 12799, 12364, 12800, 12363 },
      wall = { 0.28, 0.36, 0.35 }, rock = { 0.62, 0.70, 0.68 } },
    { vein = "Dark Iron Deposit",  ore = "darkiron",   gems = { 11754, 12800, 12363 },
      wall = { 0.40, 0.22, 0.18 }, rock = { 0.55, 0.45, 0.42 } },
    { vein = "Elementium Vein",    ore = "elementium", gems = { 12800, 12363 },
      wall = { 0.28, 0.20, 0.34 }, rock = { 0.55, 0.50, 0.62 } },
}
-- Every gem in the order you meet them going down (for the Jeweler's Satchel strip).
local GEM_ORDER = {}
do
    local seen = {}
    for _, layer in ipairs(LAYERS) do
        for _, id in ipairs(layer.gems) do
            if not seen[id] then seen[id] = true; GEM_ORDER[#GEM_ORDER + 1] = id end
        end
    end
end

-- A Guardian blocks the last depth of every layer (depth % tierSize == 0).
-- hpBlocks = its HP in normal blocks at that depth. regen = fraction of max HP healed per second
-- at 0 HP (it heals T.gHealFloor of that at full HP); you win if your damage beats the full rate.
-- sprite = media\<sprite>.tga, a 2-frame idle sheet.
-- hpBlocks from Hogger on were tuned with tools/sim.js ("node tools/sim.js tune"), so each run
-- stops at the next Guardian. The sim keeps a copy of this table: keep them in sync.
local GUARDIANS = {
    { name = "Timber Wolf",                 where = "Elwynn Forest",   sprite = "g_wolf",
      hpBlocks = 8,       regen = 0.00, color = { 0.62, 0.58, 0.52 },
      tip = "Prowls the mouth of the mine. It doesn't heal - take your time." },
    { name = "Kobold Tunneler",             where = "Fargodeep Mine",  sprite = "g_kobold",
      hpBlocks = 40,      regen = 0.01, color = { 0.70, 0.50, 0.30 },
      tip = "You no take candle!" },
    { name = "Hogger",                      where = "Elwynn Forest",   sprite = "g_hogger",
      hpBlocks = 1600,    regen = 0.02, color = { 0.65, 0.35, 0.20 },
      tip = "The Riverpaw chieftain has claimed the iron seam." },
    { name = "Stonesplinter Skullthumper",  where = "Loch Modan",      sprite = "g_trogg",
      hpBlocks = 2900,    regen = 0.02, color = { 0.55, 0.60, 0.70 },
      tip = "Troggs boil up from below wherever dwarves dig too deep." },
    { name = "Greater Rock Elemental",      where = "Badlands",        sprite = "g_rockele",
      hpBlocks = 11000,   regen = 0.02, color = { 0.60, 0.52, 0.42 },
      tip = "The thorium seam has a will of its own." },
    { name = "Dark Iron Taskmaster",        where = "Searing Gorge",   sprite = "g_taskmaster",
      hpBlocks = 42000,   regen = 0.02, color = { 0.45, 0.40, 0.42 },
      tip = "Thaurissan's overseers don't share their thorium." },
    { name = "Core Hound",                  where = "Molten Core",     sprite = "g_corehound",
      hpBlocks = 190000,  regen = 0.02, color = { 0.80, 0.30, 0.15 },
      tip = "Two heads, one appetite. Dark Iron runs hot down here." },
    { name = "Firelord",                    where = "Molten Core",     sprite = "g_firelord",
      hpBlocks = 660000,  regen = 0.02, color = { 1.00, 0.55, 0.15 },
      tip = "Living flame guards the Elementium." },
}
-- Past the last Guardian these cycle. hpBlocks = last hpBlocks * T.endlessGrowth^(n - #GUARDIANS),
-- regen = T.endlessRegen. tint recolours an existing sheet.
local ENDLESS_GUARDIANS = {
    { name = "Molten Giant",       sprite = "g_moltengiant", color = { 0.75, 0.35, 0.20 } },
    { name = "Lava Surger",        sprite = "g_lavasurger",  color = { 1.00, 0.45, 0.10 } },
    { name = "Ancient Core Hound", sprite = "g_corehound",   color = { 0.75, 0.55, 1.00 }, tint = { 0.80, 0.60, 1.00 } },
    { name = "Lava Annihilator",   sprite = "g_moltengiant", color = { 0.95, 0.30, 0.10 }, tint = { 1.00, 0.55, 0.40 } },
}

local GEM_FALLBACK_ICON = "INV_Misc_Gem_Diamond_01"
local BLOCK_VERSION = 3 -- bump when block data changes, so old saves get a fresh block

local db -- StonedeepDB, set on ADDON_LOADED

--------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------
local SUFFIX = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }
local function fmt(n)
    if n < 1000 then
        if n < 10 and n ~= floor(n) then return ("%.1f"):format(n) end
        return tostring(floor(n))
    end
    local i = 1
    while n >= 1000 and i < #SUFFIX do n = n / 1000; i = i + 1 end
    return ("%.2f%s"):format(n, SUFFIX[i])
end

-- Returns the layer for a depth, and how many layers past the last one you are.
local function layerFor(depth)
    local idx = floor((depth - 1) / T.tierSize) + 1
    local extra = 0
    if idx > #LAYERS then extra = idx - #LAYERS; idx = #LAYERS end
    return LAYERS[idx], extra
end

local GetIconByID = (C_Item and C_Item.GetItemIconByID) or GetItemIcon ---@diagnostic disable-line: deprecated
local iconCache = {}
local function itemIcon(itemID, fallback)
    local tex = iconCache[itemID]
    if not tex and GetIconByID then
        tex = GetIconByID(itemID)
        iconCache[itemID] = tex
    end
    return tex or ("Interface\\Icons\\" .. fallback)
end
local function oreIcon(key) local o = ORES[key]; return itemIcon(o.item, o.icon) end

-- This client can return "secret" values that addons may not compare or test
-- (GetUnitSpeed does). Every game value goes through usable()/flag() first.
local issecret = issecretvalue or function() return false end
local function usable(v) return v ~= nil and not issecret(v) end

--------------------------------------------------------------------
-- Formulas
--------------------------------------------------------------------
-- Talent rank (talents are account-wide, saved in db.talents).
local function tr(key) return db.talents[key] or 0 end

local function blockHP(d) return T.hpBase * T.hpGrowth ^ (d - 1) end

local function guardianKills(n)
    local g = db.guardians[n]
    return g and g.kills or 0
end
-- How many different Guardians you've ever slain (Trophy Room).
local function slainCount()
    local c = 0
    for _, g in pairs(db.guardians) do if g.kills and g.kills > 0 then c = c + 1 end end
    return c
end
local function gemsFoundCount()
    local c = 0
    for _ in pairs(db.gemsFound) do c = c + 1 end
    return c
end

-- Multipliers shared by damage and ore
local function shardMult()   return 1 + T.shardBonus * db.shards end
local function loreMult()    return 1 + T.loreBonus * tr("lore") end
local function trophyMult()  return 1 + 0.02 * tr("trophyRoom") * slainCount() end
local function satchelMult() return tr("satchel") > 0 and (1 + T.satchelBonus * gemsFoundCount()) or 1 end

local function critChance(l)
    l = l or db.lv.crit
    local keen = 0.01 * tr("keenEdge")
    return min(0.05 + 0.02 * l + keen, 0.55 + keen)
end
local function critMultiplier() return T.critMult + 0.5 * tr("shatter") end

-- Rhythm stacks are live (not part of the shown click damage).
local function clickDamage(l)
    l = l or db.lv.pick
    return (1 + l) * (2 + 0.05 * tr("masterSmith")) ^ floor(l / 10)
        * shardMult() * (1 + 0.08 * tr("heavySwing")) * loreMult() * trophyMult()
end

-- Auto-Hammer crits are averaged in (no rolls), so offline drilling gets them too.
local function drillDPS(l)
    l = l or db.lv.drill
    local dps = l * 0.5 * (2 + 0.05 * tr("arcaniteGears")) ^ floor(l / 10)
        * shardMult() * (1 + 0.08 * tr("overclock") + 0.10 * tr("overdrive"))
        * loreMult() * trophyMult()
    if tr("foreman") > 0 then dps = dps * (1 + T.foremanBonus) end
    local hammer = tr("autoHammer")
    if hammer > 0 then dps = dps * (1 + min(1, critChance()) * 0.5 * hammer * (critMultiplier() - 1)) end
    return dps
end

local function fortuneMult(l)  l = l or db.lv.fortune; return 1 + 0.25 * l end
local function rareChance()    return T.rareChance + 0.02 * tr("prospect") end
local function gemChance()     return T.gemChance + 0.01 * tr("findMinerals") end
local function offlineEff()    return T.offlineEff + 0.10 * tr("bedroll") end
local function offlineCap()    return T.offlineCap + 2 * 3600 * tr("longHaul") end

-- XP and level. Getting from level L to L+1 costs lvlBase + lvlStep * L.
local function blockXP(d) return T.xpBase * (1 + d / T.xpDepthScale) end
local function xpToNext(L) return T.lvlBase + T.lvlStep * L end
local function xpForLevel(L) return (L - 1) * (T.lvlBase + T.lvlStep * L / 2) end -- total XP to reach L
local function levelFor(xp)
    -- xpForLevel(L) = a*L^2 + b*L - lvlBase: solve, then nudge for rounding
    local a = T.lvlStep / 2
    local b = T.lvlBase - a
    local L = floor((-b + math.sqrt(b * b + 4 * a * (T.lvlBase + xp))) / (2 * a))
    if L < 1 then L = 1 end
    while xpForLevel(L + 1) <= xp do L = L + 1 end
    while L > 1 and xpForLevel(L) > xp do L = L - 1 end
    return L
end
local function talentGain() return max(0, levelFor(db.xp) - T.tpFreeLevels) end

--------------------------------------------------------------------
-- Travel detection
-- If the speed is secret we measure it ourselves from the player's position.
--------------------------------------------------------------------

-- Calls a yes/no game function safely: false if missing, nil or secret.
local function flag(fn, ...)
    if not fn then return false end
    local v = fn(...)
    if not usable(v) then return false end
    return v and true or false
end

local function isAirborne()
    return flag(UnitOnTaxi, "player") or flag(IsFlying)
end

-- Player position in yards, from whichever API gives a usable answer.
local function playerXY()
    if UnitPosition then
        local y, x, _, instance = UnitPosition("player")
        if usable(x) and usable(y) and usable(instance) then return x, y, instance end
    end
    if C_Map and C_Map.GetBestMapForUnit and C_Map.GetWorldPosFromMapPos then
        local mapID = C_Map.GetBestMapForUnit("player")
        if mapID and usable(mapID) then
            local pos = C_Map.GetPlayerMapPosition(mapID, "player")
            if pos then
                local continent, world = C_Map.GetWorldPosFromMapPos(mapID, pos)
                if world then
                    local x, y = world:GetXY()
                    if usable(x) and usable(y) then return x, y, continent end
                end
            end
        end
    end
end

local measured, lastX, lastY, lastT, lastArea -- speed we measured ourselves
local function measureSpeed()
    local now = GetTime()
    local x, y, area = playerXY()
    if not x then measured, lastX = nil, nil; return end
    if lastX and area == lastArea and now > lastT then
        local s = math.sqrt((x - lastX) ^ 2 + (y - lastY) ^ 2) / (now - lastT)
        measured = (s < 60) and s or 0 -- ignore teleports and loading screens
    else
        measured = 0
    end
    lastX, lastY, lastT, lastArea = x, y, now, area
end

local function currentSpeed()
    if GetUnitSpeed then
        local s = GetUnitSpeed("player")
        if usable(s) then return s end
    end
    if measured then return measured end
    if flag(IsPlayerMoving) then return 7 end -- moving, speed unknown: count as running
    return 0
end

local function detectTravel()
    if isAirborne() then return TRAVEL_BY_KEY.taxi end
    local speed = currentSpeed()
    if speed <= 0.5 then return TRAVEL_BY_KEY.idle end
    if flag(UnitIsDeadOrGhost, "player") then return TRAVEL_BY_KEY.ghost end
    if flag(IsMounted) then
        return speed >= EPIC_MIN and TRAVEL_BY_KEY.epic or TRAVEL_BY_KEY.mount
    end
    if flag(IsSwimming) then return TRAVEL_BY_KEY.swim end
    if speed > RUN_MAX then return TRAVEL_BY_KEY.boost end
    if speed > WALK_MAX then return TRAVEL_BY_KEY.run end
    return TRAVEL_BY_KEY.walk
end

-- Re-checked a few times a second by the game loop, not every frame.
local currentTravel = TRAVEL_BY_KEY.idle
local travelAcc = 0
local function updateTravel(dt)
    travelAcc = travelAcc + dt
    if travelAcc < 0.5 then return end
    travelAcc = 0
    measureSpeed()
    currentTravel = detectTravel()
end

local function travelMode() return currentTravel end
-- Travel talents: a flat bonus for some modes, then Wanderlust grows the bonus part.
local function travelMultFor(m)
    local flat = 0
    if m.key == "taxi" then flat = 0.25 * tr("flightMaster")
    elseif m.key == "mount" or m.key == "epic" then flat = 0.15 * tr("riding") end
    return 1 + (m.mult - 1 + flat) * (1 + 0.10 * tr("wanderlust"))
end
local function travelMult() return travelMultFor(currentTravel), currentTravel.name end

local UPGRADES = {
    { key = "pick", name = "Pick", material = "Pick", icon = "Interface\\Icons\\Trade_Mining", base = 10, growth = 1.12,
      tip = "Increases damage per click. Every 10 levels it's reforged from a better metal and its damage doubles.",
      info = function(l) return ("Click: %s -> %s"):format(fmt(clickDamage(l)), fmt(clickDamage(l + 1))) end },
    { key = "drill", name = "Drill", material = "Drill", icon = "Interface\\Icons\\Trade_Engineering", base = 25, growth = 1.14,
      tip = "Mines automatically, even while the window is closed. Every 10 levels it's rebuilt from a better metal and its speed doubles.",
      info = function(l) return ("Drill: %s/s -> %s/s"):format(fmt(drillDPS(l)), fmt(drillDPS(l + 1))) end },
    { key = "crit", name = "Lucky Strikes", icon = "Interface\\Icons\\Ability_BackStab", base = 100, growth = 1.6, max = 25,
      tip = "Chance for a click to deal a critical hit (triple damage, more with Shattering Blows).",
      info = function(l) return ("Crit: %d%% -> %d%%"):format(floor(critChance(l) * 100 + 0.5), floor(critChance(l + 1) * 100 + 0.5)) end },
    { key = "fortune", name = "Prospector's Eye", icon = "Interface\\Icons\\INV_Misc_Coin_01", base = 50, growth = 1.25,
      tip = "Increases ore from every block.",
      info = function(l) return ("Ore: x%.2f -> x%.2f"):format(fortuneMult(l), fortuneMult(l + 1)) end },
}

-- Talents that make an upgrade cheaper: per-rank discount.
local COST_TALENT = { pick = { "journeymanSmith", 0.05 }, drill = { "cheapParts", 0.05 }, fortune = { "smelting", 0.06 } }
local function costMult(u)
    local c = COST_TALENT[u.key]
    return c and (1 - c[2] * tr(c[1])) or 1
end
local function upgradeCost(u) return floor(u.base * u.growth ^ db.lv[u.key] * costMult(u)) end
local function isMaxed(u) return u.max and db.lv[u.key] >= u.max end
-- "Mithril Pick", "Copper Drill"... for pick and drill; the plain name for the rest.
local function upgradeName(u, level)
    if u.material then return materialFor(level).name .. " " .. u.material end
    return u.name
end

--------------------------------------------------------------------
-- Game state
--------------------------------------------------------------------
local onBreak, onLevelUp, onGuardianStuck, onRubbleCapped -- UI callbacks, set later
local blockSerial = 0 -- goes up every time a new block appears, so the scene knows to redraw
local SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"

-- Session-only combat state (not saved). The clock only runs in the game loop,
-- so nothing here depends on game time values.
local clock = 0
local lastClick, rhythmStacks = -100, 0
local slamCharge, slamPause, deepWoundsT = 0, 0, 0
local rubblePending = 0 -- rubble ore not yet shown as a pop

-- Guardian n blocks depth n * tierSize. Endless ones are built (and cached) on demand.
local guardianCache = {}
local function guardianInfo(n)
    local g = guardianCache[n]
    if g then return g end
    if n <= #GUARDIANS then
        g = GUARDIANS[n]
        g.label = g.name
    else
        local e = ENDLESS_GUARDIANS[(n - #GUARDIANS - 1) % #ENDLESS_GUARDIANS + 1]
        g = { name = e.name, label = ("%s (Depth %d)"):format(e.name, n * T.tierSize),
              where = "The endless deep", sprite = e.sprite, color = e.color, tint = e.tint,
              hpBlocks = GUARDIANS[#GUARDIANS].hpBlocks * T.endlessGrowth ^ (n - #GUARDIANS),
              regen = T.endlessRegen, tip = "Something older than the Firelord stirs below the Elementium." }
    end
    guardianCache[n] = g
    return g
end
local function currentGuardian()
    if db.kind == "guardian" and db.guardian then return guardianInfo(db.guardian), db.guardian end
end
-- Old Foes: Guardians you've already slain have less HP and don't heal.
local function oldFoes(n) return tr("oldFoes") > 0 and guardianKills(n) > 0 end
local function guardianHP(n)
    local hp = blockHP(n * T.tierSize) * guardianInfo(n).hpBlocks
    if oldFoes(n) then hp = hp * 0.25 end
    return hp
end
-- Healing per second right now (nothing during a Seismic Slam pause).
local function guardianRegen()
    local g, n = currentGuardian()
    if not g or oldFoes(n) or slamPause > 0 then return 0 end
    local r = g.regen * db.maxHP * (1 - 0.10 * tr("sunder"))
    if deepWoundsT > 0 then r = r * (1 - 0.05 * tr("deepWounds")) end
    return r
end
local function guardianDamageMult(fromDrill)
    local m = 1 + 0.10 * tr("huntersMark")
    if db.hp / db.maxHP < T.executeAt then m = m * (1 + 0.25 * tr("execute")) end
    if fromDrill then m = m * (1 + 0.25 * tr("siegeEngine")) end
    return m
end

-- One encounter: fight time, lowest HP fraction, rubble taken (in normal blocks), seconds spent
-- losing, seconds without progress (still) since the low mark, smoothed damage/heal ratio,
-- and whether the stuck banner was shown.
local function freshFight()
    return { t = 0, best = 1, rubble = 0, stuck = false, losing = 0, still = 0, mark = 1, ratio = 0, warned = false }
end

-- Damage dealt and healing done over the last few seconds, in 1-second buckets.
local gDmg, gHeal, bucketSec = {}, {}, 0
local function resetWindow()
    for i = 1, T.gDpsWindow do gDmg[i], gHeal[i] = 0, 0 end
    bucketSec = floor(clock)
end
resetWindow()
local function bucket()
    local s = floor(clock)
    if s ~= bucketSec then
        for k = 0, min(s - bucketSec, T.gDpsWindow) - 1 do
            local i = (s - k) % T.gDpsWindow + 1
            gDmg[i], gHeal[i] = 0, 0
        end
        bucketSec = s
    end
    return s % T.gDpsWindow + 1
end
-- Your damage per second vs its healing per second, over the window.
local function fightRates()
    bucket()
    local span = max(1, min(db.gFight.t, (T.gDpsWindow - 1) + (clock - floor(clock))))
    local d, h = 0, 0
    for i = 1, T.gDpsWindow do d = d + gDmg[i]; h = h + gHeal[i] end
    return d / span, h / span
end

local function newBlock()
    local d = db.depth
    local layer = layerFor(d)
    local kind, hp = "normal", blockHP(d)
    db.guardian, db.gem = nil, nil
    if d % T.tierSize == 0 then
        local n = floor(d / T.tierSize)
        kind, hp = "guardian", guardianHP(n)
        db.guardian = n
    elseif d % T.oozeEvery == 0 then kind, hp = "ooze", hp * T.oozeHP
    elseif layer.rare and random() < rareChance() then kind, hp = "rare", hp * T.rareHP
    elseif random() < gemChance() then kind = "gem"; db.gem = layer.gems[random(#layer.gems)] end
    db.kind, db.maxHP, db.hp = kind, hp, hp
    db.gFight = freshFight()
    resetWindow()
    db.blockVersion = BLOCK_VERSION
    blockSerial = blockSerial + 1
end

local function oreMult()
    return fortuneMult() * shardMult() * (1 + 0.10 * tr("richVeins")) * loreMult() * trophyMult() * satchelMult()
end
local function blockReward(d, kind)
    local r = T.oreBase * T.oreGrowth ^ (d - 1) * oreMult()
    if kind == "ooze" then r = r * (T.oozeOre + 5 * tr("thickOoze"))
    elseif kind == "rare" then r = r * T.rareOre
    elseif kind == "gem" then r = r * (T.gemOre + 10 * tr("deepPockets")) end
    return r
end
local function killOre(d) return (T.gOreBlocks + 15 * tr("bounty")) * blockReward(d, "normal") end
local function xpMult() return (travelMult() > 1) and (1 + 0.05 * tr("pathfinder")) or 1 end
local function guardianXP(d) return T.xpGuardian * blockXP(d) * (1 + 0.20 * tr("trophyHunter")) * xpMult() end
local XP_KIND = { ooze = T.xpOoze, rare = T.xpRare, gem = T.xpGem }
local function blockXPFor(d, kind) return blockXP(d) * (XP_KIND[kind] or 1) * (1 + 0.10 * tr("geologist")) * xpMult() end

-- What the current block looks like: name, icon, and an optional green ooze tint.
local function blockLook()
    local g = currentGuardian()
    if g then return "|cffff5050" .. g.label .. "|r", SKULL end
    local layer, extra = layerFor(db.depth)
    local vein = layer.vein .. (extra > 0 and (" +" .. extra) or "")
    if db.kind == "gem" and db.gem then
        return "|cff00ffccGem Pocket:|r " .. GEMS[db.gem].name, itemIcon(db.gem, GEM_FALLBACK_ICON)
    elseif db.kind == "rare" and layer.rare then
        return "|cffffd100" .. layer.rare.vein .. "!|r", oreIcon(layer.rare.ore)
    elseif db.kind == "ooze" then
        return "|cff88ff88Ooze Covered|r " .. vein, oreIcon(layer.ore), true
    end
    return vein, oreIcon(layer.ore)
end

-- Colors and kind of the current block, for the animated scene.
local function sceneLook()
    local layer = layerFor(db.depth)
    local oreKey = (db.kind == "rare" and layer.rare) and layer.rare.ore or layer.ore
    local gem = db.gem and GEMS[db.gem]
    local g = currentGuardian()
    return {
        kind = db.kind,
        oreColor = ORES[oreKey].color,
        gemColor = gem and gem.color or { 1, 1, 1 },
        rockTint = layer.rock,
        wallTint = layer.wall,
        sprite = g and g.sprite,
        color = g and g.color,
        tint = g and g.tint,
    }
end

local function addOre(n)
    db.ore = db.ore + n
    db.totalOre = db.totalOre + n
end

local function addXP(x)
    local before = levelFor(db.xp)
    db.xp = db.xp + x
    local after = levelFor(db.xp)
    if after > before then
        db.bestLevel = max(db.bestLevel, after)
        if onLevelUp then onLevelUp(after) end
    end
end

local function breakBlock()
    local d, kind = db.depth, db.kind
    local reward, kill
    if kind == "guardian" then
        local n = db.guardian
        reward = killOre(d)
        addXP(guardianXP(d))
        local rec = db.guardians[n]
        if not rec then rec = { kills = 0 }; db.guardians[n] = rec end
        kill = { n = n, first = rec.kills == 0 }
        rec.kills = rec.kills + 1
        if kill.first then
            db.tp = db.tp + T.tpFirstKill
            db.tpTotal = db.tpTotal + T.tpFirstKill
        end
        db.runKills = db.runKills + 1
        tinsert(db.runSlain, n)
    else
        reward = blockReward(d, kind)
        addXP(blockXPFor(d, kind))
        -- Gems are collected from now on even before the Jeweler's Satchel is learned.
        if kind == "gem" and db.gem then db.gemsFound[db.gem] = true end
    end
    addOre(reward)
    db.depth = d + 1
    db.best = max(db.best, db.depth)
    db.runBest = max(db.runBest, db.depth)
    newBlock()
    if onBreak then onBreak(reward, kind, kill) end
end

-- Damage to a Guardian also scavenges some ore, up to gRubbleCap normal blocks per encounter.
local function addRubble(dmg)
    local fight = db.gFight
    if fight.rubble >= T.gRubbleCap then return end
    local blocks = min(dmg / blockHP(db.depth) * T.gRubble, T.gRubbleCap - fight.rubble)
    fight.rubble = fight.rubble + blocks
    local ore = blocks * blockReward(db.depth, "normal")
    addOre(ore)
    rubblePending = rubblePending + ore
    if fight.rubble >= T.gRubbleCap - 1e-9 then
        fight.rubble = T.gRubbleCap
        if onRubbleCapped then onRubbleCapped() end
    end
end

local function guardianHit(dmg)
    local i = bucket()
    gDmg[i] = gDmg[i] + dmg
    addRubble(dmg)
end

-- amount is raw damage; talents scale it per block (Guardians, Reinforced Bit),
-- and whatever is left after a break carries on into the next block.
local function dealDamage(amount, fromDrill)
    local breaks = 0
    while amount > 0 and breaks < 25 do
        local guardian = db.kind == "guardian"
        local mult = 1
        if guardian then mult = guardianDamageMult(fromDrill)
        elseif fromDrill and (db.kind == "ooze" or db.kind == "rare") then mult = 1 + 0.20 * tr("reinforcedBit") end
        local dmg = amount * mult
        if dmg >= db.hp then
            amount = amount - db.hp / mult
            if guardian then guardianHit(db.hp) end
            breakBlock()
            breaks = breaks + 1
        else
            db.hp = db.hp - dmg
            if guardian then guardianHit(dmg) end
            amount = 0
        end
    end
end

-- Returns the damage, whether it crit, and whether it was a Seismic Slam.
local function mineClick()
    if tr("rhythm") > 0 then
        if clock - lastClick <= T.rhythmWindow then rhythmStacks = min(T.rhythmMax, rhythmStacks + 1) else rhythmStacks = 0 end
    end
    lastClick = clock
    local dmg = clickDamage() * (1 + 0.01 * tr("rhythm") * rhythmStacks)
    local crit = random() < critChance()
    if crit then
        dmg = dmg * critMultiplier()
        if random() < 0.10 * tr("overpower") then dmg = dmg * 2 end
        if db.kind == "guardian" and tr("deepWounds") > 0 then deepWoundsT = T.deepWoundsTime end
    end
    local slam = false
    if tr("seismicSlam") > 0 then
        slamCharge = slamCharge + 1
        if slamCharge >= T.slamEvery then
            slamCharge, slam = 0, true
            dmg = dmg * T.slamMult
            slamPause = T.slamPause
        end
    end
    dealDamage(dmg, false)
    return dmg, crit, slam
end

local function buy(u, buyMax)
    local bought = 0
    repeat
        if isMaxed(u) then break end
        local c = upgradeCost(u)
        if db.ore < c then break end
        db.ore = db.ore - c
        db.lv[u.key] = db.lv[u.key] + 1
        bought = bought + 1
    until not buyMax or bought >= 1000
    return bought
end

-- Gnomish Foreman: the cheapest upgrade you can afford right now.
local function cheapestUpgrade()
    local best, bestCost
    for _, u in ipairs(UPGRADES) do
        if not isMaxed(u) then
            local c = upgradeCost(u)
            if c <= db.ore and (not bestCost or c < bestCost) then best, bestCost = u, c end
        end
    end
    return best
end

local function shardGain() return floor((db.runBest / 25) ^ 1.5) end
local function canResurface() return db.runBest >= T.resurfaceDepth and shardGain() >= 1 end
local function canRespec() return db.depth <= T.respecMaxDepth end

-- Returns the talent points and shards gained, or nil if you can't Resurface yet.
local function resurface()
    if not canResurface() then return end
    local tp, shards = talentGain(), shardGain()
    db.bestLevel = max(db.bestLevel, levelFor(db.xp))
    db.tp = db.tp + tp
    db.tpTotal = db.tpTotal + tp
    db.shards = db.shards + shards
    db.resurfaces = db.resurfaces + 1
    db.ore, db.depth, db.runBest, db.xp = 0, 1, 1, 0
    for k in pairs(db.lv) do db.lv[k] = 0 end
    db.runZones, db.runSlain, db.runKills = {}, {}, 0
    slamCharge, rhythmStacks, slamPause, deepWoundsT = 0, 0, 0, 0
    newBlock()
    return tp, shards
end

-- Live Guardian fight: healing, the damage window, and the stuck test. Called by the game loop.
local function updateGuardian(dt)
    local fight = db.gFight
    local g, n = currentGuardian()
    if not g then return end
    local heals = g.regen > 0 and not oldFoes(n) -- one that never heals can always be beaten
    local heal = guardianRegen()
    if heal > 0 then
        -- It heals faster the more hurt it is (gHealFloor of the rate at full HP, all of it at 0 HP),
        -- so a player who falls just short settles partway down instead of at full HP.
        local shape = T.gHealFloor + (1 - T.gHealFloor) * (1 - db.hp / db.maxHP)
        db.hp = min(db.maxHP, db.hp + heal * shape * dt)
        -- The window counts the full rate: that's what you must out-damage to win.
        -- Counted even at full HP, so standing still is "losing".
        local i = bucket()
        gHeal[i] = gHeal[i] + heal * dt
    end
    fight.t = fight.t + dt
    fight.best = min(fight.best, db.hp / db.maxHP)
    local dps, hps = fightRates()
    -- "you're at 84%": your damage vs its healing, smoothed over ~10 s so Slam bursts don't spike it
    if hps > 0 and fight.t >= T.gDpsWindow then
        local r = dps / hps
        fight.ratio = fight.ratio > 0 and (fight.ratio + (r - fight.ratio) * min(1, dt / 10)) or r
    end
    if dps < hps then fight.losing = fight.losing + dt else fight.losing = 0 end
    -- Progress = a new low of at least 0.5% HP. Seismic Slam pauses make the 5 s window flip
    -- between winning and losing, so "no progress for 15 s" also counts as stuck.
    if fight.best < fight.mark - 0.005 then
        fight.mark, fight.still = fight.best, 0
    else
        fight.still = fight.still + dt
    end
    fight.stuck = heals and fight.t >= T.gStuckTime
        and (fight.losing >= T.gLosingTime or fight.still >= T.gLosingTime)
    -- The banner is shown once per encounter, the first time the window is open for it.
    if fight.stuck and not fight.warned and onGuardianStuck and onGuardianStuck() then
        fight.warned = true
    end
end

--------------------------------------------------------------------
-- UI
--------------------------------------------------------------------
local function rgb(c) return c[1], c[2], c[3] end

-- Plays the first SOUNDKIT name this client knows; unknown names are skipped,
-- so a renamed SOUNDKIT entry can't cause an error.
local function sound(...)
    if not SOUNDKIT then return end
    for i = 1, select("#", ...) do
        local id = SOUNDKIT[(select(i, ...))]
        if id then PlaySound(id); return end
    end
end

local f = CreateFrame("Frame", "StonedeepFrame", UIParent, "BasicFrameTemplateWithInset")
f:SetSize(330, 540)
f:SetPoint("CENTER")
f:SetFrameStrata("MEDIUM")
f:SetClampedToScreen(true)
f:SetMovable(true)
f:EnableMouse(true)
f:RegisterForDrag("LeftButton")
f:SetScript("OnDragStart", f.StartMoving)
f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    db.pos = { p, rp, x, y }
end)
f:Hide()
tinsert(UISpecialFrames, "StonedeepFrame") -- Escape closes it

local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
title:SetPoint("TOP", 0, -5)
title:SetText("Stonedeep")

local oreText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
oreText:SetPoint("TOP", 0, -34)

local depthText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
depthText:SetPoint("TOP", oreText, "BOTTOM", 0, -4)

local shardText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
shardText:SetPoint("TOP", depthText, "BOTTOM", 0, -2)

-- The animated mine (see Scene.lua). Click anywhere in it to swing the pick.
local scene = ns.CreateScene(f)
local rock = scene.frame
rock:SetPoint("TOP", 0, -84)

local bar = CreateFrame("StatusBar", nil, f)
bar:SetSize(220, 14)
bar:SetPoint("TOP", rock, "BOTTOM", 0, -8)
bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
bar:SetStatusBarColor(0.85, 0.25, 0.2)
bar:SetMinMaxValues(0, 1)
bar.bg = bar:CreateTexture(nil, "BACKGROUND")
bar.bg:SetAllPoints()
bar.bg:SetColorTexture(0, 0, 0, 0.5)
bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
bar.text:SetPoint("CENTER")

local blockText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
blockText:SetPoint("TOP", bar, "BOTTOM", 0, -5)

local statText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
statText:SetPoint("TOP", blockText, "BOTTOM", 0, -4)
statText:SetWidth(300)
statText:SetWordWrap(false) -- one line; anything longer is cut with "..."

-- Healing as the Guardian's tooltip shows it (ignores short Slam pauses).
local function nominalRegen()
    local g, n = currentGuardian()
    if not g or oldFoes(n) then return 0 end
    return g.regen * db.maxHP * (1 - 0.10 * tr("sunder"))
end

-- Hover the HP bar during a Guardian fight to see who it is and what it pays.
bar:EnableMouse(true)
bar:SetScript("OnEnter", function(self)
    local g, n = currentGuardian()
    if not g then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(g.label, rgb(g.color))
    GameTooltip:AddLine(g.where, 0.7, 0.7, 0.7)
    GameTooltip:AddLine(g.tip, 1, 1, 1, true)
    GameTooltip:AddLine(" ")
    local heal = nominalRegen()
    if heal > 0 then
        GameTooltip:AddDoubleLine("Heals (up to)", fmt(heal) .. "/s", 1, 1, 1, 1, 0.4, 0.4)
        GameTooltip:AddLine(("It heals faster the more hurt it is: %d%% of that at full HP."):format(floor(T.gHealFloor * 100 + 0.5)), 0.7, 0.7, 0.7, true)
    else
        GameTooltip:AddDoubleLine("Heals", "never", 1, 1, 1, 0.4, 1, 0.4)
    end
    GameTooltip:AddDoubleLine("Best", ("%d%% left"):format(floor(db.gFight.best * 100 + 0.5)), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("Reward", ("%s ore, %s XP"):format(fmt(killOre(db.depth)), fmt(guardianXP(db.depth))),
        1, 1, 1, 1, 0.82, 0)
    if guardianKills(n) == 0 then
        GameTooltip:AddLine(("First kill: +%d talent points"):format(T.tpFirstKill), 0.2, 1, 0.2)
    elseif oldFoes(n) then
        GameTooltip:AddLine("Old Foes: 75% less HP, no healing", 0.9, 0.35, 0.3)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("If your damage per second beats its healing, you win. Hitting it also turns up some ore (rubble).",
        0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end)
bar:SetScript("OnLeave", GameTooltip_Hide)

-- Hover the stat line to see every travel bonus.
local statHover = CreateFrame("Frame", nil, f)
statHover:SetPoint("TOPLEFT", statText, "TOPLEFT", -4, 3)
statHover:SetPoint("BOTTOMRIGHT", statText, "BOTTOMRIGHT", 4, -3)
statHover:EnableMouse(true)
statHover:SetScript("OnEnter", function(self)
    local current = travelMode()
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    if currentGuardian() then
        GameTooltip:AddLine("Guardian fight")
        GameTooltip:AddLine(("Your damage per second against its healing, over the last %d seconds."):format(T.gDpsWindow),
            1, 1, 1, true)
        GameTooltip:AddLine(" ")
    end
    GameTooltip:AddLine("Travel bonus")
    GameTooltip:AddLine("Your drills mine faster the way you travel.", 1, 1, 1, true)
    GameTooltip:AddLine(" ")
    for _, m in ipairs(TRAVEL) do
        local r, g, b = 0.7, 0.7, 0.7
        if m == current then r, g, b = 0, 1, 0 end
        GameTooltip:AddDoubleLine(m.name, ("x%.3g"):format(travelMultFor(m)), r, g, b, r, g, b)
    end
    GameTooltip:Show()
end)
statHover:SetScript("OnLeave", GameTooltip_Hide)

-- XP bar tooltip (the bar itself lives in the scene)
scene.xpBar:SetScript("OnEnter", function(self)
    local L = levelFor(db.xp)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(("Level %d - %s / %s XP"):format(L, fmt(db.xp - xpForLevel(L)), fmt(xpToNext(L))))
    GameTooltip:AddLine(("Resurface now: +%d talent points"):format(talentGain()), 0.2, 1, 0.2)
    GameTooltip:AddLine(("Next point at level %d"):format(max(L + 1, T.tpFreeLevels + 1)), 1, 1, 1)
    GameTooltip:AddLine("Break blocks and slay Guardians for XP. The level resets when you Resurface.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end)
scene.xpBar:SetScript("OnLeave", GameTooltip_Hide)

-- Floating combat-style text
local popLayer = CreateFrame("Frame", nil, f) -- above the scene so numbers show on top
popLayer:SetAllPoints()
popLayer:SetFrameLevel(rock:GetFrameLevel() + 10)
local pops, popIndex = {}, 0
for i = 1, 8 do
    local fs = popLayer:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    fs:Hide()
    pops[i] = fs
end
local function popText(text, r, g, b)
    if not f:IsShown() then return end
    popIndex = popIndex % #pops + 1
    local fs = pops[popIndex]
    fs:SetText(text)
    fs:SetTextColor(r, g, b)
    fs.t, fs.x = 0, random(-30, 30)
    fs:ClearAllPoints()
    fs:SetPoint("CENTER", rock, "CENTER", fs.x, 10)
    fs:SetAlpha(1)
    fs:Show()
end

-- Upgrade rows
local rows = {}
for i, u in ipairs(UPGRADES) do
    local row = CreateFrame("Frame", nil, f)
    row:SetSize(300, 40)
    row:SetPoint("TOPLEFT", 15, -300 - (i - 1) * 44)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(34, 34)
    row.icon:SetPoint("LEFT")
    row.icon:SetTexture(u.icon)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, -2)

    row.info = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.info:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)

    row.btn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.btn:SetSize(84, 24)
    row.btn:SetPoint("RIGHT")
    row.btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(upgradeName(u, db.lv[u.key]))
        GameTooltip:AddLine(u.tip, 1, 1, 1, true)
        if u.material then
            local nextMat = MATERIALS[min(floor(db.lv[u.key] / 10) + 2, #MATERIALS)]
            if nextMat ~= materialFor(db.lv[u.key]) then
                GameTooltip:AddLine(("Upgrades to %s %s at level %d."):format(nextMat.name, u.material,
                    (floor(db.lv[u.key] / 10) + 1) * 10), 0.4, 0.8, 1, true)
            end
        end
        GameTooltip:AddLine("Shift-click to buy as many as you can afford.", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    row.btn:SetScript("OnLeave", GameTooltip_Hide)

    row.u = u
    rows[i] = row
end

-- Glow on a button: a pulsing highlight. (The action-button overlay glow is deprecated and
-- stretches badly on wide buttons, so it isn't used.)
local function setGlow(btn, on)
    on = on and true or false
    if btn.glowOn == on then return end
    btn.glowOn = on
    if not btn.pulse then
        local t = btn:CreateTexture(nil, "OVERLAY")
        t:SetTexture("Interface\\Buttons\\UI-Panel-Button-Highlight")
        t:SetTexCoord(0, 0.625, 0, 0.6875)
        t:SetBlendMode("ADD")
        t:SetAllPoints()
        local ag = t:CreateAnimationGroup()
        ag:SetLooping("BOUNCE")
        local a = ag:CreateAnimation("Alpha")
        a:SetFromAlpha(0.1)
        a:SetToAlpha(1)
        a:SetDuration(0.6)
        btn.pulse, btn.pulseAnim = t, ag
    end
    btn.pulse:SetShown(on)
    if on then btn.pulseAnim:Play() else btn.pulseAnim:Stop() end
end

-- Bottom row: Talents + Resurface
local talentsBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
talentsBtn:SetSize(90, 26)
talentsBtn:SetPoint("BOTTOMLEFT", 15, 14)
talentsBtn:SetText("Talents")
talentsBtn:SetScript("OnClick", function() if ns.ToggleTalents then ns.ToggleTalents() end end)
talentsBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Talents")
    GameTooltip:AddLine("Spend talent points from Resurfacing and first Guardian kills. Talents are permanent.", 1, 1, 1, true)
    GameTooltip:AddDoubleLine("Unspent", tostring(db.tp), 1, 1, 1, 0.2, 1, 0.2)
    GameTooltip:Show()
end)
talentsBtn:SetScript("OnLeave", GameTooltip_Hide)

local resurfaceBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
resurfaceBtn:SetSize(200, 26)
resurfaceBtn:SetPoint("BOTTOMRIGHT", -15, 14)
resurfaceBtn:SetNormalFontObject("GameFontNormalSmall")
resurfaceBtn:SetHighlightFontObject("GameFontHighlightSmall")
resurfaceBtn:SetDisabledFontObject("GameFontDisableSmall")
resurfaceBtn:SetMotionScriptsWhileDisabled(true)
resurfaceBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Resurface")
    GameTooltip:AddLine(("Reset your ore, depth, upgrades and level. Your level becomes talent points (1 per level above %d), and your depth becomes Core Shards (each +%d%% damage and ore). Requires depth %d.")
        :format(T.tpFreeLevels, floor(T.shardBonus * 100 + 0.5), T.resurfaceDepth), 1, 1, 1, true)
    GameTooltip:Show()
end)
resurfaceBtn:SetScript("OnLeave", GameTooltip_Hide)

--------------------------------------------------------------------
-- Resurface panel (replaces a plain yes/no popup)
--------------------------------------------------------------------
local panel = CreateFrame("Frame", "StonedeepResurfaceFrame", f, "BasicFrameTemplateWithInset")
panel:SetSize(300, 290)
panel:SetPoint("CENTER", f, "CENTER")
panel:SetFrameStrata("DIALOG")
panel:SetToplevel(true)
panel:EnableMouse(true)
panel:Hide()
tinsert(UISpecialFrames, "StonedeepResurfaceFrame")

local function pText(font, x, y)
    local fs = panel:CreateFontString(nil, "OVERLAY", font)
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetJustifyH("LEFT")
    return fs
end
local function pRule(y)
    local t = panel:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(1, 1, 1, 0.15)
    t:SetHeight(1)
    t:SetPoint("TOPLEFT", 14, y)
    t:SetPoint("TOPRIGHT", -14, y)
    return t
end
-- A line placed under another one, so wrapped text pushes the rest down.
local function pBelow(font, above, gap)
    local fs = panel:CreateFontString(nil, "OVERLAY", font)
    fs:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -gap)
    fs:SetJustifyH("LEFT")
    fs:SetWidth(268)
    return fs
end
local P = {}
P.title = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
P.title:SetPoint("TOP", 0, -5)
P.title:SetText("Resurface?")
P.reached = pText("GameFontNormal", 16, -34)
P.level = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
P.level:SetPoint("TOPRIGHT", -16, -34)
pRule(-54)
pText("GameFontHighlight", 16, -66):SetText("Talent points")
P.tp = pText("GameFontNormalLarge", 128, -63)
P.tpNote = pText("GameFontDisableSmall", 172, -67)
pText("GameFontHighlight", 16, -90):SetText("Core Shards")
P.shards = pText("GameFontNormalLarge", 128, -87)
P.shardNote = pText("GameFontDisableSmall", 172, -91)
pRule(-110)
P.slain = pText("GameFontHighlightSmall", 16, -118)
P.slain:SetWidth(268)
P.stop = pBelow("GameFontHighlightSmall", P.slain, 8)
P.nextPt = pBelow("GameFontHighlightSmall", P.stop, 4)
local rule3 = panel:CreateTexture(nil, "ARTWORK")
rule3:SetColorTexture(1, 1, 1, 0.15)
rule3:SetHeight(1)
rule3:SetPoint("TOPLEFT", P.nextPt, "BOTTOMLEFT", -2, -8)
rule3:SetPoint("RIGHT", panel, "RIGHT", -14, 0)
P.keep = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
P.keep:SetPoint("TOPLEFT", rule3, "BOTTOMLEFT", 2, -8)
P.keep:SetText("|cff40ff40Keep:|r talents, shards, trophies, gems")
pBelow("GameFontHighlightSmall", P.keep, 4):SetText("|cffff6060Reset:|r ore, depth, upgrades, level")
-- Long slain lists collapse to a count; hover the line for the names.
P.slainHover = CreateFrame("Frame", nil, panel)
P.slainHover:SetAllPoints(P.slain)
P.slainHover:EnableMouse(true)
P.slainHover:SetScript("OnEnter", function(self)
    if not db or #db.runSlain == 0 then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Slain this run")
    for _, n in ipairs(db.runSlain) do GameTooltip:AddLine(guardianInfo(n).label, 1, 1, 1) end
    GameTooltip:Show()
end)
P.slainHover:SetScript("OnLeave", GameTooltip_Hide)

P.go = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
P.go:SetSize(120, 24)
P.go:SetPoint("BOTTOMLEFT", 18, 14)
P.go:SetText("|cff40ff40Resurface|r")
P.stay = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
P.stay:SetSize(120, 24)
P.stay:SetPoint("BOTTOMRIGHT", -18, 14)
P.stay:SetText("Keep digging")
P.stay:SetScript("OnClick", function() panel:Hide() end)

local function refreshPanel()
    if not db then return end
    if not canResurface() then panel:Hide(); return end
    local L = levelFor(db.xp)
    local layer = layerFor(db.runBest)
    P.reached:SetText(("Reached depth %d - %s"):format(db.runBest, layer.vein))
    P.level:SetText(("Level %d"):format(L))
    P.tp:SetText(("|cff40ff40+%d|r"):format(talentGain()))
    P.tpNote:SetText(("(level %d - %d)"):format(L, T.tpFreeLevels))
    local shards = db.shards + shardGain()
    P.shards:SetText(("|cff40ff40+%d|r"):format(shardGain()))
    P.shardNote:SetText(("(%d total, +%d%%)"):format(shards, floor(shards * T.shardBonus * 100 + 0.5)))
    local names = {}
    for _, n in ipairs(db.runSlain) do names[#names + 1] = guardianInfo(n).label end
    if #names == 0 then
        P.slain:SetText("Slain this run:  |cff999999none|r")
    elseif #names <= 2 then
        P.slain:SetText("Slain this run:  " .. table.concat(names, ", "))
    else
        P.slain:SetText(("Slain this run:  %d  |cff999999(hover for names)|r"):format(#names))
    end
    local g = currentGuardian()
    if g then
        P.stop:SetText(("Stopped by:  |cffff5050%s|r  (best: %d%% HP left)"):format(g.label, floor(db.gFight.best * 100 + 0.5)))
    else
        P.stop:SetText(("Stopped at:  depth %d"):format(db.depth))
    end
    if g and db.gFight.stuck then
        P.nextPt:SetText("")
    else
        local nextL = max(L + 1, T.tpFreeLevels + 1)
        P.nextPt:SetText(("Next point at level %d - %s XP to go"):format(nextL, fmt(xpForLevel(nextL) - db.xp)))
    end
end
local panelAcc = 0
panel:SetScript("OnShow", refreshPanel)
panel:SetScript("OnUpdate", function(_, dt)
    panelAcc = panelAcc + dt
    if panelAcc >= 0.25 then panelAcc = 0; refreshPanel() end
end)

--------------------------------------------------------------------
-- Refresh
--------------------------------------------------------------------
local shownSerial -- which block the scene is currently drawing

local function refreshHeader()
    oreText:SetText(("|cffffd100%s|r ore"):format(fmt(db.ore)))
    depthText:SetText(("Depth %d   -   Best %d"):format(db.depth, db.best))
    local expedition = ""
    if db.resurfaces > 0 then
        expedition = ("   |cff999999Expedition %d|r"):format(db.resurfaces + 1)
        title:SetText(("Stonedeep - Expedition %d"):format(db.resurfaces + 1))
    end
    if db.shards > 0 then
        shardText:SetText(("|cff66ccffCore Shards: %d  (+%d%%)|r%s")
            :format(db.shards, floor(db.shards * T.shardBonus * 100 + 0.5), expedition))
    else
        shardText:SetText(expedition)
    end
end

-- The stat line: click and drill, or the Guardian fight readout.
local function refreshStats(mult, why)
    local g = currentGuardian()
    if not g then
        local color = mult > 1 and "|cff00ff00" or "|cff999999"
        statText:SetText(("Click %s   Drill %s/s   %s%s x%.3g|r")
            :format(fmt(clickDamage()), fmt(drillDPS() * mult), color, why, mult))
        return
    end
    local fight = db.gFight
    local dps, hps = fightRates()
    local bestLeft = floor(fight.best * 100 + 0.5)
    if fight.stuck then
        -- capped below 100%: a fight this slow counts as stuck even if the ratio edges over
        statText:SetText(("|cffff5050Too strong (%d%%).|r Resurface: +%d talents, +%d shards")
            :format(min(99, floor(fight.ratio * 100 + 0.5)), talentGain(), shardGain()))
    elseif nominalRegen() <= 0 then
        statText:SetText(("|cff40ff40You %s/s|r   No healing   Best: %d%% left"):format(fmt(dps), bestLeft))
    else
        local color = dps >= hps and "|cff40ff40" or "|cffff5050"
        statText:SetText(("%sYou %s/s  vs  Heals %s/s|r   Best: %d%% left"):format(color, fmt(dps), fmt(hps), bestLeft))
    end
end

local function refreshScene(mult)
    local g = currentGuardian()
    if shownSerial ~= blockSerial then
        shownSerial = blockSerial
        scene:SetLook(sceneLook())
    end
    scene:SetDamage(db.hp / db.maxHP)
    scene:SetPick(materialFor(db.lv.pick).color)
    scene:SetDrill(db.lv.drill, materialFor(db.lv.drill).color, mult)
    local layerNum = floor((db.depth - 1) / T.tierSize) + 1
    scene:SetLayerText(("Layer %d  -  %d/%d%s"):format(layerNum, (db.depth - 1) % T.tierSize + 1, T.tierSize,
        g and "  |cffff5050Guardian|r" or ""))
    local L = levelFor(db.xp)
    scene:SetXP((db.xp - xpForLevel(L)) / xpToNext(L), L)
    scene:SetSlam(tr("seismicSlam") > 0 and slamCharge or nil, T.slamEvery)
    scene:SetHealing(g ~= nil and guardianRegen() > 0 and db.hp < db.maxHP)
end

local function refreshRows()
    for _, row in ipairs(rows) do
        local u = row.u
        local lvl = db.lv[u.key]
        row.name:SetText(("%s |cff999999Lv %d|r"):format(upgradeName(u, lvl), lvl))
        if isMaxed(u) then
            row.info:SetText("Maxed")
            row.btn:SetText("MAX")
            row.btn:Disable()
        else
            row.info:SetText(u.info(lvl))
            local c = upgradeCost(u)
            row.btn:SetText(fmt(c))
            row.btn:SetEnabled(db.ore >= c)
        end
    end
end

local function refreshButtons()
    talentsBtn:SetText(db.tp > 0 and ("Talents (%d)"):format(db.tp) or "Talents")
    setGlow(talentsBtn, db.tp > 0)
    if canResurface() then
        resurfaceBtn:SetText(("Resurface  +%d TP  +%d shards"):format(talentGain(), shardGain()))
        resurfaceBtn:Enable()
    else
        resurfaceBtn:SetText(("Resurface (reach depth %d)"):format(T.resurfaceDepth))
        resurfaceBtn:Disable()
    end
    setGlow(resurfaceBtn, canResurface() and currentGuardian() ~= nil and db.gFight.stuck)
end

local function refresh()
    if not db or not f:IsShown() then return end
    refreshHeader()
    local name, icon = blockLook()
    blockText:SetText(("|T%s:16:16|t %s"):format(icon, name))
    bar:SetValue(db.hp / db.maxHP)
    local g = currentGuardian()
    if g then
        bar.text:SetText(("%s / %s  (+%.2g%%/s)"):format(fmt(db.hp), fmt(db.maxHP), nominalRegen() / db.maxHP * 100))
    else
        bar.text:SetText(fmt(db.hp) .. " / " .. fmt(db.maxHP))
    end
    local mult, why = travelMult()
    refreshScene(mult)
    refreshStats(mult, why)
    refreshRows()
    refreshButtons()
end

--------------------------------------------------------------------
-- Interactions
--------------------------------------------------------------------
rock:SetScript("OnClick", function()
    local dmg, crit, slam = mineClick()
    scene:Swing(crit)
    if slam then
        scene:Slam()
        popText(fmt(dmg) .. "!!", 1, 0.5, 0.1)
    elseif crit then
        popText(fmt(dmg) .. "!", 1, 0.85, 0.1)
    else
        popText(fmt(dmg), 1, 1, 1)
    end
    refresh()
end)

-- A new material (or the very first drill) gets a banner.
local function announceUpgrade(u, before)
    if not u.material or not f:IsShown() then return end
    local mat = materialFor(db.lv[u.key])
    if mat ~= materialFor(before) or (u.key == "drill" and before == 0) then
        scene:Banner(mat.name .. " " .. u.material .. "!", rgb(mat.color))
        scene:Celebrate(mat.color)
    end
end

for _, row in ipairs(rows) do
    row.btn:SetScript("OnClick", function()
        local u = row.u
        local before = db.lv[u.key]
        if buy(u, IsShiftKeyDown()) > 0 then
            sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
            announceUpgrade(u, before)
        end
        refresh()
    end)
end

StaticPopupDialogs["STONEDEEP_WIPE"] = {
    text = "Erase ALL Stonedeep progress, including Core Shards and talents?",
    button1 = YES, button2 = NO,
    OnAccept = function()
        StonedeepDB = nil
        ReloadUI()
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local lastLayer
P.go:SetScript("OnClick", function()
    panel:Hide()
    if not resurface() then return end
    lastLayer = nil
    sound("IG_QUEST_LIST_COMPLETE")
    scene:Banner("Back to the surface!", 0.4, 0.8, 1)
    refresh()
    if db.tp > 0 and ns.ShowTalents then ns.ShowTalents() end
end)
resurfaceBtn:SetScript("OnClick", function()
    if panel:IsShown() then panel:Hide() else panel:Show() end
end)

local function say(msg) print("|cff33ff99Stonedeep|r: " .. msg) end

onBreak = function(reward, kind, kill)
    if kill then
        local g = guardianInfo(kill.n)
        if kill.first then
            say(("First kill! %s slain - |cff40ff40+%d talent points|r."):format(g.label, T.tpFirstKill))
        end
    end
    if f:IsShown() then
        scene:Break()                -- burst in the old block's colors...
        shownSerial = blockSerial
        scene:SetLook(sceneLook())   -- ...then show the new block
        if kill then
            local g = guardianInfo(kill.n)
            if kill.first then
                scene:Banner(g.name .. " slain!", rgb(g.color))
                scene:Banner(("First kill! +%d talent points"):format(T.tpFirstKill), 0.2, 1, 0.2)
            else
                scene:Banner(g.name .. " slain!", rgb(g.color))
            end
        end
        local layer = layerFor(db.depth)
        if lastLayer and layer ~= lastLayer then
            scene:Banner("New layer: " .. layer.vein, unpack(ORES[layer.ore].color))
            scene:Celebrate(ORES[layer.ore].color)
        end
        lastLayer = layer
        local cg = currentGuardian()
        if cg then scene:Banner(cg.name .. " blocks the way!", rgb(cg.color)) end
    end
    if kind == "guardian" then popText("+" .. fmt(reward), 1, 0.45, 0.2)
    elseif kind == "ooze" then popText("+" .. fmt(reward), 0.55, 1, 0.45)
    elseif kind == "rare" then popText("+" .. fmt(reward), 1, 0.55, 0)
    elseif kind == "gem" then popText("+" .. fmt(reward), 0, 1, 0.8)
    else popText("+" .. fmt(reward), 1, 0.82, 0) end
end

onLevelUp = function(level)
    if not f:IsShown() then return end
    if level > T.tpFreeLevels then
        scene:Banner(("Level %d! (+%d talents on Resurface)"):format(level, level - T.tpFreeLevels), 0.75, 0.55, 1)
    else
        scene:Banner(("Level %d!"):format(level), 0.75, 0.55, 1)
    end
end

-- Returns true if the banner was shown (so it's only marked as seen when it really was).
onGuardianStuck = function()
    if not f:IsShown() then return false end
    scene:Banner("Too strong! Time to Resurface?", 1, 0.35, 0.3)
    return true
end

onRubbleCapped = function()
    popText("Rubble picked clean", 0.6, 0.6, 0.6)
end

-- Animation + UI refresh (only runs while the window is visible)
local uiAcc, rubbleAcc = 0, 0
f:SetScript("OnUpdate", function(_, dt)
    for _, fs in ipairs(pops) do
        if fs:IsShown() then
            fs.t = fs.t + dt
            if fs.t >= 0.8 then
                fs:Hide()
            else
                fs:SetPoint("CENTER", rock, "CENTER", fs.x, 10 + fs.t * 60)
                fs:SetAlpha(1 - fs.t / 0.8)
            end
        end
    end
    -- Rubble ore trickles in with every hit: show it once a second, in grey.
    rubbleAcc = rubbleAcc + dt
    if rubbleAcc >= 1 then
        rubbleAcc = 0
        if rubblePending > 0 then popText("+" .. fmt(rubblePending), 0.65, 0.65, 0.65) end
        rubblePending = 0
    end
    uiAcc = uiAcc + dt
    if uiAcc >= 0.1 then uiAcc = 0; refresh() end
end)
f:SetScript("OnShow", function()
    rubblePending = 0 -- rubble earned while closed isn't popped all at once on opening
    refresh()
end)

--------------------------------------------------------------------
-- Game loop (always runs, even with the window closed)
--------------------------------------------------------------------
local ticker = CreateFrame("Frame")
local saveAcc = 0
ticker:SetScript("OnUpdate", function(_, dt)
    if not db then return end
    clock = clock + dt
    updateTravel(dt)
    if slamPause > 0 then slamPause = slamPause - dt end
    if deepWoundsT > 0 then deepWoundsT = deepWoundsT - dt end
    if rhythmStacks > 0 and clock - lastClick > T.rhythmWindow then rhythmStacks = 0 end
    local dps = drillDPS()
    if dps > 0 then dealDamage(dps * travelMult() * dt, true) end
    if db.kind == "guardian" then updateGuardian(dt) end
    saveAcc = saveAcc + dt
    if saveAcc > 30 then saveAcc = 0; db.lastSeen = time() end
end)

-- Gnomish Foreman: buys the cheapest affordable upgrade every few seconds.
C_Timer.NewTicker(T.foremanEvery, function()
    if not db or not db.foreman or tr("foreman") <= 0 then return end
    local u = cheapestUpgrade()
    if not u then return end
    local before = db.lv[u.key]
    if buy(u, false) > 0 then announceUpgrade(u, before) end
    refresh()
end)

--------------------------------------------------------------------
-- Auto-open while flying, auto-hide in combat
--------------------------------------------------------------------
local suppressHide, autoOpened, userClosedFlight, hiddenForCombat = false, false, false, false

-- Auto-hide (combat, landing) takes the talent window along, and auto-show brings it back.
local talentsHiddenWithMain = false
local function hideQuietly()
    suppressHide = true
    f:Hide()
    suppressHide = false
    if ns.TalentsShown and ns.TalentsShown() then
        ns.HideTalents()
        talentsHiddenWithMain = true
    end
end
local function showQuietly()
    f:Show()
    if talentsHiddenWithMain and ns.ShowTalents then ns.ShowTalents() end
    talentsHiddenWithMain = false
end

f:SetScript("OnHide", function()
    if not suppressHide and isAirborne() then userClosedFlight = true end
    autoOpened = false
end)

C_Timer.NewTicker(1, function()
    if not db or not db.autoFly or InCombatLockdown() then return end
    if isAirborne() then
        if not f:IsShown() and not userClosedFlight then
            showQuietly()
            autoOpened = true
        end
    else
        userClosedFlight = false
        if autoOpened then hideQuietly() end
    end
end)

--------------------------------------------------------------------
-- Toggle, slash commands, events
--------------------------------------------------------------------
function Stonedeep_Toggle()
    if f:IsShown() then f:Hide() else f:Show() end
end

--------------------------------------------------------------------
-- Minimap button: left-click to open/close, drag to move around the edge
--------------------------------------------------------------------
local mm = CreateFrame("Button", "StonedeepMinimapButton", Minimap)
mm:SetSize(31, 31)
mm:SetFrameStrata("MEDIUM")
mm:SetFrameLevel(8)
mm:RegisterForClicks("LeftButtonUp")
mm:RegisterForDrag("LeftButton")
mm:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

local mmBg = mm:CreateTexture(nil, "BACKGROUND")
mmBg:SetSize(20, 20)
mmBg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
mmBg:SetPoint("TOPLEFT", 7, -5)

local mmIcon = mm:CreateTexture(nil, "ARTWORK")
mmIcon:SetSize(17, 17)
mmIcon:SetTexture("Interface\\Icons\\Trade_Mining")
mmIcon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
mmIcon:SetPoint("TOPLEFT", 7, -6)

local mmBorder = mm:CreateTexture(nil, "OVERLAY")
mmBorder:SetSize(53, 53)
mmBorder:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
mmBorder:SetPoint("TOPLEFT")

local function placeMinimapButton()
    local a = math.rad(db.minimap.angle)
    local r = Minimap:GetWidth() / 2 + 10
    mm:ClearAllPoints()
    mm:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function dragMinimapButton()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    db.minimap.angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
    placeMinimapButton()
end

mm:SetScript("OnDragStart", function(self)
    self:LockHighlight()
    self:SetScript("OnUpdate", dragMinimapButton)
end)
mm:SetScript("OnDragStop", function(self)
    self:UnlockHighlight()
    self:SetScript("OnUpdate", nil)
end)
mm:SetScript("OnClick", function() Stonedeep_Toggle() end)
mm:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Stonedeep")
    if db then
        GameTooltip:AddDoubleLine("Ore", fmt(db.ore), 1, 1, 1, 1, 0.82, 0)
        GameTooltip:AddDoubleLine("Depth", tostring(db.depth), 1, 1, 1, 1, 1, 1)
        if db.tp > 0 then GameTooltip:AddDoubleLine("Talent points", tostring(db.tp), 1, 1, 1, 0.2, 1, 0.2) end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click to open or close.", 0.6, 0.6, 0.6)
    GameTooltip:AddLine("Drag to move. /dig minimap to hide.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
mm:SetScript("OnLeave", GameTooltip_Hide)

local function updateMinimapButton()
    if db.minimap.hide then mm:Hide() else mm:Show(); placeMinimapButton() end
end

SLASH_STONEDEEP1 = "/dig"
SLASH_STONEDEEP2 = "/stonedeep"
SlashCmdList["STONEDEEP"] = function(msg)
    msg = strtrim(msg or ""):lower()
    if msg == "auto" then
        db.autoFly = not db.autoFly
        say("auto-open while flying is " .. (db.autoFly and "ON" or "OFF"))
    elseif msg == "combat" then
        db.hideInCombat = not db.hideInCombat
        say("hide in combat is " .. (db.hideInCombat and "ON" or "OFF"))
    elseif msg == "minimap" then
        db.minimap.hide = not db.minimap.hide
        updateMinimapButton()
        say("minimap button is " .. (db.minimap.hide and "HIDDEN" or "SHOWN"))
    elseif msg == "talents" or msg == "t" then
        if ns.ToggleTalents then ns.ToggleTalents() end
    elseif msg == "wipe" then
        StaticPopup_Show("STONEDEEP_WIPE")
    elseif msg == "help" then
        say("/dig - toggle window, /dig talents - talent window, /dig auto - auto-open on flight paths, /dig combat - hide in combat, /dig minimap - show/hide minimap button, /dig wipe - erase all progress")
    else
        Stonedeep_Toggle()
    end
end

--------------------------------------------------------------------
-- Save data
--------------------------------------------------------------------
local DEFAULTS = {
    ore = 0, totalOre = 0, depth = 1, best = 1, runBest = 1,
    shards = 0, resurfaces = 0,
    autoFly = true, hideInCombat = true,
    xp = 0, bestLevel = 1, tp = 0, tpTotal = 0, runKills = 0, foreman = true,
}
-- Saved tables every save needs (created empty, never shared between saves).
local TABLE_FIELDS = { "talents", "guardians", "gemsFound", "runZones", "runSlain" }

-- Saves from before talents: credit the current run with XP for the depth it already
-- reached, and thank veterans with 5 talent points per past Resurface (max 40).
-- Shards are untouched, and no Guardian counts as slain.
local function migrateTalents()
    if db.talentVersion then return end
    local xp = 0
    for d = 1, db.runBest - 1 do xp = xp + blockXP(d) * 1.25 end
    db.xp = xp
    db.bestLevel = max(db.bestLevel, levelFor(xp))
    db.tp = min(40, 5 * db.resurfaces)
    db.tpTotal = db.tp
    db.talentVersion = 1
end

-- Offline progress: drills earn ore at reduced efficiency (no depth gained).
-- A Guardian in the way only lets them scavenge rubble, and gives no XP.
local function offlineProgress()
    if not db.lastSeen then return end
    local away = min(time() - db.lastSeen, offlineCap())
    local dps = drillDPS()
    if away <= 60 or dps <= 0 then return end
    local g = currentGuardian()
    if g then
        local before = db.ore
        addRubble(dps * away * offlineEff())
        rubblePending = 0
        local earned = db.ore - before
        if earned > 0 then
            say(("%s blocks the mine. Your drills scavenged |cffffd100%s|r ore of rubble while you were away.")
                :format(g.label, fmt(earned)))
        else
            say(("%s still blocks the mine. /dig to fight it."):format(g.label))
        end
        return
    end
    local blocks = dps * away * offlineEff() / db.maxHP
    local earned = blocks * blockReward(db.depth, "normal")
    addOre(earned)
    local journal = tr("travelJournal")
    if journal > 0 then
        -- At most one level's worth per login: drills chew through many blocks offline,
        -- and uncapped this turned 8 h into hundreds of talent points.
        local xp = min(blocks * blockXP(db.depth) * 0.25 * journal, xpToNext(levelFor(db.xp)))
        addXP(xp)
        say(("your drills mined |cffffd100%s|r ore and |cffbb88ff%s|r XP while you were away. /dig to play.")
            :format(fmt(earned), fmt(xp)))
    else
        say(("your drills mined |cffffd100%s|r ore while you were away. /dig to play."):format(fmt(earned)))
    end
end

-- Cartographer: a Survey Cache the first time you enter each zone during a run.
local function surveyZone()
    if not db or tr("cartographer") <= 0 or not GetRealZoneText then return end
    local zone = GetRealZoneText()
    if not usable(zone) or type(zone) ~= "string" or zone == "" or db.runZones[zone] then return end
    db.runZones[zone] = true
    -- While a Guardian blocks the mine the ore shares the rubble cap (only what's left of it is
    -- paid), so flying through new zones can't buy your way past a wall. The XP is always paid.
    local blocks = T.cartoOre
    local g = currentGuardian()
    if g then
        blocks = min(blocks, max(0, T.gRubbleCap - db.gFight.rubble))
        db.gFight.rubble = db.gFight.rubble + blocks
    end
    local ore = blocks * blockReward(db.depth, "normal")
    addOre(ore)
    addXP(T.cartoXP * blockXP(db.depth))
    if f:IsShown() then scene:Banner("Survey Cache: " .. zone, 0.95, 0.85, 0.45) end
    if g and blocks < T.cartoOre then
        say(("Survey Cache in %s: |cffffd100%s|r ore (%s has picked the rest clean)."):format(zone, fmt(ore), g.label))
    else
        say(("Survey Cache in %s: |cffffd100%s|r ore."):format(zone, fmt(ore)))
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        StonedeepDB = StonedeepDB or {}
        db = StonedeepDB
        for k, v in pairs(DEFAULTS) do if db[k] == nil then db[k] = v end end
        for _, k in ipairs(TABLE_FIELDS) do if type(db[k]) ~= "table" then db[k] = {} end end
        migrateTalents()
        if type(db.gFight) ~= "table" then db.gFight = freshFight() end
        for k, v in pairs(freshFight()) do if db.gFight[k] == nil then db.gFight[k] = v end end
        db.lv = db.lv or {}
        for _, u in ipairs(UPGRADES) do db.lv[u.key] = db.lv[u.key] or 0 end
        -- New save, or a block from an older version: roll a fresh block at the same depth.
        if not db.maxHP or db.blockVersion ~= BLOCK_VERSION or (db.kind == "guardian" and not db.guardian) then
            newBlock()
        end
        db.minimap = db.minimap or {}
        db.minimap.angle = db.minimap.angle or 220
        updateMinimapButton()
        if db.pos then
            f:ClearAllPoints()
            f:SetPoint(db.pos[1], UIParent, db.pos[2], db.pos[3], db.pos[4])
        end

    elseif event == "PLAYER_LOGIN" then
        offlineProgress()
        db.lastSeen = time()

    elseif event == "PLAYER_LOGOUT" then
        db.lastSeen = time()

    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        surveyZone()

    elseif event == "PLAYER_REGEN_DISABLED" then
        if db.hideInCombat and f:IsShown() then
            hiddenForCombat = true
            hideQuietly()
        end

    elseif event == "PLAYER_REGEN_ENABLED" then
        if hiddenForCombat then
            hiddenForCombat = false
            showQuietly()
        end
    end
end)

--------------------------------------------------------------------
-- Shared with Talents.lua (loaded after this file)
--------------------------------------------------------------------
ns.T = T
ns.fmt = fmt
ns.say = say
ns.sound = sound
ns.usable = usable
ns.GEMS = GEMS
ns.GEM_ORDER = GEM_ORDER
ns.GEM_FALLBACK_ICON = GEM_FALLBACK_ICON
ns.itemIcon = itemIcon
ns.mainFrame = f
ns.getDB = function() return db end
ns.canRespec = function() return db ~= nil and canRespec() end
ns.slainCount = function() return slainCount() end
ns.gemsFoundCount = function() return gemsFoundCount() end
ns.OnTalentsChanged = function() refresh() end
