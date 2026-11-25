-- Talents.lua: the talent tree (data) and the talent window.
-- Loaded after Stonedeep.lua, which shares its state through ns (ns.getDB, ns.T, ...).
-- Stonedeep.lua reads talent ranks by key (db.talents[key]); this file decides what can be learned.

local ADDON, ns = ...
local floor = math.floor
local T = ns.T

--------------------------------------------------------------------
-- Data. Tier t unlocks after 5*(t-1) points spent in that branch.
-- Icon paths are game icons; a missing one falls back to the branch icon.
--------------------------------------------------------------------
local BRANCHES = {
    { key = "mining",      name = "Mining",      icon = "Trade_Mining",              tint = { 0.85, 0.65, 0.35 } },
    { key = "engineering", name = "Engineering", icon = "Trade_Engineering",         tint = { 0.55, 0.75, 0.85 } },
    { key = "prospecting", name = "Prospecting", icon = "INV_Misc_Gem_Diamond_01",   tint = { 0.40, 0.90, 0.70 } },
    { key = "travel",      name = "Travel",      icon = "Ability_Mount_RidingHorse", tint = { 0.95, 0.85, 0.45 } },
    { key = "slaying",     name = "Slaying",     icon = "Ability_Hunter_SniperShot", tint = { 0.90, 0.35, 0.30 } },
}
local BRANCH_BY_KEY = {}
for _, b in ipairs(BRANCHES) do BRANCH_BY_KEY[b.key] = b end

local TALENTS = {
    -- branch, tier, col (1 = left, 2 = right, 1.5 = centered), key, name, ranks, icon
    { "mining", 1, 1, "heavySwing",      "Heavy Swing",          5, "Ability_Warrior_DecisiveStrike" },
    { "mining", 1, 2, "keenEdge",        "Keen Edge",            5, "Ability_CriticalStrike" },
    { "mining", 2, 1, "shatter",         "Shattering Blows",     3, "Ability_Warrior_Cleave" },
    { "mining", 2, 2, "journeymanSmith", "Journeyman Smith",     3, "Trade_BlackSmithing" },
    { "mining", 3, 1, "rhythm",          "Rhythm",               3, "Ability_Warrior_BattleShout" },
    { "mining", 3, 2, "overpower",       "Overpower",            2, "Ability_MeleeDamage" },
    { "mining", 4, 1.5, "masterSmith",   "Master Smith",         2, "INV_Hammer_20" },
    { "mining", 5, 1.5, "seismicSlam",   "Seismic Slam",         1, "Ability_WarStomp" },

    { "engineering", 1, 1, "overclock",     "Overclock",         5, "INV_Gizmo_01" },
    { "engineering", 1, 2, "cheapParts",    "Cheap Parts",       3, "INV_Misc_Gear_01" },
    { "engineering", 2, 1, "reinforcedBit", "Reinforced Bit",    3, "INV_Gizmo_02" },
    { "engineering", 2, 2, "autoHammer",    "Auto-Hammer",       2, "INV_Hammer_09" },
    { "engineering", 3, 1, "siegeEngine",   "Siege Engine",      3, "INV_Misc_Bomb_02" },
    { "engineering", 3, 2, "overdrive",     "Overdrive",         3, "Spell_Fire_SelfDestruct" },
    { "engineering", 4, 1.5, "arcaniteGears", "Arcanite Gears",  2, "INV_Misc_Gear_02" },
    { "engineering", 5, 1.5, "foreman",     "Gnomish Foreman",   1, "INV_Misc_Head_Gnome_01" },

    { "prospecting", 1, 1, "richVeins",    "Rich Veins",         5, "INV_Ore_Copper_01" },
    { "prospecting", 1, 2, "findMinerals", "Find Minerals",      3, "Spell_Nature_Earthquake" },
    { "prospecting", 2, 1, "prospect",     "Prospect",           3, "INV_Ore_TrueSilver_01" },
    { "prospecting", 2, 2, "thickOoze",    "Thick Ooze",         2, "INV_Potion_12" },
    { "prospecting", 3, 1, "smelting",     "Smelting",           3, "Spell_Fire_FlameBlades" },
    { "prospecting", 3, 2, "deepPockets",  "Deep Pockets",       2, "INV_Misc_Bag_10" },
    { "prospecting", 4, 1.5, "geologist",  "Geologist",          2, "INV_Misc_Book_09" },
    { "prospecting", 5, 1.5, "satchel",    "Jeweler's Satchel",  1, "INV_Misc_Bag_17" },

    { "travel", 1, 1, "wanderlust",    "Wanderlust",             5, "Ability_Rogue_Sprint" },
    { "travel", 1, 2, "pathfinder",    "Pathfinder",             3, "INV_Misc_Map_01" },
    { "travel", 2, 1, "flightMaster",  "Flight Master's Favor",  3, "Ability_Mount_Gryphon_01" },
    { "travel", 2, 2, "riding",        "Riding Lessons",         2, "Ability_Mount_RidingHorse" },
    { "travel", 3, 1, "bedroll",       "Bedroll",                3, "INV_Misc_Bandage_15" },
    { "travel", 3, 2, "longHaul",      "Long Haul",              2, "INV_Misc_PocketWatch_01" },
    { "travel", 4, 1.5, "travelJournal", "Travel Journal",       2, "INV_Misc_Book_08" },
    { "travel", 5, 1.5, "cartographer",  "Cartographer",         1, "INV_Misc_Spyglass_03" },

    { "slaying", 1, 1, "huntersMark",  "Hunter's Mark",          5, "Ability_Hunter_SniperShot" },
    { "slaying", 1, 2, "trophyHunter", "Trophy Hunter",          3, "INV_Misc_Head_Dragon_01" },
    { "slaying", 2, 1, "sunder",       "Sunder Armor",           3, "Ability_Warrior_Sunder" },
    { "slaying", 2, 2, "execute",      "Execute",                2, "INV_Sword_48" },
    { "slaying", 3, 1, "deepWounds",   "Deep Wounds",            3, "Ability_BackStab" },
    { "slaying", 3, 2, "bounty",       "Bounty",                 2, "INV_Misc_Coin_02" },
    { "slaying", 4, 1.5, "trophyRoom", "Trophy Room",            2, "INV_Misc_Head_Orc_01" },
    { "slaying", 5, 1.5, "oldFoes",    "Old Foes",               1, "Ability_Racial_BloodRage" },
}
-- Unpack the rows into named fields.
for i, row in ipairs(TALENTS) do
    TALENTS[i] = { branch = row[1], tier = row[2], col = row[3], key = row[4], name = row[5], ranks = row[6], icon = row[7] }
end
local LORE = { key = "lore", name = "Stonedeep Lore", icon = "INV_Misc_Book_11" }

-- What a talent does at a given rank (r >= 1).
local pct = function(x) return floor(x * 100 + 0.5) end
local DESC = {
    heavySwing      = function(r) return ("+%d%% click damage."):format(8 * r) end,
    keenEdge        = function(r) return ("+%d%% crit chance, and the crit cap is %d%%."):format(r, 55 + r) end,
    shatter         = function(r) return ("Crits deal x%.1f damage instead of x%d."):format(T.critMult + 0.5 * r, T.critMult) end,
    journeymanSmith = function(r) return ("Pick upgrades cost %d%% less."):format(5 * r) end,
    rhythm          = function(r) return ("Clicks less than %.1f s apart build up to %d Rhythm stacks, each +%d%% click damage (max +%d%%).")
                          :format(T.rhythmWindow, T.rhythmMax, r, r * T.rhythmMax) end,
    overpower       = function(r) return ("Crits have a %d%% chance to strike twice."):format(10 * r) end,
    masterSmith     = function(r) return ("Every 10 pick levels multiply its damage by x%.2f instead of x2."):format(2 + 0.05 * r) end,
    seismicSlam     = function() return ("Every %dth click is a Slam: x%d damage, and Guardians stop healing for %.2g s.")
                          :format(T.slamEvery, T.slamMult, T.slamPause) end,

    overclock       = function(r) return ("+%d%% drill speed."):format(8 * r) end,
    cheapParts      = function(r) return ("Drill upgrades cost %d%% less."):format(5 * r) end,
    reinforcedBit   = function(r) return ("Drills deal +%d%% damage to Ooze Covered and rare veins."):format(20 * r) end,
    autoHammer      = function(r) return ("Drills crit at %d%% of your click crit chance, with your crit damage."):format(50 * r) end,
    siegeEngine     = function(r) return ("Drills deal +%d%% damage to Guardians."):format(25 * r) end,
    overdrive       = function(r) return ("+%d%% drill speed."):format(10 * r) end,
    arcaniteGears   = function(r) return ("Every 10 drill levels multiply its speed by x%.2f instead of x2."):format(2 + 0.05 * r) end,
    foreman         = function() return ("A foreman buys the cheapest upgrade you can afford every %d s (toggle below). Drills +%d%%.")
                          :format(T.foremanEvery, pct(T.foremanBonus)) end,

    richVeins       = function(r) return ("+%d%% ore from blocks."):format(10 * r) end,
    findMinerals    = function(r) return ("Gem Pocket chance %d%% (normally %d%%)."):format(pct(T.gemChance) + r, pct(T.gemChance)) end,
    prospect        = function(r) return ("Rare vein chance %d%% (normally %d%%)."):format(pct(T.rareChance) + 2 * r, pct(T.rareChance)) end,
    thickOoze       = function(r) return ("Ooze Covered veins give x%d ore (normally x%d)."):format(T.oozeOre + 5 * r, T.oozeOre) end,
    smelting        = function(r) return ("Prospector's Eye costs %d%% less."):format(6 * r) end,
    deepPockets     = function(r) return ("Gem Pockets give x%d ore (normally x%d)."):format(T.gemOre + 10 * r, T.gemOre) end,
    geologist       = function(r) return ("+%d%% XP from blocks (not Guardians)."):format(10 * r) end,
    satchel         = function() return ("Every different gem you've ever found gives +%d%% ore. Found %d of %d (+%d%%).")
                          :format(pct(T.satchelBonus), ns.gemsFoundCount(), #ns.GEM_ORDER,
                              pct(T.satchelBonus * ns.gemsFoundCount())) end,

    wanderlust      = function(r) return ("The bonus part of every travel speed is %d%% bigger."):format(10 * r) end,
    pathfinder      = function(r) return ("+%d%% XP while you travel faster than standing."):format(5 * r) end,
    flightMaster    = function(r) return ("Flight path bonus +%.2f."):format(0.25 * r) end,
    riding          = function(r) return ("Mounted and Epic mount bonus +%.2f."):format(0.15 * r) end,
    bedroll         = function(r) return ("Offline drills work at %d%% (normally %d%%)."):format(pct(T.offlineEff) + 10 * r, pct(T.offlineEff)) end,
    longHaul        = function(r) return ("Offline progress for up to %d h (normally %d h)."):format(T.offlineCap / 3600 + 2 * r, T.offlineCap / 3600) end,
    travelJournal   = function(r) return ("Offline drilling also earns %d%% XP, as if you'd broken the blocks. Nothing while a Guardian blocks you.")
                          :format(25 * r) end,
    cartographer    = function() return ("The first time you enter each zone during a run, you find a Survey Cache: %d blocks of ore and %d blocks of XP. While a Guardian blocks you, the ore counts against its rubble limit.")
                          :format(T.cartoOre, T.cartoXP) end,

    huntersMark     = function(r) return ("+%d%% damage against Guardians."):format(10 * r) end,
    trophyHunter    = function(r) return ("+%d%% XP from Guardians."):format(20 * r) end,
    sunder          = function(r) return ("Guardians heal %d%% less."):format(10 * r) end,
    execute         = function(r) return ("+%d%% damage to Guardians below %d%% HP."):format(25 * r, pct(T.executeAt)) end,
    deepWounds      = function(r) return ("Your crits cut Guardian healing by %d%% for %d s."):format(5 * r, T.deepWoundsTime) end,
    bounty          = function(r) return ("Guardians drop %d blocks' worth of ore (normally %d)."):format(T.gOreBlocks + 15 * r, T.gOreBlocks) end,
    trophyRoom      = function(r) return ("+%d%% damage and ore for each different Guardian you've slain (now +%d%%).")
                          :format(2 * r, 2 * r * ns.slainCount()) end,
    oldFoes         = function() return "Guardians you've already slain have 75% less HP and don't heal. New Guardians are unaffected." end,

    lore            = function(r) return ("+%d%% damage and ore."):format(pct(T.loreBonus) * r) end,
}

--------------------------------------------------------------------
-- Rules
--------------------------------------------------------------------
local function rank(key) return ns.getDB().talents[key] or 0 end

local function spentIn(branch)
    local n = 0
    for _, t in ipairs(TALENTS) do if t.branch == branch then n = n + rank(t.key) end end
    return n
end
local function spentTotal() -- everything except Lore
    local n = 0
    for _, t in ipairs(TALENTS) do n = n + rank(t.key) end
    return n
end
local function tierReq(tier) return 5 * (tier - 1) end
local function unlocked(t)
    if t == LORE then return spentTotal() >= T.loreReq end
    return spentIn(t.branch) >= tierReq(t.tier)
end
local function canLearn(t)
    local db = ns.getDB()
    if not db or db.tp <= 0 or not unlocked(t) then return false end
    return t == LORE or rank(t.key) < t.ranks
end

-- Icons: use the game icon if the client has it, otherwise the branch icon.
local function iconPath(name, fallback)
    local path = "Interface\\Icons\\" .. name
    if GetFileIDFromPath and fallback then
        local id = GetFileIDFromPath(path)
        if not ns.usable(id) then return "Interface\\Icons\\" .. fallback end
    end
    return path
end

--------------------------------------------------------------------
-- Window
--------------------------------------------------------------------
local W = CreateFrame("Frame", "StonedeepTalentFrame", UIParent, "BasicFrameTemplateWithInset")
W:SetSize(330, 540)
-- Opens to the LEFT of the main window: players tend to keep Stonedeep on the
-- right side of the screen, next to the minimap. (Clamped, so it stays on screen.)
W:SetPoint("TOPRIGHT", ns.mainFrame, "TOPLEFT", -4, 0)
W:SetFrameStrata("MEDIUM")
W:SetClampedToScreen(true)
W:EnableMouse(true)
W:Hide()
tinsert(UISpecialFrames, "StonedeepTalentFrame")

local selected = BRANCHES[1]
local refreshWindow -- defined below

local wTitle = W:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
wTitle:SetPoint("TOP", 0, -5)
wTitle:SetText("Talents")
local unspentText = W:CreateFontString(nil, "OVERLAY", "GameFontNormal")
unspentText:SetPoint("TOPLEFT", 20, -34)
local earnedText = W:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
earnedText:SetPoint("TOPRIGHT", -20, -36)

-- Flat branch-coloured background. It sits in its own child frame so it draws above the
-- template's Inset (which would cover a texture on W itself); the other children are lifted
-- above it at the end of this file.
local tintFrame = CreateFrame("Frame", nil, W)
tintFrame:SetPoint("TOPLEFT", 8, -26)
tintFrame:SetPoint("BOTTOMRIGHT", -8, 8)
tintFrame:SetFrameLevel(W:GetFrameLevel() + 2)
local bg = tintFrame:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()

-- A talent icon button: icon, 1 px border in the branch tint, rank text, a sparkle on learning.
local function makeIconButton(size)
    local b = CreateFrame("Button", nil, W)
    b:SetSize(size, size)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.rank = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.rank:SetPoint("BOTTOMRIGHT", 3, -3)
    b.rank:SetShadowOffset(1, -1)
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
    local tint = t == LORE and { 0.75, 0.55, 1.0 } or BRANCH_BY_KEY[t.branch].tint
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:AddLine(t.name, tint[1], tint[2], tint[3])
    if t == LORE then
        GameTooltip:AddLine(("Rank %d (no limit)"):format(r), 1, 1, 1)
    else
        GameTooltip:AddLine(("Rank %d/%d"):format(r, t.ranks), 1, 1, 1)
    end
    if r > 0 then GameTooltip:AddLine(DESC[t.key](r), 1, 0.82, 0, true) end
    if t == LORE or r < t.ranks then
        if r > 0 then GameTooltip:AddLine(" ") end
        GameTooltip:AddLine(r > 0 and "Next rank:" or "Rank 1:", 1, 1, 1)
        GameTooltip:AddLine(DESC[t.key](r + 1), 0.2, 1, 0.2, true)
    end
    if not unlocked(t) then
        if t == LORE then
            GameTooltip:AddLine(("Requires %d points spent in talents (%d so far)"):format(T.loreReq, spentTotal()), 1, 0.2, 0.2, true)
        else
            GameTooltip:AddLine(("Requires %d points in %s"):format(tierReq(t.tier), BRANCH_BY_KEY[t.branch].name), 1, 0.2, 0.2, true)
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

-- Lore strip under the header
local loreStrip = CreateFrame("Frame", nil, W)
loreStrip:SetSize(300, 36)
loreStrip:SetPoint("TOP", 0, -58)
local loreBg = loreStrip:CreateTexture(nil, "BACKGROUND")
loreBg:SetAllPoints()
loreBg:SetColorTexture(0, 0, 0, 0.35)
local loreBtn = makeIconButton(30)
loreBtn:SetPoint("LEFT", loreStrip, "LEFT", 4, 0)
loreBtn:SetFrameLevel(loreStrip:GetFrameLevel() + 1)
loreBtn.talent = LORE
loreBtn.icon:SetTexture(iconPath(LORE.icon, "Trade_Mining"))
loreBtn.border:SetColorTexture(0.75, 0.55, 1.0)
wire(loreBtn)
local loreText = loreStrip:CreateFontString(nil, "OVERLAY", "GameFontNormal")
loreText:SetPoint("LEFT", loreBtn, "RIGHT", 8, 0)

-- Branch grid: 5 tier rows, 72 px apart. Columns at x = 95 / 235, centred talents at 165.
local GRID_TOP, ROW_GAP = -110, 72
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
    b.icon:SetTexture(iconPath(t.icon, BRANCH_BY_KEY[t.branch].icon))
    b.border:SetColorTexture(unpack(BRANCH_BY_KEY[t.branch].tint))
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetPoint("TOP", b, "BOTTOM", 0, -3)
    b.label:SetWidth(120)
    b.label:SetText(t.name)
    wire(b)
    buttons[#buttons + 1] = b
end

-- Jeweler's Satchel: every gem in the game, found ones in colour (Prospecting tab, once learned).
local gemStrip = CreateFrame("Frame", nil, W)
gemStrip:SetSize(#ns.GEM_ORDER * 18, 16)
gemStrip:SetPoint("BOTTOM", 0, 72)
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

-- Footer: Unlearn all, Foreman auto-buy
StaticPopupDialogs["STONEDEEP_RESPEC"] = {
    text = "Unlearn all talents? Every point comes back to spend again.",
    button1 = YES, button2 = NO,
    OnAccept = function()
        local db = ns.getDB()
        if not db or not ns.canRespec() then return end
        local refund = 0
        for _, r in pairs(db.talents) do refund = refund + r end
        db.talents = {}
        db.tp = db.tp + refund
        refreshWindow()
        ns.OnTalentsChanged()
        ns.say(("talents unlearned, %d points back to spend."):format(refund))
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
local unlearnBtn = CreateFrame("Button", nil, W, "UIPanelButtonTemplate")
unlearnBtn:SetSize(100, 22)
unlearnBtn:SetPoint("BOTTOMLEFT", 14, 40)
unlearnBtn:SetText("Unlearn all")
unlearnBtn:SetMotionScriptsWhileDisabled(true)
unlearnBtn:SetScript("OnClick", function() StaticPopup_Show("STONEDEEP_RESPEC") end)
unlearnBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Unlearn all")
    GameTooltip:AddLine(("Free, but only near the surface (depth %d or less, before the first Guardian). Right after a Resurface you always can.")
        :format(T.respecMaxDepth), 1, 1, 1, true)
    if not ns.canRespec() then
        GameTooltip:AddLine("You're too deep right now.", 1, 0.2, 0.2)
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
    GameTooltip:AddLine("Gnomish Foreman")
    GameTooltip:AddLine(("When on, the foreman buys the cheapest upgrade you can afford every %d seconds."):format(T.foremanEvery),
        1, 1, 1, true)
    GameTooltip:Show()
end)
foremanCheck:SetScript("OnLeave", GameTooltip_Hide)

-- Tabs along the bottom, classic style: the selected one is raised and brighter.
local tabs = {}
for i, branch in ipairs(BRANCHES) do
    local tab = CreateFrame("Button", nil, W)
    tab:SetSize(62, 24)
    tab.bg = tab:CreateTexture(nil, "BACKGROUND")
    tab.bg:SetAllPoints()
    tab.top = tab:CreateTexture(nil, "BORDER")
    tab.top:SetPoint("TOPLEFT")
    tab.top:SetPoint("TOPRIGHT")
    tab.top:SetHeight(1)
    tab:SetHighlightTexture("Interface\\Buttons\\UI-Panel-Button-Highlight", "ADD")
    tab.name = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tab.name:SetPoint("TOP", 0, -2)
    tab.name:SetText(branch.name)
    tab.points = tab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tab.points:SetPoint("BOTTOM", 0, 2)
    tab.branch = branch
    tab:SetScript("OnClick", function()
        selected = branch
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
    local open = unlocked(t)
    b.icon:SetDesaturated(not open)
    b.icon:SetVertexColor(open and 1 or 0.6, open and 1 or 0.6, open and 1 or 0.6)
    if t == LORE then
        b.rank:SetText((r > 0 and RANK_GREEN or RANK_GREY) .. r .. "|r")
    else
        local color = (r >= t.ranks and RANK_GOLD) or (r > 0 and RANK_GREEN) or RANK_GREY
        b.rank:SetText(("%s%d/%d|r"):format(color, r, t.ranks))
    end
end

refreshWindow = function()
    local db = ns.getDB()
    if not db or not W:IsShown() then return end
    unspentText:SetText(("Unspent: %s%d|r"):format(db.tp > 0 and "|cff40ff40" or "|cffffffff", db.tp))
    earnedText:SetText(("Total earned: %d"):format(db.tpTotal))

    local lore = rank("lore")
    if unlocked(LORE) then
        loreText:SetText(("Stonedeep Lore %d  |cff40ff40(+%d%%)|r"):format(lore, floor(T.loreBonus * 100 + 0.5) * lore))
    else
        loreText:SetText(("|cff999999Stonedeep Lore - needs %d points spent (%d)|r"):format(T.loreReq, spentTotal()))
    end
    refreshButton(loreBtn)

    local tint = selected.tint
    bg:SetColorTexture(tint[1], tint[2], tint[3], 0.12)
    for _, b in ipairs(buttons) do
        local show = b.talent.branch == selected.key
        b:SetShown(show)
        if show then refreshButton(b) end
    end

    for _, tab in ipairs(tabs) do
        local on = tab.branch == selected
        local c = tab.branch.tint
        tab.bg:SetColorTexture(c[1], c[2], c[3], on and 0.45 or 0.18)
        tab.top:SetColorTexture(c[1], c[2], c[3], on and 1 or 0.4)
        tab.points:SetText(tostring(spentIn(tab.branch.key)))
        tab.name:SetTextColor(on and 1 or 0.7, on and 0.82 or 0.7, on and 0 or 0.7)
    end
    -- lay the tabs out: 62 px each, 2 px apart, the selected one raised 3 px
    for i, tab in ipairs(tabs) do
        tab:ClearAllPoints()
        tab:SetPoint("BOTTOMLEFT", W, "BOTTOMLEFT", 6 + (i - 1) * 64, tab.branch == selected and 11 or 8)
    end

    unlearnBtn:SetEnabled(ns.canRespec() and spentTotal() + lore > 0)

    local hasForeman = rank("foreman") > 0
    foremanCheck:SetShown(hasForeman)
    foremanLabel:SetShown(hasForeman)
    foremanCheck:SetChecked(db.foreman and true or false)

    local showGems = rank("satchel") > 0 and selected.key == "prospecting"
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

function ns.ShowTalents()
    if not ns.getDB() then return end
    W:Show()
    refreshWindow()
end
function ns.HideTalents() W:Hide() end
function ns.TalentsShown() return W:IsShown() end
function ns.ToggleTalents()
    if W:IsShown() then W:Hide() else ns.ShowTalents() end
end
