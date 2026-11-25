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
local GEM_FALLBACK_ICON = "INV_Misc_Gem_Diamond_01"
local BLOCK_VERSION = 2 -- bump when block data changes, so old saves get a fresh block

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

--------------------------------------------------------------------
-- Formulas
--------------------------------------------------------------------
local function shardMult()     return 1 + T.shardBonus * db.shards end
local function clickDamage(l)  l = l or db.lv.pick;    return (1 + l) * 2 ^ floor(l / 10) * shardMult() end
local function drillDPS(l)     l = l or db.lv.drill;   return l * 0.5 * 2 ^ floor(l / 10) * shardMult() end
local function critChance(l)   l = l or db.lv.crit;    return min(0.05 + 0.02 * l, 0.55) end
local function fortuneMult(l)  l = l or db.lv.fortune; return 1 + 0.25 * l end

--------------------------------------------------------------------
-- Travel detection
-- This client can return "secret" values that addons may not compare or test
-- (GetUnitSpeed does). Every game value goes through usable()/flag() first, and
-- if the speed is secret we measure it ourselves from the player's position.
--------------------------------------------------------------------
local issecret = issecretvalue or function() return false end
local function usable(v) return v ~= nil and not issecret(v) end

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
local function travelMult() return currentTravel.mult, currentTravel.name end

local UPGRADES = {
    { key = "pick", name = "Pick", material = "Pick", icon = "Interface\\Icons\\Trade_Mining", base = 10, growth = 1.12,
      tip = "Increases damage per click. Every 10 levels it's reforged from a better metal and its damage doubles.",
      info = function(l) return ("Click: %s -> %s"):format(fmt(clickDamage(l)), fmt(clickDamage(l + 1))) end },
    { key = "drill", name = "Drill", material = "Drill", icon = "Interface\\Icons\\Trade_Engineering", base = 25, growth = 1.14,
      tip = "Mines automatically, even while the window is closed. Every 10 levels it's rebuilt from a better metal and its speed doubles.",
      info = function(l) return ("Drill: %s/s -> %s/s"):format(fmt(drillDPS(l)), fmt(drillDPS(l + 1))) end },
    { key = "crit", name = "Lucky Strikes", icon = "Interface\\Icons\\Ability_BackStab", base = 100, growth = 1.6, max = 25,
      tip = "Chance for a click to deal triple damage.",
      info = function(l) return ("Crit: %d%% -> %d%%"):format(floor(critChance(l) * 100 + 0.5), floor(critChance(l + 1) * 100 + 0.5)) end },
    { key = "fortune", name = "Prospector's Eye", icon = "Interface\\Icons\\INV_Misc_Coin_01", base = 50, growth = 1.25,
      tip = "Increases ore from every block.",
      info = function(l) return ("Ore: x%.2f -> x%.2f"):format(fortuneMult(l), fortuneMult(l + 1)) end },
}

local function upgradeCost(u) return floor(u.base * u.growth ^ db.lv[u.key]) end
local function isMaxed(u) return u.max and db.lv[u.key] >= u.max end
-- "Mithril Pick", "Copper Drill"... for pick and drill; the plain name for the rest.
local function upgradeName(u, level)
    if u.material then return materialFor(level).name .. " " .. u.material end
    return u.name
end

--------------------------------------------------------------------
-- Game state
--------------------------------------------------------------------
local onBreak -- UI callback, set later
local blockSerial = 0 -- goes up every time a new block appears, so the scene knows to redraw

local function newBlock()
    local d = db.depth
    local layer = layerFor(d)
    local kind = "normal"
    if d % T.oozeEvery == 0 then kind = "ooze"
    elseif layer.rare and random() < T.rareChance then kind = "rare"
    elseif random() < T.gemChance then kind = "gem" end
    local hp = T.hpBase * T.hpGrowth ^ (d - 1)
    if kind == "ooze" then hp = hp * T.oozeHP elseif kind == "rare" then hp = hp * T.rareHP end
    db.kind, db.maxHP, db.hp = kind, hp, hp
    db.gem = (kind == "gem") and layer.gems[random(#layer.gems)] or nil
    db.blockVersion = BLOCK_VERSION
    blockSerial = blockSerial + 1
end

local function blockReward(d, kind)
    local r = T.oreBase * T.oreGrowth ^ (d - 1) * fortuneMult() * shardMult()
    if kind == "ooze" then r = r * T.oozeOre
    elseif kind == "rare" then r = r * T.rareOre
    elseif kind == "gem" then r = r * T.gemOre end
    return r
end

-- What the current block looks like: name, icon, and an optional green ooze tint.
local function blockLook()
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
    return {
        kind = db.kind,
        oreColor = ORES[oreKey].color,
        gemColor = gem and gem.color or { 1, 1, 1 },
        rockTint = layer.rock,
        wallTint = layer.wall,
    }
end

local function addOre(n)
    db.ore = db.ore + n
    db.totalOre = db.totalOre + n
end

local function breakBlock()
    local reward = blockReward(db.depth, db.kind)
    local kind = db.kind
    addOre(reward)
    db.depth = db.depth + 1
    db.best = max(db.best, db.depth)
    db.runBest = max(db.runBest, db.depth)
    newBlock()
    if onBreak then onBreak(reward, kind) end
end

local function dealDamage(amount)
    local breaks = 0
    while amount > 0 and breaks < 25 do
        if amount >= db.hp then
            amount = amount - db.hp
            breakBlock()
            breaks = breaks + 1
        else
            db.hp = db.hp - amount
            amount = 0
        end
    end
end

local function mineClick()
    local dmg = clickDamage()
    local crit = random() < critChance()
    if crit then dmg = dmg * T.critMult end
    dealDamage(dmg)
    return dmg, crit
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

local function shardGain() return floor((db.runBest / 25) ^ 1.5) end
local function canResurface() return db.runBest >= T.resurfaceDepth and shardGain() >= 1 end

local function resurface()
    if not canResurface() then return end
    db.shards = db.shards + shardGain()
    db.resurfaces = db.resurfaces + 1
    db.ore, db.depth, db.runBest = 0, 1, 1
    for k in pairs(db.lv) do db.lv[k] = 0 end
    newBlock()
end

--------------------------------------------------------------------
-- UI
--------------------------------------------------------------------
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

-- Hover the stat line to see every travel bonus.
local statHover = CreateFrame("Frame", nil, f)
statHover:SetPoint("TOPLEFT", statText, "TOPLEFT", -4, 3)
statHover:SetPoint("BOTTOMRIGHT", statText, "BOTTOMRIGHT", 4, -3)
statHover:EnableMouse(true)
statHover:SetScript("OnEnter", function(self)
    local current = travelMode()
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Travel bonus")
    GameTooltip:AddLine("Your drills mine faster the way you travel.", 1, 1, 1, true)
    GameTooltip:AddLine(" ")
    for _, m in ipairs(TRAVEL) do
        local r, g, b = 0.7, 0.7, 0.7
        if m == current then r, g, b = 0, 1, 0 end
        GameTooltip:AddDoubleLine(m.name, ("x%.3g"):format(m.mult), r, g, b, r, g, b)
    end
    GameTooltip:Show()
end)
statHover:SetScript("OnLeave", GameTooltip_Hide)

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

local resurfaceBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
resurfaceBtn:SetSize(220, 26)
resurfaceBtn:SetPoint("BOTTOM", 0, 14)
resurfaceBtn:SetMotionScriptsWhileDisabled(true)
resurfaceBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Resurface")
    GameTooltip:AddLine(("Reset your ore, depth and upgrades to gain Core Shards. Each shard permanently gives +%d%% damage and ore. Requires depth %d.")
        :format(floor(T.shardBonus * 100 + 0.5), T.resurfaceDepth), 1, 1, 1, true)
    GameTooltip:Show()
end)
resurfaceBtn:SetScript("OnLeave", GameTooltip_Hide)

local shownSerial -- which block the scene is currently drawing
local function refresh()
    if not db or not f:IsShown() then return end
    oreText:SetText(("|cffffd100%s|r ore"):format(fmt(db.ore)))
    depthText:SetText(("Depth %d   -   Best %d"):format(db.depth, db.best))
    if db.shards > 0 then
        shardText:SetText(("|cff66ccffCore Shards: %d  (+%d%%)|r"):format(db.shards, floor(db.shards * T.shardBonus * 100 + 0.5)))
    else
        shardText:SetText("")
    end

    local name, icon = blockLook()
    blockText:SetText(("|T%s:16:16|t %s"):format(icon, name))
    bar:SetValue(db.hp / db.maxHP)
    bar.text:SetText(fmt(db.hp) .. " / " .. fmt(db.maxHP))

    local mult, why = travelMult()

    -- the animated scene
    if shownSerial ~= blockSerial then
        shownSerial = blockSerial
        scene:SetLook(sceneLook())
    end
    scene:SetDamage(db.hp / db.maxHP)
    scene:SetPick(materialFor(db.lv.pick).color)
    scene:SetDrill(db.lv.drill, materialFor(db.lv.drill).color, mult)
    local layerNum = floor((db.depth - 1) / T.tierSize) + 1
    scene:SetLayerText(("Layer %d  -  %d/%d"):format(layerNum, (db.depth - 1) % T.tierSize + 1, T.tierSize))
    local color = mult > 1 and "|cff00ff00" or "|cff999999"
    statText:SetText(("Click %s   Drill %s/s   %s%s x%.3g|r")
        :format(fmt(clickDamage()), fmt(drillDPS() * mult), color, why, mult))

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

    if canResurface() then
        resurfaceBtn:SetText(("Resurface (+%d shards)"):format(shardGain()))
        resurfaceBtn:Enable()
    else
        resurfaceBtn:SetText(("Resurface (reach depth %d)"):format(T.resurfaceDepth))
        resurfaceBtn:Disable()
    end
end

-- Wire up interactions
rock:SetScript("OnClick", function()
    local dmg, crit = mineClick()
    scene:Swing(crit)
    if crit then popText(fmt(dmg) .. "!", 1, 0.85, 0.1) else popText(fmt(dmg), 1, 1, 1) end
    refresh()
end)

for _, row in ipairs(rows) do
    row.btn:SetScript("OnClick", function()
        local u = row.u
        local before = db.lv[u.key]
        if buy(u, IsShiftKeyDown()) > 0 then
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            -- New material (or the very first drill): announce it
            if u.material then
                local mat = materialFor(db.lv[u.key])
                if mat ~= materialFor(before) or (u.key == "drill" and before == 0) then
                    scene:Banner(mat.name .. " " .. u.material .. "!", unpack(mat.color))
                    scene:Celebrate(mat.color)
                end
            end
        end
        refresh()
    end)
end

StaticPopupDialogs["STONEDEEP_RESURFACE"] = {
    text = "Resurface and gain %s Core Shards?\n\nYour ore, depth and upgrades will reset.",
    button1 = YES, button2 = NO,
    OnAccept = function() resurface(); refresh() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
StaticPopupDialogs["STONEDEEP_WIPE"] = {
    text = "Erase ALL Stonedeep progress, including Core Shards?",
    button1 = YES, button2 = NO,
    OnAccept = function()
        StonedeepDB = nil
        ReloadUI()
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
resurfaceBtn:SetScript("OnClick", function()
    StaticPopup_Show("STONEDEEP_RESURFACE", shardGain())
end)

local lastLayer
onBreak = function(reward, kind)
    if f:IsShown() then
        scene:Break()                -- burst in the old block's colors...
        shownSerial = blockSerial
        scene:SetLook(sceneLook())   -- ...then show the new block
        local layer = layerFor(db.depth)
        if lastLayer and layer ~= lastLayer then
            scene:Banner("New layer: " .. layer.vein, unpack(ORES[layer.ore].color))
            scene:Celebrate(ORES[layer.ore].color)
        end
        lastLayer = layer
    end
    if kind == "ooze" then popText("+" .. fmt(reward), 0.55, 1, 0.45)
    elseif kind == "rare" then popText("+" .. fmt(reward), 1, 0.55, 0)
    elseif kind == "gem" then popText("+" .. fmt(reward), 0, 1, 0.8)
    else popText("+" .. fmt(reward), 1, 0.82, 0) end
end

-- Animation + UI refresh (only runs while the window is visible)
local uiAcc = 0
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
    uiAcc = uiAcc + dt
    if uiAcc >= 0.1 then uiAcc = 0; refresh() end
end)
f:SetScript("OnShow", refresh)

--------------------------------------------------------------------
-- Game loop (always runs, even with the window closed)
--------------------------------------------------------------------
local ticker = CreateFrame("Frame")
local saveAcc = 0
ticker:SetScript("OnUpdate", function(_, dt)
    if not db then return end
    updateTravel(dt)
    local dps = drillDPS()
    if dps > 0 then dealDamage(dps * travelMult() * dt) end
    saveAcc = saveAcc + dt
    if saveAcc > 30 then saveAcc = 0; db.lastSeen = time() end
end)

--------------------------------------------------------------------
-- Auto-open while flying, auto-hide in combat
--------------------------------------------------------------------
local suppressHide, autoOpened, userClosedFlight, hiddenForCombat = false, false, false, false

local function hideQuietly()
    suppressHide = true
    f:Hide()
    suppressHide = false
end

f:SetScript("OnHide", function()
    if not suppressHide and isAirborne() then userClosedFlight = true end
    autoOpened = false
end)

C_Timer.NewTicker(1, function()
    if not db or not db.autoFly or InCombatLockdown() then return end
    if isAirborne() then
        if not f:IsShown() and not userClosedFlight then
            f:Show()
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

local function say(msg) print("|cff33ff99Stonedeep|r: " .. msg) end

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
    elseif msg == "wipe" then
        StaticPopup_Show("STONEDEEP_WIPE")
    elseif msg == "help" then
        say("/dig - toggle window, /dig auto - auto-open on flight paths, /dig combat - hide in combat, /dig minimap - show/hide minimap button, /dig wipe - erase all progress")
    else
        Stonedeep_Toggle()
    end
end

local DEFAULTS = {
    ore = 0, totalOre = 0, depth = 1, best = 1, runBest = 1,
    shards = 0, resurfaces = 0,
    autoFly = true, hideInCombat = true,
}

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        StonedeepDB = StonedeepDB or {}
        db = StonedeepDB
        for k, v in pairs(DEFAULTS) do if db[k] == nil then db[k] = v end end
        db.lv = db.lv or {}
        for _, u in ipairs(UPGRADES) do db.lv[u.key] = db.lv[u.key] or 0 end
        -- New save, or a block from an older version (e.g. a "geode"): roll a fresh block at the same depth.
        if not db.maxHP or db.blockVersion ~= BLOCK_VERSION then newBlock() end
        db.minimap = db.minimap or {}
        db.minimap.angle = db.minimap.angle or 220
        updateMinimapButton()
        if db.pos then
            f:ClearAllPoints()
            f:SetPoint(db.pos[1], UIParent, db.pos[2], db.pos[3], db.pos[4])
        end

    elseif event == "PLAYER_LOGIN" then
        -- Offline progress: drills earn ore at reduced efficiency (no depth gained).
        if db.lastSeen then
            local away = min(time() - db.lastSeen, T.offlineCap)
            local dps = drillDPS()
            if away > 60 and dps > 0 then
                local blocks = dps * away * T.offlineEff / db.maxHP
                local earned = blocks * blockReward(db.depth, "normal")
                addOre(earned)
                say(("your drills mined |cffffd100%s|r ore while you were away. /dig to play."):format(fmt(earned)))
            end
        end
        db.lastSeen = time()

    elseif event == "PLAYER_LOGOUT" then
        db.lastSeen = time()

    elseif event == "PLAYER_REGEN_DISABLED" then
        if db.hideInCombat and f:IsShown() then
            hiddenForCombat = true
            hideQuietly()
        end

    elseif event == "PLAYER_REGEN_ENABLED" then
        if hiddenForCombat then
            hiddenForCombat = false
            f:Show()
        end
    end
end)
