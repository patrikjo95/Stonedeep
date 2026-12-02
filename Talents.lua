-- Talents.lua: the class talent trees (data) and the talent window.
-- Loaded after Stonedeep.lua, which shares its state through ns (ns.getDB, ns.T, ...).
-- Stonedeep.lua reads talent ranks by key (db.talents[key]) through tr(), which ignores the
-- talents of classes other than the active one (db.class); this file decides what can be learned.

local ADDON, ns = ...
local floor = math.floor
local T = ns.T
local CLASSES, CLASS_BY_KEY = ns.CLASSES, ns.CLASS_BY_KEY

--------------------------------------------------------------------
-- Data. One tree per class; tier t unlocks after T.tierStep*(t-1) points in that class.
-- Icon paths are game icons; a missing one falls back to the class icon.
--------------------------------------------------------------------
local TALENTS = {
    -- class, tier, col (1 = left, 2 = right, 1.5 = centered), key, name, ranks, icon
    { "warrior", 1, 1, "heavySwing",      "Improved Slam",       3, "Ability_Warrior_DecisiveStrike" },
    { "warrior", 1, 2, "journeymanSmith", "Blacksmithing",       2, "Trade_BlackSmithing" },
    { "warrior", 2, 1, "rhythm",          "Flurry",              2, "Ability_GhostWolf" },
    { "warrior", 2, 2, "execute",         "Execute",             2, "INV_Sword_48" },
    { "warrior", 3, 1, "sweeping",        "Sweeping Strikes",    2, "Ability_Rogue_SliceDice" },
    { "warrior", 3, 2, "masterSmith",     "Master Smith",        1, "INV_Hammer_20" },
    { "warrior", 4, 1.5, "seismicSlam",   "Thunder Clap",        1, "Spell_Nature_ThunderClap" },
    { "warrior", 5, 1.5, "recklessness",  "Recklessness",        1, "Ability_CriticalStrike" },

    { "rogue", 1, 1, "keenEdge",     "Malice",               3, "Ability_Rogue_Eviscerate" },
    { "rogue", 1, 2, "richVeins",    "Pick Pocket",          2, "INV_Misc_Bag_11" },
    { "rogue", 2, 1, "shatter",      "Lethality",            2, "Ability_SearingArrow" },
    { "rogue", 2, 2, "findMinerals", "Find Treasure",        2, "Racial_Dwarf_FindTreasure" },
    { "rogue", 3, 1, "overpower",    "Sword Specialization", 2, "INV_Sword_27" },
    { "rogue", 3, 2, "deepPockets",  "Deep Pockets",         1, "INV_Misc_Bag_10" },
    { "rogue", 4, 1.5, "satchel",    "Jeweler's Satchel",    1, "INV_Misc_Bag_17" },
    { "rogue", 5, 1.5, "coldBlood",  "Cold Blood",           1, "Spell_Ice_Lament" },

    { "hunter", 1, 1, "huntersMark",  "Hunter's Mark",  3, "Ability_Hunter_SniperShot" },
    { "hunter", 1, 2, "trophyHunter", "Trophy Hunter",  2, "INV_Misc_Head_Dragon_01" },
    { "hunter", 2, 1, "sunder",       "Serpent Sting",  2, "Ability_Hunter_Quickshot" },
    { "hunter", 2, 2, "siegeEngine",  "Call Pet",       2, "Ability_Hunter_BeastCall" },
    { "hunter", 3, 1, "deepWounds",   "Viper Sting",    2, "Ability_Hunter_AimedShot" },
    { "hunter", 3, 2, "bounty",       "Skinning",       1, "INV_Misc_Pelt_Wolf_01" },
    { "hunter", 4, 1.5, "trophyRoom", "Trophy Room",    1, "INV_Misc_Head_Orc_01" },
    { "hunter", 5, 1.5, "oldFoes",    "Bestial Wrath",  1, "Ability_Druid_FerociousBite" },

    { "mage", 1, 1, "firePower",      "Fire Power",         3, "Spell_Fire_Immolation" },
    { "mage", 1, 2, "impact",         "Impact",             2, "Spell_Fire_MeteorStorm" },
    { "mage", 2, 1, "ignite",         "Ignite",             2, "Spell_Fire_Incinerate" },
    { "mage", 2, 2, "blastWave",      "Blast Wave",         2, "Spell_Holy_Excorcism_02" },
    { "mage", 3, 1, "arcanePower",    "Arcane Power",       2, "Spell_Nature_Lightning" },
    { "mage", 3, 2, "masterElements", "Master of Elements", 1, "Spell_Fire_MasterOfElements" },
    { "mage", 4, 1.5, "combustion",   "Combustion",         1, "Spell_Fire_SealOfFire" },
    { "mage", 5, 1.5, "pyroblast",    "Pyroblast",          1, "Spell_Fire_Fireball02" },

    { "shaman", 1, 1, "overclock",       "Strength of Earth Totem", 3, "Spell_Nature_EarthBindTotem" },
    { "shaman", 1, 2, "cheapParts",      "Ancestral Knowledge",     2, "Spell_Shadow_GrimWard" },
    { "shaman", 2, 1, "reinforcedBit",   "Earth Shock",             2, "Spell_Nature_EarthShock" },
    { "shaman", 2, 2, "autoHammer",      "Elemental Fury",          2, "Spell_Fire_Volcano" },
    { "shaman", 3, 1.5, "overdrive",     "Windfury Totem",          2, "Spell_Nature_Windfury" },
    { "shaman", 4, 1.5, "arcaniteGears", "Elemental Mastery",       2, "Spell_Nature_WispHeal" },
    { "shaman", 5, 1.5, "foreman",       "Totemic Mastery",         1, "Spell_Nature_NullWard" },

    { "druid", 1, 1, "wanderlust",      "Feline Swiftness",      3, "Spell_Nature_SpiritWolf" },
    { "druid", 1, 2, "pathfinder",      "Nature's Grace",        2, "Spell_Nature_NaturesBlessing" },
    { "druid", 2, 1, "flightMaster",    "Flight Master's Favor", 2, "Ability_Mount_Gryphon_01" },
    { "druid", 2, 2, "riding",          "Travel Form",           2, "Ability_Druid_TravelForm" },
    { "druid", 3, 1, "bedroll",         "Hibernate",             2, "Spell_Nature_Sleep" },
    { "druid", 3, 2, "longHaul",        "Long Haul",             1, "INV_Misc_PocketWatch_01" },
    { "druid", 4, 1.5, "travelJournal", "Dreamwalker's Journal", 1, "INV_Misc_Book_08" },
    { "druid", 5, 1.5, "cartographer",  "Cartographer",          1, "INV_Misc_Spyglass_03" },
}
-- Unpack the rows into named fields, and tell Stonedeep.lua which class owns each key.
for i, row in ipairs(TALENTS) do
    TALENTS[i] = { class = row[1], tier = row[2], col = row[3], key = row[4], name = row[5], ranks = row[6], icon = row[7] }
    ns.CLASS_OF[row[4]] = row[1]
end
-- Mining profession: always active whatever the class, no tier requirements.
local PROFESSION = {
    { key = "prospect",  name = "Prospect",    ranks = 2, icon = "INV_Ore_TrueSilver_01", profession = true },
    { key = "thickOoze", name = "Thick Ooze",  ranks = 1, icon = "INV_Potion_12",         profession = true },
    { key = "smelting",  name = "Smelting",    ranks = 2, icon = "Spell_Fire_FlameBlades", profession = true },
    { key = "geologist", name = "Geologist",   ranks = 1, icon = "INV_Misc_Book_09",      profession = true },
}
local LORE = { key = "lore", name = "Stonedeep Lore", icon = "INV_Misc_Book_11" }
local TROPHY_ICON = "Interface\\Icons\\INV_Misc_Head_Dragon_01" -- Guardian Trophy (a classic-era icon)
local MINING_TINT = { 0.85, 0.65, 0.35 }
local LORE_TINT = { 0.75, 0.55, 1.0 }

-- What a talent does at a given rank (r >= 1).
local pct = function(x) return floor(x * 100 + 0.5) end
local DESC = {
    heavySwing      = function(r) return ("+%d%% click damage."):format(20 * r) end,
    journeymanSmith = function(r) return ("Pick upgrades cost %d%% less."):format(10 * r) end,
    rhythm          = function(r) return ("Clicks less than %.1f s apart build up to %d Flurry stacks, each +%.1f%% click damage (max +%d%%).")
                          :format(T.rhythmWindow, T.rhythmMax, 2.5 * r, pct(0.025 * r * T.rhythmMax)) end,
    execute         = function(r) return ("+%d%% damage to Guardians below %d%% HP."):format(40 * r, pct(T.executeAt)) end,
    sweeping        = function(r) return ("When a click breaks a block, the damage left over hits the next block %d%% harder."):format(pct(T.sweepingCarry) * r) end,
    masterSmith     = function(r) return ("Every 10 pick levels multiply its damage by x%.2f instead of x2."):format(2 + 0.15 * r) end,
    seismicSlam     = function() return ("Every %dth click is a Thunder Clap: x%d damage, and Guardians stop healing for %.2g s.")
                          :format(T.slamEvery, T.slamMult, T.slamPause) end,
    recklessness    = function() return ("Every %d s, your next click starts Recklessness: for %d s every click is a critical hit.")
                          :format(T.recklessEvery, T.recklessTime) end,

    keenEdge        = function(r) return ("+%d%% crit chance, and the crit cap is %d%%."):format(3 * r, 55 + 3 * r) end,
    richVeins       = function(r) return ("+%d%% ore from blocks."):format(30 * r) end,
    shatter         = function(r) return ("Crits deal x%.2f damage instead of x%d."):format(T.critMult + 0.75 * r, T.critMult) end,
    findMinerals    = function(r) return ("Gem Pocket chance %d%% (normally %d%%)."):format(pct(T.gemChance) + 2 * r, pct(T.gemChance)) end,
    overpower       = function(r) return ("Crits have a %d%% chance to strike twice."):format(20 * r) end,
    deepPockets     = function(r) return ("Gem Pockets give x%d ore (normally x%d)."):format(T.gemOre + 25 * r, T.gemOre) end,
    satchel         = function() return ("Every different gem you've ever found gives +%d%% ore. Found %d of %d (+%d%%).")
                          :format(pct(T.satchelBonus), ns.gemsFoundCount(), #ns.GEM_ORDER,
                              pct(T.satchelBonus * ns.gemsFoundCount())) end,
    coldBlood       = function() return ("Every %dth crit deals x%d its damage and turns up a Gem Pocket's worth of ore (%d blocks). During a Guardian fight the ore counts against its rubble limit.")
                          :format(T.coldBloodEvery, T.coldBloodMult, T.gemOre) end,

    huntersMark     = function(r) return ("+%d%% damage against Guardians."):format(25 * r) end,
    trophyHunter    = function(r) return ("+%d%% XP and kill ore from Guardians."):format(40 * r) end,
    sunder          = function(r) return ("Guardians heal %d%% less."):format(20 * r) end,
    siegeEngine     = function(r) return ("Drills deal +%d%% damage to Guardians."):format(50 * r) end,
    deepWounds      = function(r) return ("Your crits cut Guardian healing by %d%% for %d s."):format(15 * r, T.deepWoundsTime) end,
    bounty          = function(r) return ("Guardians drop %d blocks' worth of ore (normally %d)."):format(T.gOreBlocks + 50 * r, T.gOreBlocks) end,
    trophyRoom      = function(r) return ("+%d%% damage and ore for each different Guardian you've slain (now +%d%%).")
                          :format(5 * r, 5 * r * ns.slainCount()) end,
    oldFoes         = function() return ("Beaten Guardians pay +%d%% Tribute ore, and every Guardian encounter lasts %d s longer.")
                          :format(pct(T.oldFoesOre), T.oldFoesTime) end,

    firePower       = function(r) return ("Blasts (Dynamite, Explosive Sheep) deal +%d%% damage."):format(pct(T.firePower) * r) end,
    impact          = function(r) return ("+%d%% Dynamite chance (once you have Dynamite)."):format(pct(T.impact) * r) end,
    ignite          = function(r) return ("Blasts set the rock alight: a further %d%% of the blast burns over %d s. Burns hit Guardians but never carry over.")
                          :format(pct(T.igniteFrac) * r, T.igniteTime) end,
    blastWave       = function(r) return ("Explosive Sheep come %d%% sooner."):format(pct(T.blastWave) * r) end,
    arcanePower     = function(r) return ("+%d%% click and drill damage."):format(pct(T.arcanePower) * r) end,
    masterElements  = function(r) return ("Blasts deal +%d%% damage to Ooze Covered and rare veins."):format(pct(T.masterElements) * r) end,
    combustion      = function() return "Blasts always crit." end,
    pyroblast       = function() return ("Every %dth blast is a Pyroblast: x%d damage, and it can break up to %d more blocks.")
                          :format(T.pyroEvery, T.pyroMult, T.pyroBlocks) end,

    overclock       = function(r) return ("+%d%% drill speed."):format(20 * r) end,
    cheapParts      = function(r) return ("Drill upgrades cost %d%% less."):format(10 * r) end,
    reinforcedBit   = function(r) return ("Drills deal +%d%% damage to Ooze Covered and rare veins."):format(40 * r) end,
    autoHammer      = function(r) return ("Drills crit at %d%% of your click crit chance, with your crit damage."):format(50 * r) end,
    overdrive       = function(r) return ("+%d%% drill speed."):format(25 * r) end,
    arcaniteGears   = function(r) return ("Every 10 drill levels multiply its speed by x%.2f instead of x2."):format(2 + 0.08 * r) end,
    foreman         = function() return ("A foreman buys the cheapest upgrade (not gadgets) you can afford every %d s (toggle below). Drills +%d%%.")
                          :format(T.foremanEvery, pct(T.foremanBonus)) end,

    wanderlust      = function(r) return ("The bonus part of every travel speed is %d%% bigger."):format(20 * r) end,
    pathfinder      = function(r) return ("+%d%% XP while you travel faster than standing."):format(15 * r) end,
    flightMaster    = function(r) return ("Flight path bonus +%.2f."):format(0.40 * r) end,
    riding          = function(r) return ("Mounted and Epic mount bonus +%.2f."):format(0.25 * r) end,
    bedroll         = function(r) return ("Offline drills work at %d%% (normally %d%%)."):format(pct(T.offlineEff) + 15 * r, pct(T.offlineEff)) end,
    longHaul        = function(r) return ("Offline progress for up to %d h (normally %d h)."):format(T.offlineCap / 3600 + 6 * r, T.offlineCap / 3600) end,
    travelJournal   = function(r) return ("Offline drilling also earns %d%% XP, as if you'd broken the blocks. Nothing during a Guardian fight.")
                          :format(50 * r) end,
    cartographer    = function() return ("The first time you enter each zone during a run, you find a Survey Cache: %d blocks of ore and %d blocks of XP. During a Guardian fight, the ore counts against its rubble limit.")
                          :format(T.cartoOre, T.cartoXP) end,

    prospect        = function(r) return ("Rare vein chance %d%% (normally %d%%)."):format(pct(T.rareChance) + 3 * r, pct(T.rareChance)) end,
    thickOoze       = function(r) return ("Ooze Covered veins give x%d ore (normally x%d)."):format(T.oozeOre + 10 * r, T.oozeOre) end,
    smelting        = function(r) return ("Prospector's Eye costs %d%% less."):format(10 * r) end,
    geologist       = function(r) return ("+%d%% XP from blocks (not Guardians)."):format(20 * r) end,

    lore            = function(r) return ("+%d%% damage and ore."):format(pct(T.loreBonus) * r) end,
}

--------------------------------------------------------------------
-- Rules
--------------------------------------------------------------------
local function rank(key) return ns.getDB().talents[key] or 0 end
local function activeClass() return CLASS_BY_KEY[ns.getDB().class] or CLASSES[1] end

local function spentIn(class)
    local n = 0
    for _, t in ipairs(TALENTS) do if t.class == class then n = n + rank(t.key) end end
    return n
end
local function spentTotal() -- every class and the profession, but not Lore
    local n = 0
    for _, t in ipairs(TALENTS) do n = n + rank(t.key) end
    for _, t in ipairs(PROFESSION) do n = n + rank(t.key) end
    return n
end
local function tierReq(tier) return T.tierStep * (tier - 1) end
local function unlocked(t)
    if t == LORE then return spentTotal() >= T.loreReq end
    if t.profession then return true end
    return spentIn(t.class) >= tierReq(t.tier)
end
-- Class talents can only be learned in the active class.
local function inactive(t) return t.class ~= nil and t.class ~= ns.getDB().class end
local function canLearn(t)
    local db = ns.getDB()
    if not db or db.tp <= 0 or not unlocked(t) or inactive(t) then return false end
    return t == LORE or rank(t.key) < t.ranks
end

-- Icons: use the game icon if the client has it, otherwise the fallback.
local function iconPath(name, fallback)
    local path = "Interface\\Icons\\" .. name
    if GetFileIDFromPath and fallback then
        local id = GetFileIDFromPath(path)
        if not ns.usable(id) then return "Interface\\Icons\\" .. fallback end
    end
    return path
end

local function tintOf(t)
    if t == LORE then return LORE_TINT end
    if t.profession then return MINING_TINT end
    return ns.classColor(CLASS_BY_KEY[t.class])
end

--------------------------------------------------------------------
-- Window
--------------------------------------------------------------------
local W = CreateFrame("Frame", "StonedeepTalentFrame", UIParent, "BasicFrameTemplateWithInset")
W:SetSize(330, ns.mainFrame:GetHeight()) -- same height as the main window
-- Opens to the LEFT of the main window: players tend to keep Stonedeep on the
-- right side of the screen, next to the minimap. (Clamped, so it stays on screen.)
W:SetPoint("TOPRIGHT", ns.mainFrame, "TOPLEFT", -4, 0)
W:SetFrameStrata("MEDIUM")
W:SetClampedToScreen(true)
W:EnableMouse(true)
W:Hide()
tinsert(UISpecialFrames, "StonedeepTalentFrame")

local selected = CLASSES[1] -- the class tree being viewed
local refreshWindow -- defined below

local wTitle = W:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
wTitle:SetPoint("TOP", 0, -5)
wTitle:SetText("Talents")
local unspentText = W:CreateFontString(nil, "OVERLAY", "GameFontNormal")
unspentText:SetPoint("TOPLEFT", 20, -32)
local earnedText = W:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
earnedText:SetPoint("TOPRIGHT", -20, -34)

-- Flat class-coloured background. It sits in its own child frame so it draws above the
-- template's Inset (which would cover a texture on W itself); the other children are lifted
-- above it at the end of this file.
local tintFrame = CreateFrame("Frame", nil, W)
tintFrame:SetPoint("TOPLEFT", 8, -26)
tintFrame:SetPoint("BOTTOMRIGHT", -8, 8)
tintFrame:SetFrameLevel(W:GetFrameLevel() + 2)
local bg = tintFrame:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()

-- Active class badge: icon, name, and a button to switch to the class being viewed.
-- (In its own frame so the icon draws above the tint and the Inset.)
local badge = CreateFrame("Frame", nil, W)
badge:SetSize(160, 22)
badge:SetPoint("TOPLEFT", 16, -50)
local activeIcon = badge:CreateTexture(nil, "OVERLAY")
activeIcon:SetSize(18, 18)
activeIcon:SetPoint("LEFT", 4, 0)
local activeText = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
activeText:SetPoint("LEFT", activeIcon, "RIGHT", 6, 0)
local switchBtn = CreateFrame("Button", nil, W, "UIPanelButtonTemplate")
switchBtn:SetSize(124, 22)
switchBtn:SetPoint("TOPRIGHT", -16, -50)
switchBtn:SetNormalFontObject("GameFontNormalSmall")
switchBtn:SetHighlightFontObject("GameFontHighlightSmall")
switchBtn:SetDisabledFontObject("GameFontDisableSmall")
switchBtn:SetMotionScriptsWhileDisabled(true)
switchBtn:SetScript("OnClick", function()
    local db = ns.getDB()
    if not db or not ns.canRespec() or selected.key == db.class then return end
    db.class = selected.key
    ns.sound("IG_CHARACTER_INFO_TAB", "IG_MAINMENU_OPTION_CHECKBOX_ON")
    ns.say(("you now dig as a |cff%02x%02x%02x%s|r."):format(floor(ns.classColor(selected)[1] * 255),
        floor(ns.classColor(selected)[2] * 255), floor(ns.classColor(selected)[3] * 255), selected.name))
    refreshWindow()
    ns.OnTalentsChanged()
end)
switchBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Switch class")
    GameTooltip:AddLine("Only your active class's talents work. The others keep their ranks. Switching is free.", 1, 1, 1, true)
    GameTooltip:AddLine(("Switch at the surface (depth %d or less)"):format(T.respecMaxDepth),
        ns.canRespec() and 0.6 or 1, ns.canRespec() and 0.6 or 0.2, ns.canRespec() and 0.6 or 0.2, true)
    GameTooltip:Show()
end)
switchBtn:SetScript("OnLeave", GameTooltip_Hide)

-- A talent icon button: icon, 1 px border in the class tint, rank text, a sparkle on learning.
local function makeIconButton(size)
    local b = CreateFrame("Button", nil, W)
    b:SetSize(size, size)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.rank = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.rank:SetPoint("BOTTOMRIGHT", 4, -4)
    b.rank:SetShadowOffset(1, -1)
    -- dark plate behind the rank, like the game's talent frame
    b.plate = b:CreateTexture(nil, "OVERLAY", nil, -1)
    b.plate:SetColorTexture(0, 0, 0, 0.85)
    b.plate:SetPoint("TOPLEFT", b.rank, "TOPLEFT", -2, 1)
    b.plate:SetPoint("BOTTOMRIGHT", b.rank, "BOTTOMRIGHT", 1, -1)
    b.spark = b:CreateTexture(nil, "OVERLAY")
    b.spark:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\media\\spark")
    b.spark:SetBlendMode("ADD")
    b.spark:SetSize(size * 1.6, size * 1.6)
    b.spark:SetPoint("CENTER")
    b.spark:SetAlpha(0)
    local ag = b.spark:CreateAnimationGroup()
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0)
    a:SetDuration(0.5)
    ag:SetScript("OnFinished", function() b.spark:SetAlpha(0) end)
    b.sparkAnim = ag
    return b
end

local function showTooltip(b)
    local t = b.talent
    local r = rank(t.key)
    local tint = tintOf(t)
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:AddLine(t.name, tint[1], tint[2], tint[3])
    if t == LORE then
        GameTooltip:AddLine(("Rank %d (no limit)"):format(r), 1, 1, 1)
    else
        GameTooltip:AddLine(("Rank %d/%d"):format(r, t.ranks), 1, 1, 1)
    end
    if t.profession then GameTooltip:AddLine("Mining profession: works for every class.", 0.85, 0.65, 0.35, true) end
    if r > 0 then GameTooltip:AddLine(DESC[t.key](r), 1, 0.82, 0, true) end
    if t == LORE or r < t.ranks then
        if r > 0 then GameTooltip:AddLine(" ") end
        GameTooltip:AddLine(r > 0 and "Next rank:" or "Rank 1:", 1, 1, 1)
        GameTooltip:AddLine(DESC[t.key](r + 1), 0.2, 1, 0.2, true)
    end
    if inactive(t) then
        GameTooltip:AddLine(("Inactive - %s is not your active class. Switch class at the surface to use and learn these.")
            :format(CLASS_BY_KEY[t.class].name), 1, 0.2, 0.2, true)
    elseif not unlocked(t) then
        if t == LORE then
            GameTooltip:AddLine(("Requires %d points spent in talents (%d so far)"):format(T.loreReq, spentTotal()), 1, 0.2, 0.2, true)
        else
            GameTooltip:AddLine(("Requires %d points in %s"):format(tierReq(t.tier), CLASS_BY_KEY[t.class].name), 1, 0.2, 0.2, true)
        end
    elseif canLearn(t) then
        GameTooltip:AddLine("Click to learn.", 0.6, 0.6, 0.6)
    elseif t == LORE or r < t.ranks then
        GameTooltip:AddLine("No talent points to spend.", 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

local function onTalentClick(b)
    local t = b.talent
    if not canLearn(t) then return end
    local db = ns.getDB()
    db.tp = db.tp - 1
    db.talents[t.key] = rank(t.key) + 1
    ns.sound("IG_ABILITY_ICON_DROP", "IG_MAINMENU_OPTION_CHECKBOX_ON")
    b.spark:SetAlpha(1)
    b.sparkAnim:Stop()
    b.sparkAnim:Play()
    refreshWindow()
    ns.OnTalentsChanged()
    if GameTooltip:IsOwned(b) then showTooltip(b) end
end

local function wire(b)
    b:SetScript("OnClick", onTalentClick)
    b:SetScript("OnEnter", showTooltip)
    b:SetScript("OnLeave", GameTooltip_Hide)
end

-- Lore strip under the class badge
local loreStrip = CreateFrame("Frame", nil, W)
loreStrip:SetSize(300, 34)
loreStrip:SetPoint("TOP", 0, -78)
local loreBg = loreStrip:CreateTexture(nil, "BACKGROUND")
loreBg:SetAllPoints()
loreBg:SetColorTexture(0, 0, 0, 0.35)
local loreBtn = makeIconButton(28)
loreBtn:SetPoint("LEFT", loreStrip, "LEFT", 4, 0)
loreBtn:SetFrameLevel(loreStrip:GetFrameLevel() + 1)
loreBtn.talent = LORE
loreBtn.icon:SetTexture(iconPath(LORE.icon, "Trade_Mining"))
loreBtn.border:SetColorTexture(LORE_TINT[1], LORE_TINT[2], LORE_TINT[3])
wire(loreBtn)
local loreText = loreStrip:CreateFontString(nil, "OVERLAY", "GameFontNormal")
loreText:SetPoint("LEFT", loreBtn, "RIGHT", 8, 0)

-- Mining profession strip under the Lore strip: always active.
local profStrip = CreateFrame("Frame", nil, W)
profStrip:SetSize(300, 34)
profStrip:SetPoint("TOP", 0, -116)
local profBg = profStrip:CreateTexture(nil, "BACKGROUND")
profBg:SetAllPoints()
profBg:SetColorTexture(0, 0, 0, 0.35)
local profLabel = profStrip:CreateFontString(nil, "OVERLAY", "GameFontNormal")
profLabel:SetPoint("LEFT", 10, 0)
profLabel:SetText("Mining")
local profButtons = {}
for i, t in ipairs(PROFESSION) do
    local b = makeIconButton(28)
    b:SetPoint("LEFT", profStrip, "LEFT", 96 + (i - 1) * 50, 0)
    b:SetFrameLevel(profStrip:GetFrameLevel() + 1)
    b.talent = t
    b.icon:SetTexture(iconPath(t.icon, "Trade_Mining"))
    b.border:SetColorTexture(MINING_TINT[1], MINING_TINT[2], MINING_TINT[3])
    wire(b)
    profButtons[i] = b
end

local inactiveText = W:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
inactiveText:SetPoint("TOP", 0, -156)
inactiveText:SetTextColor(1, 0.35, 0.3)
inactiveText:SetText("Inactive - switch class at the surface to use these")

-- Class grid: 5 tier rows, 58 px apart. Columns at x = 95 / 235, centred talents at 165.
local GRID_TOP, ROW_GAP = -172, 58
local COL_X = { [1] = 95, [2] = 235, [1.5] = 165 }
for tier = 1, 5 do
    local l = W:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    l:SetPoint("CENTER", W, "TOPLEFT", 26, GRID_TOP - (tier - 1) * ROW_GAP - 20)
    l:SetText(tostring(tierReq(tier)))
end

local buttons = {}
for _, t in ipairs(TALENTS) do
    local b = makeIconButton(40)
    b:SetPoint("TOP", W, "TOPLEFT", COL_X[t.col], GRID_TOP - (t.tier - 1) * ROW_GAP)
    b.talent = t
    local c = CLASS_BY_KEY[t.class]
    b.icon:SetTexture(iconPath(t.icon, c.icon))
    b.border:SetColorTexture(unpack(ns.classColor(c)))
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetPoint("TOP", b, "BOTTOM", 0, -2)
    b.label:SetWidth(130)
    b.label:SetWordWrap(false)
    b.label:SetText(t.name)
    wire(b)
    buttons[#buttons + 1] = b
end

-- Jeweler's Satchel: every gem in the game, found ones in colour (Rogue tab, once learned).
local gemStrip = CreateFrame("Frame", nil, W)
gemStrip:SetSize(#ns.GEM_ORDER * 18, 16)
gemStrip:SetPoint("BOTTOM", 0, 66)
local gemIcons = {}
for i, id in ipairs(ns.GEM_ORDER) do
    local g = CreateFrame("Frame", nil, gemStrip)
    g:SetSize(16, 16)
    g:SetPoint("LEFT", (i - 1) * 18, 0)
    g.tex = g:CreateTexture(nil, "ARTWORK")
    g.tex:SetAllPoints()
    g:EnableMouse(true)
    g:SetScript("OnEnter", function(self)
        local db = ns.getDB()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.GEMS[id].name, unpack(ns.GEMS[id].color))
        GameTooltip:AddLine(db.gemsFound[id] and "Found" or "Not found yet - look in Gem Pockets", 1, 1, 1)
        GameTooltip:Show()
    end)
    g:SetScript("OnLeave", GameTooltip_Hide)
    g.id = id
    gemIcons[i] = g
end
gemStrip:Hide()

--------------------------------------------------------------------
-- Unlearning. Normal: one class at a time, free, at the surface. Shift-click: everything.
-- Migrated saves get one free full reset at any depth (db.freeRespec).
--------------------------------------------------------------------
local function refund(filter)
    local db = ns.getDB()
    local n = 0
    for key, r in pairs(db.talents) do
        if filter(key) then n = n + r; db.talents[key] = nil end
    end
    db.tp = db.tp + n
    return n
end
local function doUnlearn(data)
    local db = ns.getDB()
    if not db then return end
    local n
    if data == "all" or data == "free" then
        if data == "free" then
            if not db.freeRespec then return end
            db.freeRespec = false
        elseif not ns.canRespec() then return end
        n = refund(function() return true end)
        ns.say(("all talents unlearned, %d points back to spend."):format(n))
    else
        if not ns.canRespec() or not CLASS_BY_KEY[data] then return end
        n = refund(function(key) return ns.CLASS_OF[key] == data end)
        -- Lore needs loreReq points spent: if this drops below it, Lore comes back too.
        local lore = 0
        if spentTotal() < T.loreReq then lore = refund(function(key) return key == LORE.key end) end
        if lore > 0 then
            ns.say(("%s talents and Stonedeep Lore unlearned, %d points back to spend."):format(CLASS_BY_KEY[data].name, n + lore))
        else
            ns.say(("%s talents unlearned, %d points back to spend."):format(CLASS_BY_KEY[data].name, n))
        end
    end
    refreshWindow()
    ns.OnTalentsChanged()
end
StaticPopupDialogs["STONEDEEP_RESPEC"] = {
    text = "%s",
    button1 = YES, button2 = NO,
    OnAccept = function(_, data) doUnlearn(data) end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
local unlearnBtn = CreateFrame("Button", nil, W, "UIPanelButtonTemplate")
unlearnBtn:SetSize(110, 22)
unlearnBtn:SetPoint("BOTTOMLEFT", 14, 40)
unlearnBtn:SetMotionScriptsWhileDisabled(true)
unlearnBtn:SetScript("OnClick", function()
    local db = ns.getDB()
    if db.freeRespec then
        StaticPopup_Show("STONEDEEP_RESPEC", "Use your free reset? Every talent in every class (and Mining and Lore) is unlearned and all points come back.", nil, "free")
    elseif IsShiftKeyDown() then
        StaticPopup_Show("STONEDEEP_RESPEC", "Unlearn ALL talents in every class, Mining and Lore? Every point comes back to spend again.", nil, "all")
    else
        local text = ("Unlearn all %s talents? Their points come back to spend again."):format(selected.name)
        if rank(LORE.key) > 0 and spentTotal() - spentIn(selected.key) < T.loreReq then
            text = text .. (" Stonedeep Lore drops below its %d-point requirement, so it is unlearned too."):format(T.loreReq)
        end
        StaticPopup_Show("STONEDEEP_RESPEC", text, nil, selected.key)
    end
end)
unlearnBtn:SetScript("OnEnter", function(self)
    local db = ns.getDB()
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if db.freeRespec then
        GameTooltip:AddLine("Free reset")
        GameTooltip:AddLine("Talents are now classes. Once, you may unlearn every talent at any depth, for free.", 1, 1, 1, true)
    else
        GameTooltip:AddLine("Unlearn " .. selected.name)
        GameTooltip:AddLine(("Refunds the points in the %s tree. Shift-click to unlearn everything (every class, Mining and Lore). Free, but only near the surface (depth %d or less). Right after a Resurface you always can.")
            :format(selected.name, T.respecMaxDepth), 1, 1, 1, true)
        if not ns.canRespec() then
            GameTooltip:AddLine("You're too deep right now.", 1, 0.2, 0.2)
        end
    end
    GameTooltip:Show()
end)
unlearnBtn:SetScript("OnLeave", GameTooltip_Hide)

local foremanCheck = CreateFrame("CheckButton", nil, W, "UICheckButtonTemplate")
foremanCheck:SetSize(24, 24)
foremanCheck:SetPoint("BOTTOMRIGHT", -84, 39)
local foremanLabel = W:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
foremanLabel:SetPoint("LEFT", foremanCheck, "RIGHT", 2, 0)
foremanLabel:SetText("Foreman auto-buy")
foremanCheck:SetScript("OnClick", function(self)
    ns.getDB().foreman = self:GetChecked() and true or false
end)
foremanCheck:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Totemic Mastery")
    GameTooltip:AddLine(("When on, the foreman buys the cheapest upgrade you can afford (never gadgets) every %d seconds (Shaman only)."):format(T.foremanEvery),
        1, 1, 1, true)
    GameTooltip:Show()
end)
foremanCheck:SetScript("OnLeave", GameTooltip_Hide)

-- Class tabs along the bottom, classic style: the selected one is raised and brighter.
local tabs = {}
for i, class in ipairs(CLASSES) do
    local tab = CreateFrame("Button", nil, W)
    tab:SetSize(51, 28)
    tab.bg = tab:CreateTexture(nil, "BACKGROUND")
    tab.bg:SetAllPoints()
    tab.top = tab:CreateTexture(nil, "BORDER")
    tab.top:SetPoint("TOPLEFT")
    tab.top:SetPoint("TOPRIGHT")
    tab.top:SetHeight(1)
    tab:SetHighlightTexture("Interface\\Buttons\\UI-Panel-Button-Highlight", "ADD")
    tab.name = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tab.name:SetPoint("TOP", 0, -2)
    tab.name:SetText(class.name)
    tab.icon = tab:CreateTexture(nil, "ARTWORK")
    tab.icon:SetSize(12, 12)
    tab.icon:SetPoint("BOTTOMRIGHT", tab, "BOTTOM", -1, 2)
    ns.setClassIcon(tab.icon, class)
    tab.points = tab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tab.points:SetPoint("LEFT", tab.icon, "RIGHT", 3, 0)
    tab.class = class
    tab:SetScript("OnClick", function()
        selected = class
        ns.sound("IG_CHARACTER_INFO_TAB", "IG_MAINMENU_OPTION_CHECKBOX_ON")
        refreshWindow()
    end)
    tabs[i] = tab
end

--------------------------------------------------------------------
-- Refresh
--------------------------------------------------------------------
local RANK_GREY, RANK_GREEN, RANK_GOLD = "|cff999999", "|cff40ff40", "|cffffd100"

local function refreshButton(b)
    local t = b.talent
    local r = rank(t.key)
    -- Inactive trees are greyed out; learned ranks still show what you have there.
    -- Like the game: gold border = maxed, green = learned or learnable now, grey = not taken.
    -- Talents with no ranks are desaturated unless you can learn them now, so what you've
    -- specced into stands out.
    local maxed = t ~= LORE and r >= t.ranks
    local learnable = canLearn(t)
    local v = inactive(t) and 0.5 or ((r > 0 or learnable) and 1 or 0.5)
    b.icon:SetDesaturated(r == 0 and not learnable)
    b.icon:SetVertexColor(v, v, v)
    if maxed then b.border:SetColorTexture(1, 0.82, 0)
    elseif r > 0 or learnable then b.border:SetColorTexture(0.25, 0.9, 0.25)
    else b.border:SetColorTexture(0.25, 0.25, 0.25) end
    if t == LORE then
        b.rank:SetText((r > 0 and RANK_GREEN or RANK_GREY) .. r .. "|r")
    else
        local color = (r >= t.ranks and RANK_GOLD) or (r > 0 and RANK_GREEN) or RANK_GREY
        b.rank:SetText(("%s%d/%d|r"):format(color, r, t.ranks))
    end
end

local function hex(c) return ("|cff%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end

refreshWindow = function()
    local db = ns.getDB()
    if not db or not W:IsShown() then return end
    -- "Unspent 1   Banked 1   Trophies 3/4": banked points and Trophies are paid on Resurface.
    unspentText:SetText(("Unspent %s%d|r   Banked |cffffd100%d|r   |T%s:14:14|t Trophies %d/%d%s"):format(
        db.tp > 0 and "|cff40ff40" or "|cffffffff", db.tp, db.tpPending or 0, TROPHY_ICON,
        db.trophies or 0, T.trophyPerTP, (db.trophyPending or 0) > 0 and (" |cff999999(+%d)|r"):format(db.trophyPending) or ""))
    earnedText:SetText("")

    local active = activeClass()
    ns.setClassIcon(activeIcon, active)
    activeText:SetText(("Active: %s%s|r"):format(hex(ns.classColor(active)), active.name))
    if selected == active then
        switchBtn:SetText("Active class")
        switchBtn:Disable()
    else
        switchBtn:SetText("Switch to " .. selected.name)
        switchBtn:SetEnabled(ns.canRespec())
    end

    local lore = rank("lore")
    if unlocked(LORE) then
        loreText:SetText(("Stonedeep Lore %d  |cff40ff40(+%d%%)|r"):format(lore, floor(T.loreBonus * 100 + 0.5) * lore))
    else
        loreText:SetText(("|cff999999Stonedeep Lore - needs %d points spent (%d)|r"):format(T.loreReq, spentTotal()))
    end
    refreshButton(loreBtn)
    for _, b in ipairs(profButtons) do refreshButton(b) end

    local isActive = selected == active
    inactiveText:SetShown(not isActive)
    local tint = isActive and ns.classColor(selected) or { 0.5, 0.5, 0.5 }
    bg:SetColorTexture(tint[1], tint[2], tint[3], 0.12)
    for _, b in ipairs(buttons) do
        local show = b.talent.class == selected.key
        b:SetShown(show)
        if show then
            refreshButton(b)
            b.label:SetTextColor(isActive and 1 or 0.5, isActive and 1 or 0.5, isActive and 1 or 0.5)
        end
    end

    for _, tab in ipairs(tabs) do
        local on = tab.class == selected
        local c = ns.classColor(tab.class)
        tab.bg:SetColorTexture(c[1], c[2], c[3], on and 0.45 or 0.18)
        tab.top:SetColorTexture(c[1], c[2], c[3], on and 1 or 0.4)
        tab.points:SetText(tostring(spentIn(tab.class.key)))
        if tab.class == active then
            tab.name:SetTextColor(0.25, 1, 0.25)
        else
            tab.name:SetTextColor(on and 1 or 0.7, on and 0.82 or 0.7, on and 0 or 0.7)
        end
    end
    -- lay the tabs out: 51 px each, 2 px apart, the selected one raised 3 px
    for i, tab in ipairs(tabs) do
        tab:ClearAllPoints()
        tab:SetPoint("BOTTOMLEFT", W, "BOTTOMLEFT", 6 + (i - 1) * 53, tab.class == selected and 11 or 8)
    end

    if db.freeRespec then
        unlearnBtn:SetText("|cff40ff40Free reset|r")
        unlearnBtn:SetEnabled(spentTotal() + lore > 0)
    else
        unlearnBtn:SetText("Unlearn " .. selected.name)
        unlearnBtn:SetEnabled(ns.canRespec() and (spentIn(selected.key) > 0 or (IsShiftKeyDown() and spentTotal() + lore > 0)))
    end

    local hasForeman = rank("foreman") > 0 and db.class == "shaman"
    foremanCheck:SetShown(hasForeman)
    foremanLabel:SetShown(hasForeman)
    foremanCheck:SetChecked(db.foreman and true or false)

    local showGems = rank("satchel") > 0 and selected.key == "rogue"
    gemStrip:SetShown(showGems)
    if showGems then
        for _, g in ipairs(gemIcons) do
            g.tex:SetTexture(ns.itemIcon(g.id, ns.GEM_FALLBACK_ICON))
            local found = db.gemsFound[g.id]
            g.tex:SetDesaturated(not found)
            g.tex:SetAlpha(found and 1 or 0.35)
        end
    end
end

-- Lift everything else above the tint (keeping their order); the Inset stays below it.
for _, child in ipairs({ W:GetChildren() }) do
    if child ~= tintFrame and child ~= W.Inset then child:SetFrameLevel(child:GetFrameLevel() + 3) end
end

local acc = 0
W:SetScript("OnShow", function() refreshWindow() end)
W:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc >= 0.25 then acc = 0; refreshWindow() end
end)

-- The tree opens once a Resurface has paid out a talent point (and stays open after that).
function ns.TalentsUnlocked()
    local db = ns.getDB()
    return db ~= nil and ((db.tpTotal or 0) > 0 or (db.tp or 0) > 0)
end

function ns.ShowTalents()
    if not ns.getDB() or not ns.TalentsUnlocked() then return end
    if not W:IsShown() then selected = activeClass() end -- open on your own tree
    W:Show()
    refreshWindow()
end
function ns.HideTalents() W:Hide() end
function ns.TalentsShown() return W:IsShown() end
function ns.ToggleTalents()
    if W:IsShown() then W:Hide() else ns.ShowTalents() end
end
