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
    -- A run's length: seconds this run (offline time counts at offlineEff). A full expedition is
    -- fullRun; shorter runs pay a share of the shards and keep no Trophies.
    fullRun = 2100,
    shardDepth = 1,                      -- shardGain = floor((shardDepth + (k + shardStrata * p)^1.5) * min(1, runTime / fullRun)),
                                         -- k = the highest Guardian slain this run, p = how far into the stratum below it (0-1)
    -- XP and level (miner-level.md): per expedition, capped; Guardians raise the cap for good
    xpBase = 10, xpDepthScale = 25,      -- blockXP(d) = xpBase * (1 + d / xpDepthScale)
    xpOoze = 3, xpRare = 2, xpGem = 3,   -- XP multipliers by block kind
    xpGuardian = 10,                     -- Guardian kill XP = xpGuardian * blockXP(25n)
    levelBonus = 0.02,                   -- each Miner level this run: +2% damage and ore
    lvlBase = 20, lvlStep = 25,          -- XP from level L to L+1 = lvlBase + lvlStep * L
    lvlCapBase = 20, lvlCapPerKill = 10, -- level cap = 20 + 10 * Guardians ever beaten
    sealTrainXP = 2,                     -- at the seal face: XP/s = 2 * blockXPFor(depth, "normal"); no per-block seal XP
    -- Talent points: only from Guardians, banked and paid on Resurface.
    tpFirst = { 0, 0, 2, 2, 2, 2, 3, 3 }, -- first kill ever (account-wide) of Guardian n (raised with guardian-pacing.md:
    tpFirstEndless = 2,                  -- kills come 2-3 expeditions apart now); first kill of an endless Guardian
    trophyFrom = 3, trophyCap = 3,       -- Tributes of n >= 3 give a Trophy, max 3 per run, full runs only
    trophyPerTP = 4,                     -- 4 Trophies = 1 talent point
    momentum = 0.10,                     -- Slayer's Momentum: x(1 + 0.10)^stacks this run, on damage and ore
    momentumCap = 15,                    -- at most 15 stacks (endless Tribute chains)
    -- Guardians: beaten once for good. The lowest unbeaten one can be summoned once the run has
    -- reached n * tierSize; beaten ones pay a Tribute when you pass their depth.
    gRubble = 0.10, gRubbleCap = 5,      -- ore from damage at 10% rate, max 5 normal blocks per Guardian per run
    gHealFloor = 0.8,                    -- Guardians heal 80% of their rate at full HP, rising to 100% at 0 HP
    gTimeBase = 60, gTimePer = 5,        -- encounter seconds = 60 + 5 * min(n, 8) + Lantern (offline at offlineEff)
    gRegroup = 20,                       -- s before a timed-out Guardian can be summoned again
    lanternTime = 10,                    -- Miner's Lantern: +10 s per level
    tributeOre = 0.5,                    -- Tribute of a beaten Guardian: 50% of kill ore, full XP, +1 Momentum
    oldFoesOre = 0.30, oldFoesTime = 15, -- Bestial Wrath: +30% Tribute ore, +15 s encounter time
    gOreBlocks = 30,                     -- kill ore = 30 normal blocks
    gDpsWindow = 5, gStuckTime = 45,     -- seconds
    gLosingTime = 15,                    -- stuck = fight >= gStuckTime and losing for this long
    -- The drill is the engine, the pick the boost - but Guardians need you: the drill (and the
    -- Explosive Sheep, which is drill-seconds) only does gDrillFrac to them, your own clicks
    -- (and their Dynamite) do gClickMult. Guardian's Bane is built in; the Dragonling doesn't get it.
    gDrillFrac = 0.30, gClickMult = 0.7, -- with the Guardian Seals (idle-depth.md): drill 0.10 -> 0.30, clicks 2.0 -> 0.7 (tools/sim.js)
    -- Guardian Seals (idle-depth.md)
    seal = true,                         -- the frontier stops at 25n while Guardian n is unbeaten
    gAutoWait = 120,                     -- s between auto-summons after a hopeless try
    gAutoHopeless = 0.5,                 -- "hopeless" = the last try's damage/heal ratio below this
    gLogMin = 0.05,                      -- an auto try is reported in chat (window closed) if it took 5%+
    endlessRegen = 0.02,
    -- Guardian pacing (guardian-pacing.md): the rock past a broken seal is harder (and richer),
    -- one new Guardian per expedition, and two Stagger beats per fight.
    strataFrom = 3,       -- the first Guardian whose broken seal hardens the rock below it
    strataGuard = 4,      -- a Guardian is as tough as 4 blocks of the rock it guards:
                          -- J(n) = hpBlocks(n) / (1.1 * strataGuard); H(layer) = product of J above it
    -- pacing-fixes.md
    wakeFrom = 2,         -- after a first kill of n >= 2 (the Kobold: Hogger never falls in run 1), deeper
                          -- Guardians sleep until you Resurface (was 3)
    sealPay = true,       -- seal-face overkill pays ore by damage (uncapped, frame-rate free); false = old 25-per-hit cap
    wornJ = 10,           -- rock you've dug before (depth <= db.wornTo): each stratum above it at most x10 harder
    resolveStep = 0.5,    -- Resolve: +50% damage and ore per stack (design 0.25; raised to its 0.5 max: idle gaps were > 6) ...
    resolveGrace = 1,     -- ... stacks = full stuck expeditions at the wall's seal - 1 ...
    resolveMax = 8,       -- ... at most 8 (x5.0); reset at the Resurface of a run with a new Guardian's first kill
    endlessHP = 16,       -- endless Guardians: hpBlocks = endlessHP * endlessGrowth^(n - 9) (was Firelord's 2500; design start 6, sim-tuned)
    endlessGrowth = 1,
    liftGemMult = 2,      -- Gem Pocket chance x2 while parked (the lift's "gem gallery")
    shardStrata = 0.5,    -- reaching the next seal counts as half a Guardian for shards
    gStaggerAt = { 0.66, 0.33 }, gStaggerTime = 5, gStaggerMult = 1.5, -- no healing, x1.5 damage taken for 5 s
    -- Talents
    respecMaxDepth = 24,
    loreReq = 30, loreBonus = 0.05,
    slamEvery = 20, slamMult = 15, slamPause = 0.75, -- pause is short so it helps fast and slow clickers alike
    rhythmWindow = 1.0, rhythmMax = 10,
    executeAt = 0.25,
    deepWoundsTime = 3,
    foremanEvery = 5, foremanBonus = 0.30,
    satchelBonus = 0.05,
    cartoOre = 20, cartoXP = 5,
    -- Class talents
    tierStep = 3,                        -- tier t needs tierStep*(t-1) points in the class
    sweepingCarry = 0.25,
    recklessEvery = 60, recklessTime = 5,
    coldBloodEvery = 8, coldBloodMult = 3,
    firePower = 0.25, impact = 0.02, igniteFrac = 0.35, igniteTime = 4,
    blastWave = 0.15, arcanePower = 0.12, masterElements = 0.60,
    pyroEvery = 10, pyroMult = 5, pyroBlocks = 3,
    -- Gadgets (see the gadget rows in UPGRADES). Permanent, bought with Gyrochronatoms (gyros):
    -- an account currency from Guardians, never reset. Ore can't buy them (any ore price is
    -- free 10-20 depths later), so they're a workshop built up over many expeditions.
    gyroFirst = { 4, 6, 8, 10, 12, 14, 16, 18 }, -- first kill ever of Guardian n
    gyroFirstEndless = 20,               -- first kill of an endless Guardian
    gyroTribute = 1,                     -- every Tribute, any run length
    gyroRagnaros = 50,                   -- not used yet: for a future Ragnaros boss (depth 400 idea)
    gyroItem = 4389,                     -- Gyrochronatom, for its icon
    -- Each gadget's power per level was doubled when they went permanent (half the levels),
    -- so at max each is about what the old max was.
    dynBase = 0.03, dynPerLvl = 0.015,   -- proc chance per click
    dynMult = 6,                         -- blast = click damage * (dynMult + floor(2l/5))
    bootsPerLvl = 0.12,                  -- bonus part of the travel mult x(1 + 0.12*l)
    sieveGem = 0.008, sieveRare = 0.008, -- per level
    grenadeDmg = 0.12, grenadeFrom = 3, grenadeEvery = 10, grenadePause = 1.5,
    sheepBase = 30, sheepStep = 1.5, sheepSeconds = 8, sheepPerLvl = 0.15, sheepWalk = 1.2, -- every 30 - 1.5*l s
    dragonBase = 0.20, dragonPerLvl = 0.08, dragonRate = 0.6, -- cut with the rebalance so it isn't the idle meta
    seaforiumPerLvl = 0.04,
    mineArmBase = 40, mineArmPerLvl = 2.25, -- seconds to arm one mine = 40 - 2.25*l
    mineCapBase = 2,                       -- stock cap = 2 + floor(l/2)
    mineOozeOre = 0.05,                    -- Ooze popped by a mine: ore x(1 + 0.05*l)
    mineGuardPct = 0.01, mineGuardPerLvl = 0.15, mineGuardCap = 0.15, -- per mine vs a Guardian: 1% max HP x(1 + 0.15*l), total cap 15%
    -- The lift
    liftRide = 1.0,             -- s, cosmetic cage ride (no mining during it)
    hardGoingOn = false,        -- Hard Going is switched off (user decision after the idle sim); true brings it back
    hgRef = 30, hgExp = 0.5,    -- 20 in the design; 30 after tools/sim.js (at 20 Guardians 6-7 fell >10% later). Hard Going: block ore x min(1, (hgRef / tB)^hgExp), tB = blockHP / liveDPS
    hgWindow = 10,              -- s of click damage averaged into liveDPS
}

-- Classes: one is active at a time (db.class); only its talents work. Talents.lua fills
-- CLASS_OF (talent key -> class key). Profession talents and Lore have no class: always active.
-- icon is a fallback for clients without CLASS_ICON_TCOORDS; color a fallback for RAID_CLASS_COLORS.
local CLASSES = {
    { key = "warrior", name = "Warrior", token = "WARRIOR", icon = "INV_Sword_27",            color = { 0.78, 0.61, 0.43 } },
    { key = "rogue",   name = "Rogue",   token = "ROGUE",   icon = "Ability_Stealth",         color = { 1.00, 0.96, 0.41 } },
    { key = "hunter",  name = "Hunter",  token = "HUNTER",  icon = "INV_Weapon_Bow_07",       color = { 0.67, 0.83, 0.45 } },
    { key = "mage",    name = "Mage",    token = "MAGE",    icon = "INV_Staff_13",            color = { 0.41, 0.80, 0.94 } },
    { key = "shaman",  name = "Shaman",  token = "SHAMAN",  icon = "Spell_Nature_BloodLust",  color = { 0.00, 0.44, 0.87 } },
    { key = "druid",   name = "Druid",   token = "DRUID",   icon = "Ability_Druid_Maul",      color = { 1.00, 0.49, 0.04 } },
}
local CLASS_BY_KEY = {}
for _, c in ipairs(CLASSES) do CLASS_BY_KEY[c.key] = c end
local CLASS_OF = {}

-- Class icon from the character-creation sheet, or the fallback icon.
local CLASS_TEX = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
local function setClassIcon(tex, c)
    local co = type(CLASS_ICON_TCOORDS) == "table" and CLASS_ICON_TCOORDS[c.token]
    if type(co) == "table" and type(co[4]) == "number" then
        tex:SetTexture(CLASS_TEX)
        tex:SetTexCoord(co[1], co[2], co[3], co[4])
    else
        tex:SetTexture("Interface\\Icons\\" .. c.icon)
        tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    end
end
-- The client's class colour, or the fallback. Read once and kept.
local function classColor(c)
    if not c.tint then
        local cc = type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[c.token]
        if type(cc) == "table" and type(cc.r) == "number" then c.tint = { cc.r, cc.g, cc.b } else c.tint = c.color end
    end
    return c.tint
end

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

-- Guardian n belongs to depth n * tierSize: you summon it once the run has reached that depth,
-- and it is always fought (HP, ore, XP) as if at that depth.
-- hpBlocks = its HP in normal blocks at that depth. regen = fraction of max HP healed per second
-- at 0 HP (it heals T.gHealFloor of that at full HP); you win if your damage beats the full rate.
-- sprite = media\<sprite>.tga, a 2-frame idle sheet.
-- hpBlocks from Hogger on were retuned for the guardian rework (beaten for good, timed encounters,
-- HP kept for the run, no tiring) with tools/sim.js ("node tools/sim.js tune") so a new Guardian
-- falls about every second run. They went UP, not down: encounters are short now, so you keep
-- mining (and getting stronger) between tries instead of standing at the wall. (Each Guardian's
-- blocks are also ~11x bigger than the last one's.) With permanent gadgets (bought with
-- Gyrochronatoms, built up over many runs) the first kills of Hogger..Firelord were lowered again
-- (sim, same pace): gadgets are weaker at a Guardian's first kill than the old per-run max.
-- Guardian Seals (idle-depth.md) cut Hogger..Firelord by 2-6 orders of magnitude: gear is now
-- earned at the seal, not by digging past it. Retuned with "CLICKS=0 BUY_EVERY=600 node
-- tools/sim.js tune", Core Hound and Firelord set by hand from 20-run sims (idle: Hogger run 2,
-- then a new Guardian every 2-3 runs; Firelord after 6).
-- Guardian pacing (guardian-pacing.md): the rock past each broken seal from Hogger on is hardened
-- by J(n) = hpBlocks / (1.1 * strataGuard), so Skullthumper..Firelord are counted in blocks of
-- already-hardened rock and dropped to a few hundred. Retuned with "node tools/sim.js tune"
-- (active profile, TUNE_EVERY=2 and 3, geometric mean): a new Guardian every 2-3 expeditions.
-- Miner level rework (miner-level.md: capped level, seal training, ORECHIP): retuned from Hogger
-- with "node tools/sim.js tune" (TUNE_EVERY=2 and 3, geometric mean), then by hand from 30-run
-- sims to balance the active and idle profiles. Hogger went UP (the old level flood had made the
-- strata below him trivial); only the products of hpBlocks matter for a Guardian's own HP, the
-- split between them sets how hard each stratum is (Dark Iron Taskmaster's is barely hardened).
-- Pacing fixes (pacing-fixes.md: seal pay, Worn Shafts, Resolve, wakeFrom 2): Skullthumper..Firelord
-- retuned with tools/sim.js across the active, idle (shaman/warrior) and travelling-druid profiles.
-- The tuner wanted Hogger at 2.4e8 (the most an active player kills in run 2), but that pushed idle
-- Hogger to run 7: he stays at 7.0e5 and the Wake rule keeps him out of run 1.
-- title / yell / staggerYell: the boss beats (summon banner, Stagger banner).
-- The sim keeps a copy of this table: keep them in sync.
local GUARDIANS = {
    { name = "Timber Wolf",                 where = "Elwynn Forest",   sprite = "g_wolf",
      hpBlocks = 8,       regen = 0.00, color = { 0.62, 0.58, 0.52 },
      tip = "Prowls the mouth of the mine. It doesn't heal - take your time." },
    { name = "Kobold Tunneler",             where = "Fargodeep Mine",  sprite = "g_kobold",
      hpBlocks = 40,      regen = 0.01, color = { 0.70, 0.50, 0.30 },
      tip = "You no take candle!" },
    { name = "Hogger",                      where = "Elwynn Forest",   sprite = "g_hogger",
      hpBlocks = 7.0e5,   regen = 0.02, color = { 0.65, 0.35, 0.20 },
      tip = "The Riverpaw chieftain has claimed the iron seam.",
      title = "Chieftain of the Riverpaw", yell = "Grrr... fresh meat!", staggerYell = "Yipe! Help Hogger!" },
    { name = "Stonesplinter Skullthumper",  short = "Skullthumper", where = "Loch Modan",      sprite = "g_trogg",
      hpBlocks = 3.0e4,   regen = 0.02, color = { 0.55, 0.60, 0.70 },
      tip = "Troggs boil up from below wherever dwarves dig too deep.",
      title = "Trogg Warlord", yell = "The Skullthumper pounds the floor!", staggerYell = "It reels, cracking its crystals!" },
    { name = "Greater Rock Elemental",      short = "Rock Elemental", where = "Badlands",        sprite = "g_rockele",
      hpBlocks = 100,     regen = 0.02, color = { 0.60, 0.52, 0.42 },
      tip = "The thorium seam has a will of its own.",
      title = "Heart of the Badlands", yell = "The thorium seam rises against you.", staggerYell = "Its fists crumble - then re-form." },
    { name = "Dark Iron Taskmaster",        short = "Taskmaster", where = "Searing Gorge",   sprite = "g_taskmaster",
      hpBlocks = 30,      regen = 0.02, color = { 0.45, 0.40, 0.42 },
      tip = "Thaurissan's overseers don't share their thorium.",
      title = "Overseer of the Gorge", yell = "Back to work, surface-dweller!", staggerYell = "The whip snaps loose!" },
    { name = "Core Hound",                  where = "Molten Core",     sprite = "g_corehound",
      hpBlocks = 150,     regen = 0.02, color = { 0.80, 0.30, 0.15 },
      tip = "Two heads, one appetite. Dark Iron runs hot down here.",
      title = "Hound of the Firelord", yell = "Two heads turn your way.", staggerYell = "One head falls silent - the other howls!" },
    { name = "Firelord",                    where = "Molten Core",     sprite = "g_firelord",
      hpBlocks = 600,     regen = 0.02, color = { 1.00, 0.55, 0.15 },
      tip = "Living flame guards the Elementium.",
      title = "Living Flame", yell = "Burn, little miner!", staggerYell = "The flame gutters!" },
}
-- Past the last Guardian these cycle. hpBlocks = T.endlessHP * T.endlessGrowth^(n - #GUARDIANS - 1)
-- (pacing-fixes.md: their own HP, no longer Firelord's), regen = T.endlessRegen. tint recolours an
-- existing sheet.
local ENDLESS_GUARDIANS = {
    { name = "Molten Giant",       sprite = "g_moltengiant", color = { 0.75, 0.35, 0.20 } },
    { name = "Lava Surger",        sprite = "g_lavasurger",  color = { 1.00, 0.45, 0.10 } },
    { name = "Ancient Core Hound", sprite = "g_corehound",   color = { 0.75, 0.55, 1.00 }, tint = { 0.80, 0.60, 1.00 } },
    { name = "Lava Annihilator",   sprite = "g_moltengiant", color = { 0.95, 0.30, 0.10 }, tint = { 1.00, 0.55, 0.40 } },
}

local GEM_FALLBACK_ICON = "INV_Misc_Gem_Diamond_01"
local BLOCK_VERSION = 7 -- bump when block data changes, so old saves get a fresh block (5: hardened strata,
                        -- 6: miner-level.md retune, 7: pacing-fixes.md worn shafts and endless HP)

local db -- StonedeepDB, set on ADDON_LOADED

--------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------
local SUFFIX = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }
local function fmt(n)
    if n ~= n then return "?" end -- NaN: never compare or floor it
    if n < 1000 then
        if n < 10 and n ~= floor(n) then return ("%.1f"):format(n) end
        return tostring(floor(n))
    end
    -- Past the last suffix (1000 Dc and up, the hardened endless deep): scientific, e.g. 4.20e44.
    if n >= 1000 ^ #SUFFIX then return (("%.2e"):format(n):gsub("e%+0*", "e")) end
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
-- Talent rank (talents are account-wide, saved in db.talents). Talents of a class other
-- than the active one are dormant: they keep their ranks but count as 0.
local function tr(key)
    local c = CLASS_OF[key]
    if c and c ~= db.class then return 0 end
    return db.talents[key] or 0
end
-- Gadget level (permanent, db.gadgets; 0 until bought).
local function gl(key) return db.gadgets[key] or 0 end

-- HP is clamped to a finite max: endless depths would otherwise overflow to inf (and inf - inf = NaN).
local HP_MAX = 1e300
-- Helpers that don't need a local of their own live in G (the main chunk is close to Lua's
-- 200-locals limit). Declared here so the block formulas can use the strata below.
local G = {}
-- Ore layer number of a depth (1 = depths 1-25).
function G.layerOf(d) return floor((d - 1) / T.tierSize) + 1 end
-- Hardened strata: the rock of a layer is G.hardness(layer) times tougher (and richer), or only
-- G.wornHardness(layer) in rock an earlier expedition already dug (G.hardAt). Defined with the
-- Guardians below; 1 down to Hogger's seal. fresh = true: always the true hardness (Guardians,
-- their kill ore, rubble and Tributes don't wear).
local function blockHP(d, fresh) return min(HP_MAX, T.hpBase * T.hpGrowth ^ (d - 1) * G.hardAt(d, fresh)) end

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
local levelFor -- Miner level from XP; defined with the XP functions below
local function shardMult()   return 1 + T.shardBonus * db.shards end
-- Resolve (pacing-fixes.md): a catch-up that only builds while you're stuck. db.resolve counts full
-- expeditions that reached the wall's seal without a new Guardian; the first resolveGrace are free,
-- then each is +resolveStep damage and ore (max resolveMax stacks). Raw power, like the shards.
function G.resolveStacks()
    local r = tonumber(db.resolve) or 0
    if r ~= r then return 0 end -- NaN
    return max(0, min(T.resolveMax, floor(r) - T.resolveGrace))
end
function G.resolveMult() return 1 + T.resolveStep * G.resolveStacks() end
-- Miner level this run: +levelBonus damage and ore per level above 1 (G.level: capped).
local function levelMult()   return 1 + T.levelBonus * (G.level() - 1) end
local function loreMult()    return 1 + T.loreBonus * tr("lore") end
local function trophyMult()  return 1 + 0.05 * tr("trophyRoom") * slainCount() end
local function satchelMult() return tr("satchel") > 0 and (1 + T.satchelBonus * gemsFoundCount()) or 1 end
-- Slayer's Momentum: every Guardian slain or paying Tribute this run adds 10% damage and ore
-- (multiplying), up to momentumCap stacks.
local function momentumMult() return (1 + T.momentum) ^ min(#db.runSlain, T.momentumCap) end

local function critChance(l)
    l = l or db.lv.crit
    local keen = 0.03 * tr("keenEdge")
    return min(0.05 + 0.02 * l + keen, 0.55 + keen)
end
local function critMultiplier() return T.critMult + 0.75 * tr("shatter") end

-- Rhythm stacks are live (not part of the shown click damage).
local function clickDamage(l)
    l = l or db.lv.pick
    return (1 + l) * 0.5 * (2 + 0.15 * tr("masterSmith")) ^ floor(l / 10)
        * shardMult() * levelMult() * (1 + 0.20 * tr("heavySwing")) * loreMult() * trophyMult()
        * (1 + T.arcanePower * tr("arcanePower")) * momentumMult() * G.resolveMult()
end

-- Auto-Hammer crits are averaged in (no rolls), so offline drilling gets them too.
local function drillDPS(l)
    l = l or db.lv.drill
    local dps = l * 1.5 * (2 + 0.08 * tr("arcaniteGears")) ^ floor(l / 10)
        * shardMult() * levelMult() * (1 + 0.20 * tr("overclock") + 0.25 * tr("overdrive"))
        * loreMult() * trophyMult() * (1 + T.arcanePower * tr("arcanePower")) * momentumMult() * G.resolveMult()
    if tr("foreman") > 0 then dps = dps * (1 + T.foremanBonus) end
    local hammer = tr("autoHammer")
    if hammer > 0 then dps = dps * (1 + min(1, critChance()) * 0.5 * hammer * (critMultiplier() - 1)) end
    return dps
end

local function fortuneMult(l)  l = l or db.lv.fortune; return 1 + 0.25 * l end
local function rareChance()    return T.rareChance + 0.03 * tr("prospect") + T.sieveRare * gl("sieve") end
-- Parked on the lift: the gem gallery (pacing-fixes.md), Gem Pockets x liftGemMult.
local function gemChance()
    return (T.gemChance + 0.02 * tr("findMinerals") + T.sieveGem * gl("sieve")) * (db.liftAt and T.liftGemMult or 1)
end
local function offlineEff()    return T.offlineEff + 0.15 * tr("bedroll") end
local function offlineCap()    return T.offlineCap + 6 * 3600 * tr("longHaul") end

-- XP and level. Getting from level L to L+1 costs lvlBase + lvlStep * L.
local function blockXP(d) return T.xpBase * (1 + d / T.xpDepthScale) end
local function xpToNext(L) return T.lvlBase + T.lvlStep * L end
local function xpForLevel(L) return (L - 1) * (T.lvlBase + T.lvlStep * L / 2) end -- total XP to reach L
function levelFor(xp)
    -- xpForLevel(L) = a*L^2 + b*L - lvlBase: solve, then nudge for rounding
    if xp ~= xp or xp == math.huge then return 1 end -- NaN/inf would loop forever below
    local a = T.lvlStep / 2
    local b = T.lvlBase - a
    local L = floor((-b + math.sqrt(b * b + 4 * a * (T.lvlBase + xp))) / (2 * a))
    if L < 1 then L = 1 end
    while xpForLevel(L + 1) <= xp do L = L + 1 end
    while L > 1 and xpForLevel(L) > xp do L = L - 1 end
    return L
end
-- Expedition level cap (miner-level.md): every Guardian ever beaten lifts it for good. Without a
-- cap the seal face paid XP per block at frame rate, and a level that scales damage and ore
-- snowballed a run x1e5 in minutes.
function G.levelCap() return T.lvlCapBase + T.lvlCapPerKill * slainCount() end
function G.capXP() return xpForLevel(G.levelCap()) end
-- The level you play at: xp is clamped in addXP, the min is for an old or edited save.
function G.level() return min(levelFor(db.xp), G.levelCap()) end
function G.atCap() return db.xp >= G.capXP() end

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

local currentTravel = TRAVEL_BY_KEY.idle
local updateTravel
do -- (scoped: the main chunk is near the 200-locals limit)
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
local travelAcc = 0
updateTravel = function(dt)
    travelAcc = travelAcc + dt
    if travelAcc < 0.5 then return end
    travelAcc = 0
    measureSpeed()
    currentTravel = detectTravel()
end
end -- travel

local function travelMode() return currentTravel end
-- Travel talents: a flat bonus for some modes, then Feline Swiftness and Rocket Boots grow the
-- bonus part (so Standing stays x1).
local function travelMultFor(m, boots)
    local flat = 0
    if m.key == "taxi" then flat = 0.40 * tr("flightMaster")
    elseif m.key == "mount" or m.key == "epic" then flat = 0.25 * tr("riding") end
    return 1 + (m.mult - 1 + flat) * (1 + 0.20 * tr("wanderlust")) * (1 + T.bootsPerLvl * (boots or gl("boots")))
end
local function travelMult() return travelMultFor(currentTravel), currentTravel.name end

--------------------------------------------------------------------
-- Gadget formulas (l = gadget level; nil = the current one). Kept in the G table: the main
-- chunk is close to Lua's 200-locals limit.
--------------------------------------------------------------------
function G.dynChance(l)
    l = l or gl("dynamite")
    if l <= 0 then return 0 end
    return T.dynBase + T.dynPerLvl * l + T.impact * tr("impact")
end
function G.dynMult(l) return T.dynMult + floor(2 * (l or gl("dynamite")) / 5) end
function G.grenadeMult(l) return 1 + T.grenadeDmg * (l or gl("grenade")) end
-- Seconds between Explosive Sheep (Blast Wave brings them sooner).
function G.sheepEvery(l)
    return (T.sheepBase - T.sheepStep * (l or gl("sheep"))) * (1 - T.blastWave * tr("blastWave"))
end
function G.sheepPower(l) return T.sheepSeconds * (1 + T.sheepPerLvl * (l or gl("sheep"))) end -- in drill-seconds
function G.dragonFrac(l)
    l = l or gl("dragonling")
    return l > 0 and (T.dragonBase + T.dragonPerLvl * l) or 0
end
function G.seaforiumChance(l) return T.seaforiumPerLvl * (l or gl("seaforium")) end
function G.mineArmTime(l) return T.mineArmBase - T.mineArmPerLvl * (l or gl("landmine")) end
function G.mineCap(l)
    l = l or gl("landmine")
    return l > 0 and (T.mineCapBase + floor(l / 2)) or 0
end
-- Fraction of a Guardian's max HP that n mines take off at once.
function G.mineGuardFrac(n, l)
    return min(T.mineGuardCap, n * T.mineGuardPct * (1 + T.mineGuardPerLvl * (l or gl("landmine"))))
end

function G.pct1(x) return ("%.1f%%"):format(x * 100) end
function G.pct0(x) return ("%d%%"):format(floor(x * 100 + 0.5)) end

-- Gadgets (gadget = true) live on the second tab. unlock = { guardian = N }: the first kill of
-- Guardian N teaches its schematic for good (kept through Resurface). Their levels are kept for
-- good too (db.gadgets): level L costs gyro * L Gyrochronatoms, and the cap grows by perKill
-- with each Guardian slain from N on (levelCap). names = { from level, name, item ID,
-- fallback icon }: the name and icon change as the gadget levels. Icons come from the item when
-- the client knows it. Listed in the order a typical run unlocks them.
local UPGRADES = {
    { key = "pick", name = "Pick", material = "Pick", icon = "Interface\\Icons\\Trade_Mining", base = 15, growth = 1.13,
      tip = ("Increases damage per click: a boost on top of the drill. Against Guardians your clicks hit for %d%% (the drill %d%%). Every 10 levels it's reforged from a better metal and its damage doubles."):format(floor(T.gClickMult * 100 + 0.5), floor(T.gDrillFrac * 100 + 0.5)),
      info = function(l) return ("Click: %s -> %s"):format(fmt(clickDamage(l)), fmt(clickDamage(l + 1))) end },
    { key = "drill", name = "Drill", material = "Drill", icon = "Interface\\Icons\\Trade_Engineering", base = 12, growth = 1.12,
      tip = ("Your main digger: mines automatically, even while the window is closed. Guardians resist it (%d%% damage, more while you travel); clicking helps. Every 10 levels it's rebuilt from a better metal and its speed doubles."):format(floor(T.gDrillFrac * 100 + 0.5)),
      info = function(l) return ("Drill: %s/s -> %s/s"):format(fmt(drillDPS(l)), fmt(drillDPS(l + 1))) end },
    { key = "crit", name = "Lucky Strikes", icon = "Interface\\Icons\\Ability_BackStab", base = 100, growth = 1.6, max = 25,
      tip = "Chance for a click to deal a critical hit (triple damage, more with Lethality).",
      info = function(l) return ("Crit: %d%% -> %d%%"):format(floor(critChance(l) * 100 + 0.5), floor(critChance(l + 1) * 100 + 0.5)) end },
    { key = "fortune", name = "Prospector's Eye", icon = "Interface\\Icons\\INV_Misc_Coin_01", base = 50, growth = 1.25,
      tip = "Increases ore from every block.",
      info = function(l) return ("Ore: x%.2f -> x%.2f"):format(fortuneMult(l), fortuneMult(l + 1)) end },

    { key = "dynamite", gadget = true, unlock = { guardian = 1 }, gyro = 1, perKill = 2, max = 10,
      names = { { 1, "Rough Dynamite", 4358, "INV_Misc_Bomb_09" }, { 3, "Coarse Dynamite", 4365, "INV_Misc_Bomb_08" },
                { 5, "Heavy Dynamite", 4378, "INV_Misc_Bomb_06" }, { 8, "Solid Dynamite", 10507, "INV_Misc_Bomb_05" },
                { 10, "Dense Dynamite", 18641, "INV_Misc_Bomb_04" } },
      tip = "Each click has a chance to throw a stick of dynamite: the click hits for many times its damage, and the blast can break one more block. Guardians take the whole blast.",
      info = function(l) return ("%s x%d -> %s x%d"):format(G.pct1(G.dynChance(l)), G.dynMult(l), G.pct1(G.dynChance(l + 1)), G.dynMult(l + 1)) end },
    { key = "grenade", gadget = true, unlock = { guardian = 2 }, gyro = 1, perKill = 2, max = 10,
      names = { { 1, "Iron Grenade", 4390, "INV_Misc_Bomb_07" }, { 5, "Thorium Grenade", 15993, "INV_Misc_Bomb_08" } },
      tip = ("More damage to Guardians. From level %d a grenade lands every %d s during a Guardian fight and stops its healing for %.1f s.")
          :format(T.grenadeFrom, T.grenadeEvery, T.grenadePause),
      info = function(l) return ("Guardians +%s -> +%s"):format(G.pct0(G.grenadeMult(l) - 1), G.pct0(G.grenadeMult(l + 1) - 1)) end },
    { key = "lantern", name = "Miner's Lantern", gadget = true, unlock = { guardian = 3 }, gyro = 1, perKill = 1, max = 10,
      icon = "Interface\\Icons\\INV_Misc_Lantern_01", iconFallback = "Interface\\Icons\\Spell_Fire_Fire",
      tip = ("A steady light for a long fight: every Guardian encounter lasts %d s longer."):format(T.lanternTime),
      info = function(l) return ("Encounters +%d s -> +%d s"):format(T.lanternTime * l, T.lanternTime * (l + 1)) end },
    { key = "sieve", name = "Gem Sieve", gadget = true, unlock = { guardian = 3 }, gyro = 2, perKill = 1, max = 5,
      icon = "Interface\\Icons\\INV_Misc_Gem_Ruby_01",
      tip = "More Gem Pockets and rare veins.",
      info = function(l) return ("Gem/rare +%s -> +%s"):format(G.pct1(T.sieveGem * l), G.pct1(T.sieveGem * (l + 1))) end },
    { key = "boots", gadget = true, unlock = { guardian = 4 }, gyro = 2, perKill = 1, max = 5,
      names = { { 1, "Goblin Rocket Boots", 7189, "INV_Gizmo_RocketBoot_01" } },
      tip = "The bonus part of every travel speed gets bigger. Standing still is unaffected.",
      info = function(l) return ("Travel bonus +%s -> +%s"):format(G.pct0(T.bootsPerLvl * l), G.pct0(T.bootsPerLvl * (l + 1))) end },
    { key = "sheep", gadget = true, unlock = { guardian = 5 }, gyro = 2, perKill = 2, max = 10,
      names = { { 1, "Explosive Sheep", 4384, "Spell_Nature_Polymorph" } },
      tip = ("Every so often a sheep trots in and explodes for %d seconds of drilling (more with each level). Works offline too, on average.")
          :format(T.sheepSeconds),
      info = function(l)
          if l == 0 then return ("Every %d s, %d drill-s"):format(floor(G.sheepEvery(1) + 0.5), floor(G.sheepPower(1) + 0.5)) end
          return ("%ds x%.1f -> %ds x%.1f"):format(floor(G.sheepEvery(l) + 0.5), G.sheepPower(l), floor(G.sheepEvery(l + 1) + 0.5), G.sheepPower(l + 1))
      end },
    { key = "landmine", gadget = true, unlock = { guardian = 6 }, gyro = 2, perKill = 2, max = 10,
      names = { { 1, "Goblin Land Mine", 4395, "INV_Misc_Bomb_03" } },
      tip = ("Mines arm over time, even while you're away. An Ooze Covered vein is blown open by a stocked mine (with extra ore). When you summon a Guardian, every stocked mine goes off at the start of the fight (max %d%% of its HP).")
          :format(floor(T.mineGuardCap * 100 + 0.5)),
      info = function(l)
          if l == 0 or not db then return ("A mine every %.1f s"):format(G.mineArmTime(1)) end
          local cap = G.mineCap(l)
          if db.mines >= cap then return ("Mines %d/%d - full"):format(db.mines, cap) end
          return ("Mines %d/%d - next in %d s"):format(db.mines, cap, floor(G.mineArmTime(l) - db.mineTimer + 0.99))
      end },
    { key = "dragonling", gadget = true, unlock = { guardian = 7 }, gyro = 3, perKill = 2, max = 10,
      names = { { 1, "Mechanical Dragonling", 4396, "INV_Misc_Head_Dragon_Bronze" } },
      tip = "A little bronze dragon hits the rock for you once a second, for part of a click. It can crit and throw dynamite.",
      info = function(l) return ("%s of a click -> %s"):format(G.pct0(G.dragonFrac(l)), G.pct0(G.dragonFrac(l + 1))) end },
    { key = "seaforium", gadget = true, unlock = { guardian = 8 }, gyro = 3, perKill = 1, max = 5,
      names = { { 1, "Seaforium Charge", 4367, "INV_Misc_Bomb_07" } },
      tip = "When a block breaks, a chance to blow the next one open at once (full ore and XP). Never during a Guardian fight, never chains.",
      info = function(l) return ("Blow open %s -> %s"):format(G.pct0(G.seaforiumChance(l)), G.pct0(G.seaforiumChance(l + 1))) end },
}
local GADGETS = {}
for _, u in ipairs(UPGRADES) do if u.gadget then GADGETS[#GADGETS + 1] = u end end

-- Talents that make an upgrade cheaper: per-rank discount.
local COST_TALENT = { pick = { "journeymanSmith", 0.10 }, drill = { "cheapParts", 0.10 }, fortune = { "smelting", 0.10 } }
local function costMult(u)
    local c = COST_TALENT[u.key]
    return c and (1 - c[2] * tr(c[1])) or 1
end
-- An upgrade's current level: tools per run (db.lv), gadgets for good (db.gadgets).
function G.lvl(u) if u.gadget then return gl(u.key) end return db.lv[u.key] end
-- Price of the next level: ore for tools, Gyrochronatoms for gadgets (gyro * L for level L).
local function upgradeCost(u)
    if u.gadget then return u.gyro * (gl(u.key) + 1) end
    return floor(u.base * u.growth ^ db.lv[u.key] * costMult(u))
end
-- What the upgrade is paid with: db.ore or db.gyros.
function G.wallet(u) if u.gadget then return db.gyros end return db.ore end
-- A gadget whose schematic you haven't earned yet.
local function isLocked(u) return u.unlock ~= nil and guardianKills(u.unlock.guardian) == 0 end
-- Highest level an upgrade can reach right now. A gadget's cap grows by perKill with every
-- Guardian slain from the one that teaches it on (0 while locked), up to its max.
local function levelCap(u)
    if u.gadget then
        if isLocked(u) then return 0 end
        return min(u.max, max(0, u.perKill * (slainCount() - u.unlock.guardian + 1)))
    end
    return u.max
end
local function isMaxed(u) local c = levelCap(u); return c and G.lvl(u) >= c end
local function unlockText(u)
    local g = GUARDIANS[u.unlock.guardian]
    return ("Schematic from %s (first kill)"):format(g and g.name or ("Guardian " .. u.unlock.guardian))
end
-- The names entry for a level (level 0 shows the first one).
local function gadgetStage(u, level)
    local stage = u.names[1]
    for _, s in ipairs(u.names) do if level >= s[1] then stage = s end end
    return stage
end
-- "Mithril Pick", "Copper Drill"... for pick and drill; "Heavy Dynamite"... for gadgets that
-- change name; the plain name for the rest.
local function upgradeName(u, level)
    if u.material then return materialFor(level).name .. " " .. u.material end
    if u.names then return gadgetStage(u, level)[2] end
    return u.name
end
local function upgradeIcon(u, level)
    if u.names then
        local s = gadgetStage(u, level)
        return itemIcon(s[3], s[4])
    end
    -- An icon this classic-era client may not have: checked once, then the fallback if missing.
    if u.iconFallback and not u.iconChecked then
        u.iconChecked = true
        if GetFileIDFromPath and not usable(GetFileIDFromPath(u.icon)) then u.icon = u.iconFallback end
    end
    return u.icon
end
-- The Gyrochronatom icon: the item's own icon, or a gear this client is known to have.
function G.gyroIcon()
    if not G.gyroTex then
        local id = GetIconByID and GetIconByID(T.gyroItem)
        if usable(id) and id then
            G.gyroTex = id
        else
            -- Gear_08 is the design's pick; Gear_01 is a classic Engineering icon, the safe fallback.
            local path = "Interface\\Icons\\INV_Misc_Gear_08"
            if GetFileIDFromPath and not usable(GetFileIDFromPath(path)) then path = "Interface\\Icons\\INV_Misc_Gear_01" end
            return path -- not cached: the item may not be loaded yet, so ask again next time
        end
    end
    return G.gyroTex
end
-- "[gear] 14" for text.
function G.gyroText(n) return ("|T%s:14:14|t %d"):format(G.gyroIcon(), floor(n + 0.5)) end
-- The next Guardian you haven't slain (whose kill raises gadget caps).
function G.nextFoeName()
    local n = 1
    while guardianKills(n) > 0 do n = n + 1 end
    return n <= #GUARDIANS and GUARDIANS[n].name or "a new Guardian"
end

--------------------------------------------------------------------
-- Game state
--------------------------------------------------------------------
local onBreak, onLevelUp, onGuardianStuck, onRubbleCapped -- UI callbacks, set later
local onGadgetUnlocked, onGadgetFx -- more UI callbacks: a gadget unlocked, a gadget effect to show
local onSummonReady -- UI callback: the next Guardian can be summoned
local blockSerial = 0 -- goes up every time a new block appears, so the scene knows to redraw
local SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"

-- Session-only combat state (not saved). The clock only runs in the game loop,
-- so nothing here depends on game time values.
local clock = 0
local lastClick, rhythmStacks = -100, 0
local slamCharge, slamPause, deepWoundsT = 0, 0, 0
local rubblePending = 0 -- rubble ore not yet shown as a pop
-- Gadget and class-talent timers (a table, to stay under the 200-locals limit).
-- sheepFuse: seconds until a walking sheep arrives; igniteLeft/igniteT: burn damage still to
-- deal and seconds left.
local R = { grenadePause = 0, grenadeAcc = 0, sheepAcc = 0, sheepFuse = nil, dragonAcc = 0,
            recklessT = 0, recklessLast = -1000, igniteLeft = 0, igniteT = 0 }
local function fx(kind, ...) if onGadgetFx then onGadgetFx(kind, ...) end end

--------------------------------------------------------------------
-- The lift. db.depth stays the frontier (the deepest working depth this run); db.liftAt is the
-- depth you're parked at (nil = at the frontier). Blocks, their ore and the scene use
-- workDepth(); Guardians, Tributes, Resurface, respec and shards keep using the frontier.
--------------------------------------------------------------------
function G.workDepth() return db.liftAt or db.depth end
function G.parked() return db.liftAt ~= nil end
-- Stops: every 25n above the frontier this run has passed (Guardian kills don't matter), lowest
-- first. 25n == db.depth is the frontier itself, so it isn't listed twice.
function G.liftStops()
    local stops = {}
    for d = T.tierSize, db.depth - 1, T.tierSize do
        stops[#stops + 1] = d
    end
    return stops
end
function G.isStop(d)
    return type(d) == "number" and d % T.tierSize == 0 and d >= T.tierSize and d < db.depth
end
-- Guardian Seals: the frontier stops at 25n while Guardian n has never been slain. sealGrace
-- (old saves already past their seal) turns it off until the next Resurface.
function G.sealDepth() return G.nextGuardian() * T.tierSize end
function G.atSeal() return T.seal and not db.sealGrace and db.depth >= G.sealDepth() end
-- Blocks here don't move the frontier: parked at a stop, or working the seal face.
function G.held() return db.liftAt ~= nil or G.atSeal() end
-- A held block broke: count it toward the next Ooze vein.
-- (The count can be fractional since seal pay: an Ooze is owed whenever it crosses a multiple of oozeEvery.)
function G.heldBreak(kind)
    local before = db.liftBlocks
    db.liftBlocks = before + 1
    if kind == "ooze" then db.oozeOwed = false end
    if floor(db.liftBlocks / T.oozeEvery) > floor(before / T.oozeEvery) then db.oozeOwed = true end
end
-- Leftover damage at the seal face (the overkill past the broken block).
-- T.sealPay (pacing-fixes.md): paid by damage like ORECHIP and offline - amount / blockHP seal
-- blocks' worth of ore, fractional and uncapped, in ONE multiplication (no per-block loop), so
-- seal income no longer depends on the frame rate. Ore only: the seal face pays no XP (seal
-- training is time-based), and addOre clamps the total. The Ooze counter moves at most oozeEvery
-- per hit, so Ooze still comes every ~10 blocks' worth and the counter stays small.
-- Old rule (sealPay false): whole seal blocks, at most `cap` of them (the breaks this hit had left).
function G.sealOverflow(amount, cap)
    local d = db.depth
    local hp = blockHP(d)
    if amount ~= amount or amount <= 0 or hp ~= hp or hp <= 0 then return end -- NaN or nothing
    local blocks = amount / hp
    if not T.sealPay then blocks = min(floor(blocks), cap or 0) end
    if blocks ~= blocks or blocks <= 0 or blocks == math.huge then return end -- NaN, inf or nothing
    G.payBlocks(d, blocks)
    -- Overflow doesn't advance the Ooze counter: only real breaks do (heldBreak), so a strong
    -- drill at the seal still meets Ooze every oozeEvery blocks, not on nearly every block.
end
G.autoWait = 0 -- seconds until Auto-Summon may call the sealing Guardian again (session only)
-- Seconds until Auto-Summon calls the sealing Guardian (nil when it wouldn't: off, parked, not at the seal).
function G.autoLeft()
    if not db.autoSummon or db.liftAt or not G.atSeal() or db.kind == "guardian" or G.asleep() then return nil end
    return max(G.autoWait, G.regroupLeft())
end
G.rideT = 0 -- seconds left of the cosmetic cage ride (no damage lands during it)

-- Click-side damage (clicks, Dynamite, Sheep, Dragonling, Ignite) over the last hgWindow seconds,
-- in 1-second buckets. The drill is added separately (it's steady).
G.hgDmg, G.hgSec = {}, 0
for i = 1, T.hgWindow do G.hgDmg[i] = 0 end
function G.hgRoll()
    local s = floor(clock)
    if s ~= G.hgSec then
        for k = 0, min(s - G.hgSec, T.hgWindow) - 1 do G.hgDmg[(s - k) % T.hgWindow + 1] = 0 end
        G.hgSec = s
    end
    return s % T.hgWindow + 1
end
function G.hgAdd(x)
    local i = G.hgRoll()
    G.hgDmg[i] = G.hgDmg[i] + x
end
function G.clickDPS()
    G.hgRoll()
    local t = 0
    for i = 1, T.hgWindow do t = t + G.hgDmg[i] end
    return t / T.hgWindow
end

-- Guardian n belongs to depth n * tierSize. Endless ones are built (and cached) on demand.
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
              hpBlocks = min(HP_MAX, T.endlessHP * T.endlessGrowth ^ (n - #GUARDIANS - 1)),
              regen = T.endlessRegen, tip = "Something older than the Firelord stirs below the Elementium.",
              yell = "Something stirs below the Elementium.", staggerYell = "It staggers!" }
    end
    guardianCache[n] = g
    return g
end
local function currentGuardian()
    if db.kind == "guardian" and db.guardian then return guardianInfo(db.guardian), db.guardian end
end
-- Hardened strata (guardian-pacing.md). Breaking Guardian n's seal (n >= strataFrom) multiplies
-- the rock below it by J(n) = hpBlocks(n) / (1.1 * strataGuard): the first block past the seal
-- is 1/strataGuard of the Guardian, whatever its hpBlocks. H(layer) = the product of J above it,
-- so it applies to block HP and ore alike (ore per HP is unchanged, only depth comes slower).
-- Cached per layer; capped at HP_MAX so the endless deep can't overflow to inf.
G.hardCache, G.wornCache = {}, {}
function G.hardness(L)
    local h = G.hardCache[L]
    if h then return h end
    h = 1
    for n = T.strataFrom, L - 1 do
        h = min(HP_MAX, h * guardianInfo(n).hpBlocks / (1.1 * T.strataGuard))
    end
    G.hardCache[L] = h
    return h
end
-- Worn Shafts (pacing-fixes.md): rock an earlier, finished expedition already dug (depth <=
-- db.wornTo) is worn - each stratum above it counts at most x wornJ. Block HP and ore both use
-- it (ore per HP unchanged; only the descent is faster). Guardians never wear.
function G.wornHardness(L)
    local h = G.wornCache[L]
    if h then return h end
    h = 1
    for n = T.strataFrom, L - 1 do
        h = min(HP_MAX, h * min(guardianInfo(n).hpBlocks / (1.1 * T.strataGuard), T.wornJ))
    end
    G.wornCache[L] = h
    return h
end
-- Rock at depth d is worn (db.wornTo only changes on Resurface, so block HP never shifts mid-run).
function G.isWorn(d) return d <= (tonumber(db.wornTo) or 0) end
-- The hardness a mined block at depth d has; fresh = true: the true one (Guardians, kill ore, rubble, Tributes).
function G.hardAt(d, fresh)
    local L = G.layerOf(d)
    if not fresh and G.isWorn(d) then return G.wornHardness(L) end
    return G.hardness(L)
end
-- "2,500" for small multipliers, the usual short form (227.27K, 1.88B...) for big ones.
function G.multText(x)
    if x >= 1e6 then return fmt(x) end
    local s = tostring(floor(x + 0.5))
    while true do
        local k
        s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if k == 0 then return s end
    end
end
-- The Guardian whose broken seal sits right above layer L (nil above the first hardened layer).
function G.strataGuardian(L)
    if L - 1 >= T.strataFrom and G.hardness(L) > 1 then return guardianInfo(L - 1) end
end
local function guardianHP(n) return min(HP_MAX, blockHP(n * T.tierSize, true) * guardianInfo(n).hpBlocks) end
-- Seconds an encounter with Guardian n lasts (Miner's Lantern and Bestial Wrath add to it),
-- and the Lantern's part of it.
function G.lanternBonus() return T.lanternTime * gl("lantern") end
function G.encounterTime(n)
    return T.gTimeBase + T.gTimePer * min(n, #GUARDIANS) + G.lanternBonus() + T.oldFoesTime * tr("oldFoes")
end
-- Seconds left in the current encounter.
function G.timeLeft()
    if db.kind ~= "guardian" or not db.guardian then return 0 end
    return max(0, G.encounterTime(db.guardian) - db.gFight.t)
end
-- The depth the fight counts as: a Guardian is always fought at its own depth 25n, whatever
-- depth you summoned it at (its rubble and Cold Blood/Survey ore too).
local function fightDepth()
    if db.kind == "guardian" and db.guardian then return db.guardian * T.tierSize end
    return G.workDepth()
end
-- Healing per second right now (nothing during a Thunder Clap or grenade pause). Guardians
-- don't tire: the encounter timer bounds the fight instead.
local function guardianRegen()
    local g = currentGuardian()
    if not g or slamPause > 0 or R.grenadePause > 0 or G.staggered() then return 0 end
    local r = g.regen * db.maxHP * (1 - 0.20 * tr("sunder"))
    if deepWoundsT > 0 then r = r * (1 - 0.15 * tr("deepWounds")) end
    return r
end
local function guardianDamageMult(fromDrill)
    local m = (1 + 0.25 * tr("huntersMark")) * G.grenadeMult()
    if G.staggered() then m = m * T.gStaggerMult end -- Stagger: it takes more from everything
    if db.hp / db.maxHP < T.executeAt then m = m * (1 + 0.40 * tr("execute")) end
    if fromDrill then m = m * (1 + 0.50 * tr("siegeEngine")) end
    return m
end

-- One encounter: fight time, lowest HP fraction, rubble taken (in normal blocks), seconds spent
-- losing, seconds without progress (still) since the low mark, smoothed damage/heal ratio,
-- whether the stuck banner was shown, and whether the Land Mines have had their go.
local function freshFight()
    return { t = 0, best = 1, rubble = 0, stuck = false, losing = 0, still = 0, mark = 1, ratio = 0, warned = false,
             mined = false, staggerT = 0 }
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

-- ORECHIP (miner-level.md): the share of the current block's ore already paid as damage landed
-- (0-1). Saved as db.chip, and with the block in db.stash / db.frontierBlock.
function G.chipped()
    local c = tonumber(db.chip) or 0
    if c ~= c then return 0 end -- NaN
    return max(0, min(1, c))
end

local function newBlock()
    local d = G.workDepth()
    local layer = layerFor(d)
    local kind, hp = "normal", blockHP(d)
    -- Guardians never appear here any more: they are summoned (G.summon).
    db.guardian, db.gem, db.stash = nil, nil, nil
    -- Parked or at a seal, depth never changes, so the depth rule would make every block at
    -- 50/100/150 Ooze: every 10th block broken there owes an Ooze vein instead (db.oozeOwed, a
    -- flag rather than a count, so riding the lift back and forth can neither dodge nor reroll it).
    local ooze
    if G.held() then ooze = db.oozeOwed == true
    else ooze = d % T.oozeEvery == 0 end
    if ooze then kind, hp = "ooze", hp * T.oozeHP
    elseif layer.rare and random() < rareChance() then kind, hp = "rare", hp * T.rareHP
    elseif random() < gemChance() then kind = "gem"; db.gem = layer.gems[random(#layer.gems)] end
    db.kind, db.maxHP, db.hp, db.chip = kind, hp, hp, 0
    db.gFight = freshFight()
    R.grenadeAcc = 0
    resetWindow()
    db.blockVersion = BLOCK_VERSION
    blockSerial = blockSerial + 1
end

local function oreMult()
    return fortuneMult() * shardMult() * levelMult() * (1 + 0.30 * tr("richVeins")) * loreMult() * trophyMult() * satchelMult()
        * momentumMult()
end
-- Hardened rock is richer too, by the same factor as its HP (G.hardAt: worn or true; fresh = true
-- for Guardian ore, rubble and Tributes).
local function blockReward(d, kind, fresh)
    local r = T.oreBase * T.oreGrowth ^ (d - 1) * G.hardAt(d, fresh) * oreMult()
    if kind == "ooze" then r = r * (T.oozeOre + 10 * tr("thickOoze"))
    elseif kind == "rare" then r = r * T.rareOre
    elseif kind == "gem" then r = r * (T.gemOre + 25 * tr("deepPockets")) end
    return min(HP_MAX, r)
end
-- Hard Going: deep rock your damage can't keep up with pays less block ore. tB = seconds a
-- normal block at depth d takes; past hgRef the ore shrinks. dps = nil: the live rate (drill with
-- the travel bonus + the last hgWindow s of clicks and blasts). Not applied to damage, Guardian
-- ore, rubble or Tributes. The tooltip uses the same functions, so it can't disagree.
function G.liveDPS() return drillDPS() * travelMult() + G.clickDPS() end
function G.hardGoing(d, dps)
    if not T.hardGoingOn then return 1 end
    dps = dps or G.liveDPS()
    if dps <= 0 then return 1 end
    local tB = blockHP(d) / dps
    return min(1, (T.hgRef / tB) ^ T.hgExp)
end
-- Expected ore per second from normal blocks at depth d.
function G.oreRate(d, dps)
    dps = dps or G.liveDPS()
    return dps / blockHP(d) * blockReward(d, "normal") * G.hardGoing(d, dps)
end
local function killOre(d)
    return (T.gOreBlocks + 50 * tr("bounty")) * blockReward(d, "normal", true) * (1 + 0.40 * tr("trophyHunter"))
end
local function xpMult() return (travelMult() > 1) and (1 + 0.15 * tr("pathfinder")) or 1 end
local function guardianXP(d) return T.xpGuardian * blockXP(d) * (1 + 0.40 * tr("trophyHunter")) * xpMult() end
local XP_KIND = { ooze = T.xpOoze, rare = T.xpRare, gem = T.xpGem }
local function blockXPFor(d, kind) return blockXP(d) * (XP_KIND[kind] or 1) * (1 + 0.20 * tr("geologist")) * xpMult() end

-- What the current block looks like: name, icon, and an optional green ooze tint.
local function blockLook()
    local g = currentGuardian()
    if g then return "|cffff5050" .. g.label .. "|r", SKULL end
    local layer, extra = layerFor(G.workDepth())
    local vein = layer.vein .. (extra > 0 and (" +" .. extra) or "")
    local wd = G.workDepth()
    local h = G.hardness(G.layerOf(wd))
    if h > 1 then
        if G.isWorn(wd) then
            vein = vein .. (" |cffb0a090- worn x%s|r"):format(G.multText(G.wornHardness(G.layerOf(wd))))
        else
            vein = vein .. (" |cffb0a090- hardened x%s|r"):format(G.multText(h))
        end
    end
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
    local layer = layerFor(G.workDepth())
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

-- Capped far below inf: the hardened endless deep pays up to HP_MAX ore a block.
local function addOre(n)
    if n ~= n then return end -- NaN: math.min would turn it into the cap
    db.ore = min(HP_MAX * 1e6, db.ore + n)
    db.totalOre = min(HP_MAX * 1e6, db.totalOre + n)
end

-- Gadget schematics: learned on a Guardian's first kill and kept for good (db.schematics).
-- announce = false fills them in quietly (loading a save).
local function checkUnlocks(announce)
    for _, u in ipairs(GADGETS) do
        if not db.schematics[u.key] and guardianKills(u.unlock.guardian) > 0 then
            db.schematics[u.key] = true
            if announce and onGadgetUnlocked then onGadgetUnlocked(u) end
        end
    end
end

-- XP past the expedition cap isn't banked (miner-level.md). Cheap when capped: seal training
-- calls this every frame.
local function addXP(x)
    if x ~= x or x <= 0 then return end -- NaN or nothing
    local cap = G.capXP()
    if db.xp >= cap then return end
    local before = levelFor(db.xp)
    db.xp = min(db.xp + x, cap)
    local after = levelFor(db.xp)
    if after > before then
        db.bestLevel = max(db.bestLevel, after)
        if onLevelUp then onLevelUp(after, db.xp >= cap) end
        checkUnlocks(true)
    end
end
-- n normal blocks at depth d paid at once (seal overflow; n can be fractional with seal pay): their
-- ore only, one multiplication. The seal face pays no per-block XP (miner-level.md): it trains over
-- time instead (G.sealTrainRate).
function G.payBlocks(d, n)
    local ore = n * blockReward(d, "normal") * G.hardGoing(d)
    if ore == ore and ore > 0 then addOre(ore) end -- NaN or nothing: no pay
end
-- Seal training: XP per second while working the seal face (not parked, no fight, not in the
-- lift cage). The same for everyone, whatever the power or frame rate. 0 when it doesn't apply.
function G.sealTrainRate()
    if db.liftAt or db.kind == "guardian" or G.rideT > 0 or not G.atSeal() then return 0 end
    return T.sealTrainXP * blockXPFor(db.depth, "normal")
end

--------------------------------------------------------------------
-- Summoning. A Guardian is beaten for good (account-wide) once it has been slain; the next one
-- is the lowest unbeaten n, summonable once the run has reached its depth. The block in front
-- of you waits in db.stash and comes back after the encounter. Each encounter is timed; HP
-- (db.gHP) and rubble taken (db.gRubble) are kept per Guardian until you Resurface.
--------------------------------------------------------------------
function G.nextGuardian()
    local n = 1
    while guardianKills(n) > 0 do n = n + 1 end
    return n
end
function G.summonDepth(n) return (n or G.nextGuardian()) * T.tierSize end
-- Seconds until Guardian n can be summoned again after a timeout (0 = now).
function G.regroupLeft(n)
    local r = db.gRegroupUntil
    if type(r) == "table" and r.n == (n or G.nextGuardian()) and type(r.t) == "number" then return max(0, r.t) end
    return 0
end
-- "The deep stirs" (guardian-pacing.md): after a first kill ever of a Guardian n >= wakeFrom this
-- run (db.runFirst), the next unbeaten one sleeps until you Resurface. Its seal stays closed and
-- it can't be summoned, but its seal face can still be worked. One new Guardian per expedition.
function G.asleep() return db.runFirst ~= nil end
function G.canSummon()
    return db.kind ~= "guardian" and not G.asleep() and db.runBest >= G.summonDepth() and G.regroupLeft() <= 0
end
-- HP fraction Guardian n has been worn down to this run.
function G.savedHP(n)
    local v = db.gHP[n]
    return type(v) == "number" and max(0, min(1, v)) or 1
end
-- Gyrochronatoms: banked at once (account-wide), counted in the lifetime total too.
function G.addGyros(n)
    db.gyros = db.gyros + n
    db.gyrosEarned = db.gyrosEarned + n
end
-- Gyrochronatoms for the first kill ever of Guardian n.
function G.firstGyros(n) return n > #GUARDIANS and T.gyroFirstEndless or (T.gyroFirst[n] or 0) end
-- Talent points for the first kill ever of Guardian n.
function G.firstPoints(n) return n > #GUARDIANS and T.tpFirstEndless or (T.tpFirst[n] or 0) end
-- Whether a Tribute of Guardian n would bank a Trophy now.
function G.trophyOK(n) return n >= T.trophyFrom and db.trophyPending < T.trophyCap end
function G.inRunSlain(n)
    for _, m in ipairs(db.runSlain) do if m == n then return true end end
    return false
end
function G.tributeOre(n)
    return T.tributeOre * killOre(n * T.tierSize) * (1 + T.oldFoesOre * tr("oldFoes"))
end
-- Guardian's Tribute: a beaten Guardian n bows out the first time this run you pass its depth.
-- Half a kill's ore, full XP, +1 Momentum, and a Trophy under the usual rule. No fight.
function G.tribute(n)
    if guardianKills(n) == 0 or G.inRunSlain(n) then return end
    local ore = G.tributeOre(n)
    addXP(guardianXP(n * T.tierSize))
    local trophy = false
    if G.trophyOK(n) then
        db.trophyPending = db.trophyPending + 1
        trophy = true
    end
    tinsert(db.runSlain, n)
    addOre(ore)
    G.addGyros(T.gyroTribute)
    if G.onTribute then G.onTribute(guardianInfo(n), ore, trophy, T.gyroTribute) end
end

-- Puts the stashed block back (or rolls a fresh one if there is none).
function G.restoreStash()
    local s = db.stash
    if type(s) ~= "table" or type(s.maxHP) ~= "number" then newBlock(); return end
    db.kind, db.hp, db.maxHP, db.gem = s.kind or "normal", s.hp or s.maxHP, s.maxHP, s.gem
    db.chip = tonumber(s.chip) or 0
    db.guardian, db.stash = nil, nil
    db.gFight = freshFight()
    R.grenadeAcc = 0
    resetWindow()
    blockSerial = blockSerial + 1
end

function G.summon(auto)
    if not G.canSummon() then return end
    if db.liftAt then G.liftTo(nil, true) end -- parked: ride down to the frontier first (no ride)
    local n = G.nextGuardian()
    db.stash = { kind = db.kind, hp = db.hp, maxHP = db.maxHP, gem = db.gem, chip = G.chipped() }
    local maxHP = guardianHP(n)
    local frac = G.savedHP(n)
    db.kind, db.guardian, db.gem, db.maxHP, db.hp = "guardian", n, nil, maxHP, frac * maxHP
    db.chip = 0 -- the block's chip waits in the stash; Guardians don't chip (rubble instead)
    db.gFight = freshFight() -- mined = false: stocked Land Mines go off on the next tick
    db.gFight.best, db.gFight.mark = frac, frac
    db.gFight.start, db.gFight.auto = frac, auto and true or nil
    G.markStaggerLines(n, frac)
    db.gFight.rubble = min(T.gRubbleCap, tonumber(db.gRubble[n]) or 0) -- the cap is per Guardian per run
    db.summonSeen = n        -- stops the Summon button glowing
    R.grenadeAcc = 0
    resetWindow()
    blockSerial = blockSerial + 1
    return guardianInfo(n)
end

-- The encounter ends without a kill: its HP and rubble are kept for the run (no healing in
-- between), and the block you were mining comes back. timedOut starts the regroup cooldown.
-- Returns the Guardian and the HP fraction it kept.
function G.endEncounter(timedOut)
    if db.kind ~= "guardian" or not db.guardian then return end
    local n = db.guardian
    local g = guardianInfo(n)
    local frac = max(0, min(1, db.hp / db.maxHP))
    db.gHP[n] = frac
    db.gRubble[n] = db.gFight.rubble
    if timedOut then db.gRegroupUntil = { n = n, t = T.gRegroup } end
    -- Auto-Summon waits: gAutoWait after a hopeless timeout (damage/heal < gAutoHopeless) or a
    -- retreat (you chose to leave), otherwise only the regroup cooldown.
    local fight = db.gFight
    G.lastTry = { n = n, from = tonumber(fight.start) or 1, to = frac, auto = fight.auto }
    if not timedOut or (g.regen > 0 and (fight.ratio or 0) < T.gAutoHopeless) then G.autoWait = T.gAutoWait else G.autoWait = 0 end
    G.restoreStash()
    return g, frac
end
-- Retreat: the Guardian leaves, keeping the HP you took off it. No cooldown.
function G.retreat() return G.endEncounter(false) end

-- Rides the lift to stop d (nil = the frontier). Returns true if it moved, or false and why.
-- Riding up saves the frontier block exactly; riding down restores it. A parked block's
-- progress is lost when you leave (that also stops save-scumming gem rolls).
function G.liftTo(d, quiet)
    if db.kind == "guardian" then return false, "Finish the fight or /dig retreat first." end
    if d ~= nil and not G.isStop(d) then return false, ("Depth %s is not a lift stop."):format(tostring(d)) end
    if d == db.liftAt then return false, d and ("You're already at depth %d."):format(d) or "You're already at the deepest depth." end
    local from = G.workDepth()
    if not db.liftAt then
        db.frontierBlock = { kind = db.kind, hp = db.hp, maxHP = db.maxHP, gem = db.gem, chip = G.chipped() }
    end
    db.liftAt = d
    R.igniteLeft, R.igniteT = 0, 0 -- no burn carries across the ride
    if d then
        newBlock()
    else
        G.restoreFrontier()
    end
    if quiet then
        G.rideT = 0
        if G.onRide then G.onRide(from, G.workDepth(), true) end
    else
        G.rideT = T.liftRide
        if G.onRide then G.onRide(from, G.workDepth()) end
    end
    return true
end
-- Puts the saved frontier block back (or rolls a fresh one).
function G.restoreFrontier()
    local s = db.frontierBlock
    db.frontierBlock = nil
    local ok = type(s) == "table" and type(s.maxHP) == "number" and s.maxHP > 0 and s.maxHP < math.huge
        and type(s.hp) == "number" and s.hp > 0 and s.hp <= s.maxHP
        and (s.kind == "normal" or s.kind == "ooze" or s.kind == "rare" or s.kind == "gem")
        and (s.kind ~= "gem" or GEMS[s.gem] ~= nil)
    newBlock() -- resets the fight state and bumps the serial
    if ok then
        db.kind, db.hp, db.maxHP, db.gem = s.kind, s.hp, s.maxHP, s.kind == "gem" and s.gem or nil
        db.chip = tonumber(s.chip) or 0
    end
end
-- Previous stop above where you are, and the next one below (nil = the frontier).
function G.liftUpTarget()
    local wd, best = G.workDepth(), nil
    for _, d in ipairs(G.liftStops()) do if d < wd then best = d end end
    return best
end
function G.liftDownTarget()
    if not db.liftAt then return nil, false end
    for _, d in ipairs(G.liftStops()) do if d > db.liftAt then return d, true end end
    return nil, true
end

-- oreMul: extra ore (a Land Mine on an Ooze vein). how: nil, "mine" or "seaforium" (for the scene).
local function breakBlock(oreMul, how)
    local d, kind = db.depth, db.kind
    if kind == "guardian" then
        -- Paid as at the Guardian's own depth. Depth doesn't go up: the stashed block comes back.
        local n = db.guardian
        local gd = n * T.tierSize
        local reward = killOre(gd)
        addXP(guardianXP(gd))
        local rec = db.guardians[n]
        if not rec then rec = { kills = 0 }; db.guardians[n] = rec end
        local kill = { n = n, first = rec.kills == 0 }
        -- Slain at its own seal: the shaft opens (checked before the kill moves the seal down).
        local opens = kill.first and G.atSeal() and db.depth == gd
        rec.kills = rec.kills + 1
        if kill.first then
            -- the cap rises at once (slainCount counts this kill now); shown on the kill banner
            kill.capFrom, kill.capTo = G.levelCap() - T.lvlCapPerKill, G.levelCap()
            db.runNewKills = (tonumber(db.runNewKills) or 0) + 1
            kill.points = G.firstPoints(n)
            db.tpPending = db.tpPending + kill.points
            kill.gyros = G.firstGyros(n)
            G.addGyros(kill.gyros)
        elseif G.trophyOK(n) then
            db.trophyPending = db.trophyPending + 1
            kill.trophy = true
        end
        -- The deep stirs: the first new Guardian (n >= wakeFrom) this run puts the next one to sleep.
        if kill.first and n >= T.wakeFrom and not G.asleep() then
            db.runFirst = n
            kill.wakes = G.nextGuardian() -- the one now sleeping (this kill is already counted)
        end
        db.runKills = db.runKills + 1
        db.gHP[n], db.gRubble[n], db.gStagger[n] = nil, nil, nil
        if type(db.gRegroupUntil) == "table" and db.gRegroupUntil.n == n then db.gRegroupUntil = nil end
        tinsert(db.runSlain, n)
        addOre(reward)
        if opens then
            -- The seal breaks: the next block is the first one below it (the seal block is gone).
            db.stash = nil
            db.depth = gd + 1
            db.best = max(db.best, db.depth)
            db.runBest = max(db.runBest, db.depth)
            db.liftBlocks, db.oozeOwed = 0, false
            newBlock()
            kill.sealBroken = true
            kill.hardness = G.hardness(G.layerOf(db.depth)) -- of the stratum it opens (1 = not hardened)
        else
            G.restoreStash()
        end
        G.autoWait = 0
        if onBreak then onBreak(reward, kind, kill, how) end
        checkUnlocks(true)
        return
    end
    if db.liftAt then d = db.liftAt end
    -- ORECHIP: db.chip of this block's ore was already paid as the damage landed; the break pays
    -- the rest. The floating number still shows the whole block (reward).
    local whole = blockReward(d, kind) * G.hardGoing(d)
    local reward = whole * (oreMul or 1)
    local paid = whole * max(0, (oreMul or 1) - G.chipped())
    -- Gems are collected from now on even before the Jeweler's Satchel is learned.
    if kind == "gem" and db.gem then db.gemsFound[db.gem] = true end
    if db.liftAt then
        -- Parked: the lift holds you at the stop. No XP, no depth, no Tributes, no summon news.
        addOre(paid)
        G.heldBreak(kind)
        newBlock()
        if onBreak then onBreak(reward, kind, nil, how) end
        if how ~= "seaforium" and random() < G.seaforiumChance() then breakBlock(nil, "seaforium") end
        return
    end
    addOre(paid)
    if G.atSeal() then
        -- Working the seal face: full ore, but the frontier stays and there is no per-block XP
        -- (seal training pays XP over time instead). No Seaforium chain.
        G.heldBreak(kind)
        newBlock()
        if onBreak then onBreak(reward, kind, nil, how) end
        checkUnlocks(true)
        return "seal"
    end
    addXP(blockXPFor(d, kind))
    db.depth = d + 1
    db.best = max(db.best, db.depth)
    db.runBest = max(db.runBest, db.depth)
    newBlock()
    if onBreak then onBreak(reward, kind, nil, how) end
    checkUnlocks(true)
    -- Passing a beaten Guardian's depth: it pays its Tribute (once per run).
    if d % T.tierSize == 0 then G.tribute(d / T.tierSize) end
    -- The next Guardian can be summoned now: say so once per Guardian per run.
    local n = G.nextGuardian()
    if db.runBest >= G.summonDepth(n) and (db.summonReady or 0) < n and not G.asleep() then
        db.summonReady = n
        if onSummonReady then onSummonReady(guardianInfo(n)) end
    end
    -- Seaforium Charge: the next block blows open too. Never a Guardian, never a chain.
    if how ~= "seaforium" and db.kind ~= "guardian" and random() < G.seaforiumChance() then
        breakBlock(nil, "seaforium")
    end
end

-- Damage to a Guardian also scavenges some ore, up to gRubbleCap normal blocks per Guardian per run.
local function addRubble(dmg)
    local fight = db.gFight
    if fight.rubble >= T.gRubbleCap then return end
    local d = fightDepth()
    -- true hardness: a Guardian's rubble doesn't wear
    local blocks = min(dmg / blockHP(d, true) * T.gRubble, T.gRubbleCap - fight.rubble)
    fight.rubble = fight.rubble + blocks
    local ore = blocks * blockReward(d, "normal", true)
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

-- amount is raw damage; talents scale it per block (Guardians, Reinforced Bit, Master of
-- Elements), and whatever is left after a break carries on into the next block.
-- source: "click", "drill", "blast" (Dynamite, Sheep) or "burn" (Ignite).
-- maxBreaks caps how many blocks one hit can break: blasts break the block plus one more
-- (Pyroblast: three more), burns never carry over. A blast that kills a Guardian stops there.
-- gMod scales the hit only against a Guardian (T.gClickMult for your clicks, T.gDrillFrac
-- for the drill and Sheep); overkill that carries into the next block is unscaled again.
local function dealDamage(amount, source, maxBreaks, gMod)
    if G.rideT > 0 then return 0 end -- in the lift cage: nothing lands, nothing carries over
    if source ~= "drill" and amount > 0 then G.hgAdd(amount) end -- live click DPS for Hard Going
    maxBreaks = maxBreaks or 25
    local breaks = 0
    while amount > 0 and breaks < maxBreaks do
        local guardian = db.kind == "guardian"
        local mult = 1
        if guardian then mult = guardianDamageMult(source == "drill") * (gMod or 1)
        elseif db.kind == "ooze" or db.kind == "rare" then
            if source == "drill" then mult = 1 + 0.40 * tr("reinforcedBit")
            elseif source == "blast" then mult = 1 + T.masterElements * tr("masterElements") end
        end
        local dmg = amount * mult
        if dmg >= db.hp then
            amount = amount - db.hp / mult
            if guardian then guardianHit(db.hp) end
            local at = breakBlock()
            breaks = breaks + 1
            if guardian and source == "blast" then amount = 0 end
            if at == "seal" then
                -- Overkill doesn't carry past the seal, but it isn't wasted either: it is paid as
                -- seal-face ore by damage (G.sealOverflow; no XP), so a big hit or a low frame rate
                -- doesn't cap income at the seal.
                G.sealOverflow(amount, maxBreaks - breaks)
                amount = 0
            end
            -- Sweeping Strikes: a click's overkill hits the next block harder.
            if source == "click" then amount = amount * (1 + T.sweepingCarry * tr("sweeping")) end
        else
            db.hp = db.hp - dmg
            if guardian then
                guardianHit(dmg)
            elseif db.maxHP > 0 then
                -- ORECHIP: the block's ore trickles in as the damage lands (the break pays the
                -- rest), so rock that's too hard is slow depth, never zero income.
                local frac = min(dmg / db.maxHP, 1 - G.chipped())
                if frac > 0 then
                    local wd = G.workDepth()
                    db.chip = G.chipped() + frac
                    addOre(frac * blockReward(wd, db.kind) * G.hardGoing(wd))
                end
            end
            amount = 0
        end
    end
    return breaks
end

-- Mage talents on a blast: Fire Power, Combustion crits and every 10th blast a Pyroblast.
-- Returns the damage, whether it crit, and whether it was a Pyroblast.
local function blastPower(dmg)
    dmg = dmg * (1 + T.firePower * tr("firePower"))
    local crit = false
    if tr("combustion") > 0 then -- one rank: blasts always crit
        dmg, crit = dmg * critMultiplier(), true
    end
    local pyro = false
    if tr("pyroblast") > 0 then
        db.procs.blast = db.procs.blast + 1
        if db.procs.blast % T.pyroEvery == 0 then dmg, pyro = dmg * T.pyroMult, true end
    end
    return dmg, crit, pyro
end
-- Deals a blast (already through blastPower). already = damage of it that has landed (the
-- click a stick of Dynamite rides on). Ignite turns part of the whole blast into a burn.
local function dealBlast(dmg, pyro, already, gMod)
    dealDamage(dmg - (already or 0), "blast", pyro and (1 + T.pyroBlocks) or 2, gMod)
    if tr("ignite") > 0 then
        R.igniteLeft = R.igniteLeft + T.igniteFrac * tr("ignite") * dmg
        R.igniteT = T.igniteTime
    end
end

-- Cold Blood's ore: a Gem Pocket's worth. During a Guardian fight it shares the rubble cap
-- (like the Survey Cache), so crits can't farm ore at a wall.
local function coldBloodOre()
    local blocks = T.gemOre
    if db.kind == "guardian" then
        blocks = min(blocks, max(0, T.gRubbleCap - db.gFight.rubble))
        db.gFight.rubble = db.gFight.rubble + blocks
    end
    local ore = blocks * blockReward(fightDepth(), "normal", db.kind == "guardian") -- vs a Guardian: rubble, true hardness
    addOre(ore)
    return ore
end

-- One hit of the pick. auto = the Mechanical Dragonling's hit: a fraction of a click, which
-- can crit and throw Dynamite but doesn't build Flurry, Thunder Clap or Recklessness.
-- Returns a table: dmg, crit, slam, boom (Dynamite damage), pyro, cold (Cold Blood ore), reckless.
local function mineClick(auto)
    local hit = {}
    local dmg
    if auto then
        dmg = clickDamage() * G.dragonFrac()
    else
        if tr("rhythm") > 0 then
            if clock - lastClick <= T.rhythmWindow then rhythmStacks = min(T.rhythmMax, rhythmStacks + 1) else rhythmStacks = 0 end
        end
        lastClick = clock
        dmg = clickDamage() * (1 + 0.025 * tr("rhythm") * rhythmStacks)
        -- Recklessness: the first click after the cooldown starts it.
        if tr("recklessness") > 0 and R.recklessT <= 0 and clock - R.recklessLast >= T.recklessEvery then
            R.recklessT, R.recklessLast, hit.reckless = T.recklessTime, clock, true
        end
    end
    local crit = (not auto and R.recklessT > 0) or random() < critChance()
    if crit then
        dmg = dmg * critMultiplier()
        if random() < 0.20 * tr("overpower") then dmg = dmg * 2 end
        if db.kind == "guardian" and tr("deepWounds") > 0 then deepWoundsT = T.deepWoundsTime end
        if tr("coldBlood") > 0 then
            db.procs.crit = db.procs.crit + 1
            if db.procs.crit % T.coldBloodEvery == 0 then
                dmg = dmg * T.coldBloodMult
                hit.cold = coldBloodOre()
            end
        end
    end
    if not auto and tr("seismicSlam") > 0 then
        slamCharge = slamCharge + 1
        if slamCharge >= T.slamEvery then
            slamCharge, hit.slam = 0, true
            dmg = dmg * T.slamMult
            slamPause = T.slamPause
        end
    end
    local boom = random() < G.dynChance()
    local gMod = not auto and T.gClickMult or nil
    dealDamage(dmg, "click", nil, gMod)
    if boom then
        db.procs.dyn = db.procs.dyn + 1
        hit.boom, hit.boomCrit, hit.pyro = blastPower(dmg * G.dynMult())
        dealBlast(hit.boom, hit.pyro, dmg, gMod)
    end
    hit.dmg, hit.crit = dmg, crit
    return hit
end

-- Land Mines, called by the game loop. An Ooze vein gets one mine; a Guardian gets them all,
-- once, when it's summoned (mines armed during the fight wait for the next one).
local function useMines()
    if db.kind == "guardian" and not db.gFight.mined then
        db.gFight.mined = true
        local n = db.mines
        if n <= 0 or gl("landmine") <= 0 then return end
        db.mines = 0
        local dmg = G.mineGuardFrac(n) * db.maxHP
        fx("mines", n, true, n)
        -- The opener counts as rubble damage but stays out of the 5 s fight window, and the
        -- fight starts from the HP it leaves (so it doesn't read as progress for the stuck test).
        if dmg >= db.hp then
            addRubble(db.hp)
            breakBlock()
        else
            db.hp = db.hp - dmg
            addRubble(dmg)
            local frac = db.hp / db.maxHP
            db.gFight.best, db.gFight.mark = frac, frac
        end
    elseif db.kind == "ooze" and db.mines > 0 and gl("landmine") > 0 then
        fx("mines", 1, false, db.mines) -- stock before this one is used
        db.mines = db.mines - 1
        breakBlock(1 + T.mineOozeOre * gl("landmine"), "mine")
    end
end

-- Timed gadgets and talents, called by the game loop every frame.
local function updateGadgets(dt)
    -- Land Mines arm up to the stock cap
    local cap = G.mineCap()
    if cap > 0 and db.mines < cap then
        db.mineTimer = db.mineTimer + dt
        local arm = G.mineArmTime()
        if db.mineTimer >= arm then
            db.mineTimer = db.mineTimer - arm
            db.mines = db.mines + 1
        end
    else
        db.mineTimer = 0
    end
    if G.rideT > 0 then -- in the lift cage: Sheep, Dragonling, grenades and burns wait too
        if R.recklessT > 0 then R.recklessT = R.recklessT - dt end
        return
    end
    useMines()
    -- Explosive Sheep: it walks in for a moment, then goes off
    if gl("sheep") > 0 then
        if R.sheepFuse then
            R.sheepFuse = R.sheepFuse - dt
            if R.sheepFuse <= 0 then
                R.sheepFuse = nil
                local raw = G.sheepPower() * drillDPS() * travelMult()
                if raw > 0 then
                    db.procs.sheep = db.procs.sheep + 1
                    local dmg, crit, pyro = blastPower(raw)
                    dealBlast(dmg, pyro, nil, T.gDrillFrac)
                    fx("sheepBoom", dmg, crit, pyro)
                end
            end
        else
            R.sheepAcc = R.sheepAcc + dt
            if R.sheepAcc >= G.sheepEvery() then
                R.sheepAcc, R.sheepFuse = 0, T.sheepWalk
                fx("sheep", T.sheepWalk)
            end
        end
    end
    -- Mechanical Dragonling
    if gl("dragonling") > 0 then
        R.dragonAcc = R.dragonAcc + dt * T.dragonRate
        if R.dragonAcc >= 1 then
            R.dragonAcc = R.dragonAcc - 1
            fx("dragon", mineClick(true))
        end
    end
    -- Grenade: every few seconds of a Guardian fight its healing stops for a moment
    if R.grenadePause > 0 then R.grenadePause = R.grenadePause - dt end
    if db.kind == "guardian" and gl("grenade") >= T.grenadeFrom then
        R.grenadeAcc = R.grenadeAcc + dt
        if R.grenadeAcc >= T.grenadeEvery then
            R.grenadeAcc, R.grenadePause = 0, T.grenadePause
            fx("grenade")
        end
    end
    -- Ignite burns down whatever is in front of the pick; it never carries over
    if R.igniteT > 0 then
        local burn = R.igniteLeft * min(1, dt / R.igniteT)
        R.igniteT = R.igniteT - dt
        if R.igniteT <= 0 then burn, R.igniteT = R.igniteLeft, 0 end
        R.igniteLeft = R.igniteLeft - burn
        if burn > 0 then dealDamage(burn, "burn", 1) end
    end
    if R.recklessT > 0 then R.recklessT = R.recklessT - dt end
end

local function buy(u, buyMax, limit)
    limit = limit or (buyMax and 1000 or 1)
    local bought = 0
    repeat
        if isMaxed(u) or isLocked(u) then break end
        local c = upgradeCost(u)
        if u.gadget then
            if db.gyros < c then break end
            db.gyros = db.gyros - c
            db.gadgets[u.key] = gl(u.key) + 1
        else
            if db.ore < c then break end
            db.ore = db.ore - c
            db.lv[u.key] = db.lv[u.key] + 1
        end
        bought = bought + 1
    until bought >= limit
    return bought
end

-- Buy-amount selector: how many levels one click buys (0 = as many as you can afford).
local BUY_AMOUNTS = { 1, 5, 10, 50, 0 }
local function buyAmount() return BUY_AMOUNTS[db.buyAmt or 1] or 1 end

-- What a click would buy right now: levels, their total cost, and whether you can afford them.
-- xN buys exactly N (fewer only if the upgrade maxes out first); MAX buys all you can afford.
local function buyPlan(u)
    local want = buyAmount()
    local lvl, total, n = G.lvl(u), 0, 0
    local cap = want == 0 and 1000 or want
    local mult = costMult(u)
    local lcap = levelCap(u)
    local wallet = G.wallet(u)
    while n < cap and not (lcap and lvl >= lcap) do
        local c = u.gadget and u.gyro * (lvl + 1) or floor(u.base * u.growth ^ lvl * mult)
        if want == 0 and total + c > wallet then break end
        total, lvl, n = total + c, lvl + 1, n + 1
    end
    if n == 0 then return 1, upgradeCost(u), false end
    return n, total, total <= wallet and not isLocked(u)
end

-- Totemic Mastery (foreman): the cheapest tool you can afford right now. Gadgets are left to
-- you: they cost Gyrochronatoms, a permanent choice.
local function cheapestUpgrade()
    local best, bestCost
    for _, u in ipairs(UPGRADES) do
        if not u.gadget and not isMaxed(u) then
            local c = upgradeCost(u)
            if c <= db.ore and (not bestCost or c < bestCost) then best, bestCost = u, c end
        end
    end
    return best
end

-- Resurface pay. L = share of a full expedition (runTime / fullRun, max 1); k = the highest
-- Guardian slain this run. Shards come from k and how far into the stratum below it you dug
-- (G.shardParts); Trophies need L = 1.
function G.runShare() return min(1, (db.runTime or 0) / T.fullRun) end
function G.highestSlain()
    local k = 0
    for _, n in ipairs(db.runSlain) do if n > k then k = n end end
    return k
end
-- p: how far into the stratum below Guardian k this run dug (0-1); reaching the next seal counts
-- as shardStrata (half) of a Guardian, the kill pays the other half.
function G.stratumP(k) return max(0, min(1, (db.runBest - T.tierSize * k) / T.tierSize)) end
-- Shards a Resurface pays now, and the split for the panel: from the Guardian alone, and the
-- stratum's extra (total - guardian), with p and k.
function G.shardParts()
    local k, share = G.highestSlain(), G.runShare()
    local p = G.stratumP(k)
    local total = floor((T.shardDepth + (k + T.shardStrata * p) ^ 1.5) * share)
    local base = floor((T.shardDepth + k ^ 1.5) * share)
    return total, base, total - base, p, k
end
local function shardGain() return (G.shardParts()) end
function G.trophyGain() return G.runShare() >= 1 and db.trophyPending or 0 end
-- Talent points paid on Resurface: the banked first-kill points, plus whole sets of Trophies.
function G.tpGain()
    return db.tpPending + floor((db.trophies + G.trophyGain()) / T.trophyPerTP)
end
-- "+7 shards (Hogger 6, stratum 64% +1)": what the Guardian pays and what the stratum below it adds.
function G.shardSplitText()
    local total, base, extra, p, k = G.shardParts()
    local who = k > 0 and (guardianInfo(k).short or guardianInfo(k).name) or "no Guardian"
    if p > 0 and extra > 0 then -- the stratum part only once it adds a shard (no "+0")
        return ("+%d shards (%s %d, stratum %d%% +%d)"):format(total, who, base, floor(p * 100 + 0.5), extra)
    end
    return ("+%d shards (%s %d)"):format(total, who, base)
end
local function canResurface() return db.runBest >= T.resurfaceDepth end
local function canRespec() return db.depth <= T.respecMaxDepth end
-- Gadget refund: free at the surface (this run hasn't gone past respecMaxDepth). Returns every
-- Gyrochronatom spent; levels go back to 0 (the schematics stay).
function G.canRefundGadgets() return db.runBest <= T.respecMaxDepth end
function G.gyrosSpent()
    local s = 0
    for _, u in ipairs(GADGETS) do s = s + u.gyro * gl(u.key) * (gl(u.key) + 1) / 2 end
    return s
end
function G.refundGadgets()
    if not G.canRefundGadgets() then return 0 end
    local s = G.gyrosSpent()
    db.gyros = db.gyros + s
    for _, u in ipairs(GADGETS) do db.gadgets[u.key] = 0 end
    db.mines, db.mineTimer = 0, 0
    return s
end

-- Resolve after this run (pacing-fixes.md), worked out before the run state is cleared: a first
-- kill of n >= wakeFrom this run resets it; a full expedition that reached the wall's seal without
-- one adds a stack. Returns the new value.
function G.resolveAfter()
    local r = tonumber(db.resolve) or 0
    if r ~= r or r < 0 then r = 0 end
    if db.runFirst ~= nil then return 0 end
    if G.runShare() >= 1 and db.runBest >= G.sealDepth() then
        return min(floor(r) + 1, T.resolveGrace + T.resolveMax) -- stored capped: a long stall stays a small number
    end
    return r
end
G.RESOLVE_ICON = "|TInterface\\Icons\\Ability_Warrior_BattleShout:14:14|t"
-- "Resolve 3: +75% damage and ore (until Core Hound falls)" for tooltips; nil without stacks.
function G.resolveText()
    local s = G.resolveStacks()
    if s <= 0 then return nil end
    local g = guardianInfo(G.nextGuardian())
    return ("%s Resolve %d: +%d%% damage and ore %s"):format(G.RESOLVE_ICON, s, floor(T.resolveStep * s * 100 + 0.5),
        db.runFirst ~= nil and "(ends when you Resurface)" or ("(until %s falls)"):format(g.short or g.name))
end
-- The Resurface panel's Resolve line: what this Resurface does to it ("" = nothing to say).
function G.resolvePanelText()
    local now = G.resolveStacks()
    local nextRaw = G.resolveAfter()
    local after = max(0, min(T.resolveMax, floor(nextRaw) - T.resolveGrace))
    local g = guardianInfo(G.nextGuardian())
    local name = g.short or g.name
    if db.runFirst ~= nil then
        return now > 0 and ("%s |cffccccccResolve ends: a new Guardian fell.|r"):format(G.RESOLVE_ICON) or ""
    elseif after > now then
        return ("%s |cffffcc33%s still stands: Resolve +1 for your next expedition (+%d%% damage and ore).|r")
            :format(G.RESOLVE_ICON, name, floor(T.resolveStep * after * 100 + 0.5))
    elseif nextRaw > (tonumber(db.resolve) or 0) then
        return ("%s |cffcccccc%s still stands. If it holds out another full expedition, you gain Resolve.|r"):format(G.RESOLVE_ICON, name)
    end
    return G.resolveText() or ""
end
-- Returns the talent points and shards gained, or nil if you can't Resurface yet.
local function resurface()
    if not canResurface() then return end
    local tp, shards = G.tpGain(), shardGain()
    db.resolve = G.resolveAfter()
    -- Worn Shafts: everything this expedition dug is worn from the next one on.
    db.wornTo = max(tonumber(db.wornTo) or 0, db.runBest)
    G.hardCache, G.wornCache = {}, {}
    db.bestLevel = max(db.bestLevel, G.level())
    db.trophies = (db.trophies + G.trophyGain()) % T.trophyPerTP
    db.tp = db.tp + tp
    db.tpTotal = db.tpTotal + tp
    db.shards = db.shards + shards
    db.resurfaces = db.resurfaces + 1
    db.ore, db.depth, db.runBest, db.xp = 0, 1, 1, 0
    db.tpPending, db.trophyPending, db.runTime, db.runNewKills = 0, 0, 0, 0
    db.summonReady, db.summonSeen = nil, nil
    for k in pairs(db.lv) do db.lv[k] = 0 end -- tools only: gadgets (db.gadgets) are kept
    db.runZones, db.runSlain, db.runKills = {}, {}, 0
    db.gHP, db.gRubble, db.gRegroupUntil = {}, {}, nil -- every Guardian back to full
    db.gStagger, db.runFirst = {}, nil -- Stagger lines again, and the sleeping Guardian wakes
    db.unlocked, db.mines, db.mineTimer = {}, 0, 0
    db.liftAt, db.frontierBlock, db.liftBlocks, G.rideT = nil, nil, 0, 0 -- back on the surface, no lift
    db.oozeOwed, db.sealGrace, G.autoWait = false, false, 0 -- the seals apply from this expedition on
    slamCharge, rhythmStacks, slamPause, deepWoundsT = 0, 0, 0, 0
    R.grenadePause, R.grenadeAcc, R.sheepAcc, R.sheepFuse, R.dragonAcc = 0, 0, 0, nil, 0
    R.recklessT, R.igniteLeft, R.igniteT = 0, 0, 0
    newBlock()
    return tp, shards
end

-- Stagger (guardian-pacing.md): the first time this run a Guardian drops below 66% and 33% HP it
-- reels for gStaggerTime s - no healing, x gStaggerMult damage taken. db.gStagger[n] counts the
-- lines passed, so a line is crossed once per run however many tries it takes. A beat, not a
-- crutch: a fight you can't win still stalls, just a little lower.
function G.staggered()
    return db.kind == "guardian" and type(db.gFight) == "table" and (tonumber(db.gFight.staggerT) or 0) > 0
end
function G.staggerPassed(n) return tonumber(db.gStagger[n]) or 0 end
-- How many Stagger lines lie above HP fraction frac.
function G.staggerLinesAbove(frac)
    local c = 0
    for _, line in ipairs(T.gStaggerAt) do if frac < line then c = c + 1 end end
    return c
end
-- A fight starts or resumes at frac: lines it is already below count as passed (no stagger for
-- them, so a resumed fight can't open with back-to-back staggers).
function G.markStaggerLines(n, frac)
    db.gStagger[n] = max(G.staggerPassed(n), G.staggerLinesAbove(frac))
end
-- At most one stagger per check: one hit that crosses both lines passes both, staggers once.
function G.checkStagger(n, dt)
    local fight = db.gFight
    local left = tonumber(fight.staggerT) or 0
    if left > 0 then
        fight.staggerT = max(0, left - dt)
        -- its healing was paused: keep the 5 s window out of the ratio a while longer
        if fight.staggerT <= 0 then fight.calmAt = fight.t + T.gDpsWindow end
        return
    end
    local now = G.staggerLinesAbove(db.hp / db.maxHP)
    if now > G.staggerPassed(n) then
        db.gStagger[n] = now
        fight.staggerT = T.gStaggerTime
        if G.onStagger then G.onStagger(guardianInfo(n)) end
    end
end

-- Live Guardian fight: Stagger, healing, the damage window, and the stuck test. Called by the game loop.
local function updateGuardian(dt)
    local fight = db.gFight
    local g, n = currentGuardian()
    if not g then return end
    G.checkStagger(n, dt)
    local heals = g.regen > 0 -- one that never heals can always be beaten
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
    -- A Stagger (no healing, x1.5 damage) and the window right after it would flatter the ratio
    -- (the hopeless test, the "+N%" hint) and the losing clock: both hold still until it's over.
    local calm = not G.staggered() and fight.t >= (tonumber(fight.calmAt) or 0)
    -- "you're at 84%": your damage vs its healing, smoothed over ~10 s so Slam bursts don't spike it
    if calm and hps > 0 and fight.t >= T.gDpsWindow then
        local r = dps / hps
        fight.ratio = fight.ratio > 0 and (fight.ratio + (r - fight.ratio) * min(1, dt / 10)) or r
    end
    if calm then
        if dps < hps then fight.losing = fight.losing + dt else fight.losing = 0 end
    end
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
    -- Time's up: it withdraws, keeping its HP for the next try this run.
    if fight.t >= G.encounterTime(n) then
        local wg, frac = G.endEncounter(true)
        if wg and G.onWithdraw then G.onWithdraw(wg, frac, true) end
    end
end
-- "You need about +N% damage" from the smoothed damage/heal ratio (nil if there's no reading).
function G.neededPct(ratio)
    if not ratio or ratio <= 0.05 then return nil end
    return max(1, math.ceil((1 / ratio - 1) * 100))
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
f:SetSize(330, 564) -- 12 px taller for the boss nameplate (name + title) under the HP bar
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
bar:SetPoint("TOP", rock, "BOTTOM", 0, -12) -- clear of the XP bar along the scene's bottom edge
bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
bar:SetStatusBarColor(0.85, 0.25, 0.2)
bar:SetMinMaxValues(0, 1)
bar.bg = bar:CreateTexture(nil, "BACKGROUND")
bar.bg:SetAllPoints()
bar.bg:SetColorTexture(0, 0, 0, 0.5)
bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
bar.text:SetPoint("CENTER")
-- Encounter countdown, beside the HP bar (the line under it is the block name); red under 10 s.
bar.timer = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
bar.timer:SetPoint("LEFT", bar, "RIGHT", 6, 0)

local blockText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
blockText:SetPoint("TOP", bar, "BOTTOM", 0, -5)
blockText:SetWidth(300)
blockText:SetWordWrap(false)

local statText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
statText:SetPoint("TOP", blockText, "BOTTOM", 0, -4)
statText:SetWidth(300)
statText:SetWordWrap(false) -- one line; anything longer is cut with "..."

-- Boss nameplate (guardian-pacing.md), for Guardians from Hogger on: the name in a bigger font
-- with its title under it, and the classic elite dragon left of the HP bar around a skull.
G.bossTitle = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
G.bossTitle:SetPoint("TOP", blockText, "BOTTOM", 0, -1)
G.bossTitle:Hide()
G.elite = CreateFrame("Frame", nil, f)
G.elite:SetSize(46, 40)
G.elite:SetPoint("RIGHT", bar, "LEFT", 4, -2)
G.elite.skull = G.elite:CreateTexture(nil, "ARTWORK")
G.elite.skull:SetSize(22, 22)
G.elite.skull:SetPoint("CENTER", G.elite, "TOPLEFT", 17, -18) -- where the target frame's portrait sits
G.elite.skull:SetTexture(SKULL)
G.elite.dragon = G.elite:CreateTexture(nil, "OVERLAY")
G.elite.dragon:SetAllPoints()
-- The right part of the elite target frame (its portrait ring and the dragon around it):
-- 115 x 100 px of the 256 x 128 texture. Check the crop in game.
G.elite.dragon:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Elite")
G.elite.dragon:SetTexCoord(141 / 256, 1, 0, 100 / 128)
G.elite:Hide()
-- Shows or hides the plate; statText moves under the title line while it's up.
function G.setBossPlate(g, n)
    local on = g ~= nil and n >= T.strataFrom
    if G.bossOn == on and G.bossFor == n then return end
    G.bossOn, G.bossFor = on, n
    blockText:SetFontObject(on and "GameFontNormalLarge" or "GameFontNormal")
    statText:ClearAllPoints()
    if on and g.title then
        G.bossTitle:SetText(g.title)
        G.bossTitle:Show()
        statText:SetPoint("TOP", G.bossTitle, "BOTTOM", 0, -3)
    else
        G.bossTitle:Hide()
        statText:SetPoint("TOP", blockText, "BOTTOM", 0, -4)
    end
    -- the elite art only if this client has it (fallback: none)
    if on and G.eliteOK == nil then
        G.eliteOK = not (GetFileIDFromPath and not usable(GetFileIDFromPath("Interface\\TargetingFrame\\UI-TargetingFrame-Elite")))
    end
    G.elite:SetShown(on and G.eliteOK == true)
end

-- Stagger marks on the HP bar at 66% / 33% (gold once passed this run), and a light that sweeps
-- along the bar while the Guardian is staggered.
bar.ticks = {}
for i, at in ipairs(T.gStaggerAt) do
    local t = bar:CreateTexture(nil, "OVERLAY")
    t:SetSize(2, 14)
    t:SetPoint("CENTER", bar, "LEFT", 220 * at, 0)
    t:Hide()
    bar.ticks[i] = t
end
bar.sweep = bar:CreateTexture(nil, "OVERLAY")
bar.sweep:SetSize(28, 14)
bar.sweep:SetColorTexture(1, 0.9, 0.5, 0.45)
bar.sweep:SetBlendMode("ADD")
bar.sweep:Hide()
bar.sweepT = 0

-- Healing as the Guardian's tooltip shows it (ignores short Thunder Clap and grenade pauses).
local function nominalRegen()
    local g = currentGuardian()
    if not g then return 0 end
    return g.regen * db.maxHP * (1 - 0.20 * tr("sunder"))
end
-- "Schematic: Dynamite" on a Guardian's tooltip, if its first kill teaches one you don't have.
function G.schematicLine(n)
    if guardianKills(n) > 0 then return end
    GameTooltip:AddLine(("First kill: +%d Gyrochronatoms"):format(G.firstGyros(n)), 0.85, 0.7, 0.35)
    for _, u in ipairs(GADGETS) do
        if u.unlock.guardian == n then
            GameTooltip:AddLine("Schematic: " .. upgradeName(u, 0) .. " (gadget, kept for good)", 1, 0.65, 0.2)
        end
    end
end
-- What beating Guardian n pays in points, for tooltips (you only ever fight unbeaten ones).
function G.rewardLine(n)
    local p = G.firstPoints(n)
    if p > 0 then return ("First kill: +%d talent point%s (banked)"):format(p, p > 1 and "s" or ""), 0.2, 1, 0.2 end
    return "First kill: no points (a warm-up)", 0.7, 0.7, 0.7
end
-- Encounter length and the run's wear on Guardian n, for tooltips.
function G.encounterLines(n)
    local lantern = G.lanternBonus()
    GameTooltip:AddDoubleLine("Encounter", ("%d s%s"):format(G.encounterTime(n),
        lantern > 0 and (" (Lantern +%d s)"):format(lantern) or ""), 1, 1, 1, 1, 0.82, 0)
    local frac = G.savedHP(n)
    if frac < 1 then
        GameTooltip:AddLine(("Worn down to %d%% this run"):format(floor(frac * 100 + 0.5)), 1, 0.82, 0)
    end
end
function G.afterLine()
    GameTooltip:AddLine("Once beaten, it stays beaten: from then on it pays a Tribute when you pass its depth (half its ore, its XP, +1 Momentum).",
        0.6, 0.6, 0.6, true)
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
    G.encounterLines(n)
    GameTooltip:AddDoubleLine("Time left", G.clockText(G.timeLeft()), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("Reward", ("%s ore, %s XP"):format(fmt(killOre(fightDepth())), fmt(guardianXP(fightDepth()))),
        1, 1, 1, 1, 0.82, 0)
    GameTooltip:AddLine(G.rewardLine(n))
    G.schematicLine(n)
    GameTooltip:AddLine(("Slayer's Momentum +%d%% damage and ore until you Resurface"):format(floor(T.momentum * 100 + 0.5)),
        0.4, 0.8, 1, true)
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Your clicks", ("%d%% vs Guardians"):format(floor(T.gClickMult * 100 + 0.5)), 1, 1, 1, 0.4, 1, 0.4)
    GameTooltip:AddDoubleLine("Drill and Sheep", ("%d%% vs Guardians - click to fight!"):format(floor(T.gDrillFrac * 100 + 0.5)),
        1, 1, 1, 1, 0.4, 0.4)
    GameTooltip:AddLine("Out-damage its healing before time runs out. When time is up it withdraws, but keeps the HP you took off it until you Resurface (no healing in between). Retreat any time; the HP is kept too. Hitting it also turns up some ore (rubble).",
        0.6, 0.6, 0.6, true)
    G.afterLine()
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
    local resolve = G.resolveText()
    if resolve then
        GameTooltip:AddLine(resolve, 1, 0.82, 0.25, true)
        GameTooltip:AddLine("Resolve builds with every full expedition that reaches the wall's seal and can't break it (the first one is free).",
            0.6, 0.6, 0.6, true)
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
    local L, cap = G.level(), G.levelCap()
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    if L >= cap then
        GameTooltip:AddLine(("Level %d - expedition max"):format(L), 1, 0.82, 0.25)
    else
        GameTooltip:AddLine(("Level %d / %d - %s / %s XP"):format(L, cap, fmt(db.xp - xpForLevel(L)), fmt(xpToNext(L))))
    end
    GameTooltip:AddDoubleLine("Level bonus", ("+%d%% damage and ore"):format(floor(T.levelBonus * (L - 1) * 100 + 0.5)),
        1, 1, 1, 0.2, 1, 0.2)
    local train = G.sealTrainRate()
    if train > 0 and L < cap then
        GameTooltip:AddDoubleLine("Seal training", ("+%s XP/s"):format(fmt(train)), 1, 1, 1, 0.75, 0.55, 1)
    end
    GameTooltip:AddLine(("Each level: +%d%% damage and ore. The cap rises by %d for every Guardian you beat (for good).")
        :format(floor(T.levelBonus * 100 + 0.5), T.lvlCapPerKill), 0.6, 0.6, 0.6, true)
    GameTooltip:AddLine("Break blocks on the way down and slay Guardians for XP; at a seal face you train steadily instead. The level resets when you Resurface.",
        0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end)
scene.xpBar:SetScript("OnLeave", GameTooltip_Hide)

-- Floating combat-style text
local pops, popIndex = {}, 0
do
    local popLayer = CreateFrame("Frame", nil, f) -- above the scene so numbers show on top
    popLayer:SetAllPoints()
    popLayer:SetFrameLevel(rock:GetFrameLevel() + 10)
    for i = 1, 8 do
        local fs = popLayer:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        fs:Hide()
        pops[i] = fs
    end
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

-- Upgrade list: two tabs (Tools / Gadgets) above four reusable rows. The Gadgets tab scrolls.
local ROWS = 4
local scrollOff = 0
local gadgetNews = false -- a gadget unlocked since you last looked at the Gadgets tab
local refresh -- defined below
-- rows: the four row widgets; LW: the tab and scroll widgets; shownUpgrades: what the list shows.
local rows, LW = {}, {}
local shownUpgrades
do -- (scoped: the main chunk is near the 200-locals limit)
local ROW_H = 40
local TOOLS = {}
for _, u in ipairs(UPGRADES) do if not u.gadget then TOOLS[#TOOLS + 1] = u end end

local function makeTab(text, x, w)
    local tab = CreateFrame("Button", nil, f)
    tab:SetSize(w, 22)
    tab:SetPoint("TOPLEFT", x, -316)
    tab.bg = tab:CreateTexture(nil, "BACKGROUND")
    tab.bg:SetAllPoints()
    tab.line = tab:CreateTexture(nil, "BORDER")
    tab.line:SetPoint("BOTTOMLEFT")
    tab.line:SetPoint("BOTTOMRIGHT")
    tab.line:SetHeight(2)
    tab:SetHighlightTexture("Interface\\Buttons\\UI-Panel-Button-Highlight", "ADD")
    tab.text = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tab.text:SetPoint("CENTER")
    tab.text:SetText(text)
    return tab
end
LW.toolsTab = makeTab("Tools", 15, 80)
LW.gadgetsTab = makeTab("Gadgets", 97, 122) -- wider: it shows the Gyrochronatoms you have

-- Refund all gadgets (Gadgets tab only): free while this run is still at the surface.
LW.refund = CreateFrame("Button", nil, f)
LW.refund:SetSize(20, 20)
LW.refund:SetPoint("TOPLEFT", 222, -317)
LW.refund:SetNormalTexture("Interface\\Buttons\\UI-RefreshButton")
LW.refund:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
LW.refund:SetMotionScriptsWhileDisabled(true)
LW.refund:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Refund all gadgets")
    GameTooltip:AddLine(("Every gadget back to level 0, and every Gyrochronatom you spent on them back (%s). Free, as often as you like, while this expedition is at depth %d or less.")
        :format(G.gyroText(G.gyrosSpent()), T.respecMaxDepth), 1, 1, 1, true)
    if not G.canRefundGadgets() then GameTooltip:AddLine("Only at the surface: Resurface first.", 1, 0.2, 0.2, true) end
    GameTooltip:Show()
end)
LW.refund:SetScript("OnLeave", GameTooltip_Hide)

-- The visible list: every tool, or every unlocked gadget plus the next locked one.
shownUpgrades = function()
    if (db.uTab or 1) == 1 then return TOOLS end
    local list = {}
    for _, u in ipairs(GADGETS) do
        if not isLocked(u) then list[#list + 1] = u end
    end
    for _, u in ipairs(GADGETS) do
        if isLocked(u) then list[#list + 1] = u; break end
    end
    return list
end

local listArea = CreateFrame("Frame", nil, f)
listArea:SetSize(300, ROWS * ROW_H)
listArea:SetPoint("TOPLEFT", 15, -342)
local function scrollBy(delta)
    local n = #shownUpgrades()
    scrollOff = max(0, min(max(0, n - ROWS), scrollOff - delta))
    if refresh then refresh() end
end
listArea:EnableMouseWheel(true)
listArea:SetScript("OnMouseWheel", function(_, delta) scrollBy(delta) end)

-- Scroll arrows at the right edge (only when the list is longer than four rows).
local function arrow(dir, point, y)
    local b = CreateFrame("Button", nil, listArea)
    b:SetSize(18, 18)
    b:SetPoint(point, listArea, point, 0, y)
    local base = "Interface\\Buttons\\UI-ScrollBar-Scroll" .. dir .. "Button-"
    b:SetNormalTexture(base .. "Up")
    b:SetPushedTexture(base .. "Down")
    b:SetDisabledTexture(base .. "Disabled")
    b:SetHighlightTexture(base .. "Highlight", "ADD")
    b:SetScript("OnClick", function() scrollBy(dir == "Up" and 1 or -1) end)
    return b
end
LW.upArrow = arrow("Up", "TOPRIGHT", 2)
LW.downArrow = arrow("Down", "BOTTOMRIGHT", -2)
LW.scrollText = listArea:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
LW.scrollText:SetPoint("RIGHT", listArea, "RIGHT", 2, 0)

for i = 1, ROWS do
    local row = CreateFrame("Frame", nil, listArea)
    row:SetSize(300, ROW_H - 4)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", function(_, delta) scrollBy(delta) end)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(32, 32)
    row.icon:SetPoint("LEFT")
    row.lock = row:CreateTexture(nil, "OVERLAY")
    row.lock:SetSize(20, 20)
    row.lock:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 4, -4)
    row.lock:SetTexture("Interface\\Buttons\\LockButton-Locked-Up")
    row.lock:Hide()

    row.btn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.btn:SetSize(100, 24)
    row.btn:SetPoint("RIGHT")
    row.btn:SetMotionScriptsWhileDisabled(true)
    row.btn:EnableMouseWheel(true)
    row.btn:SetScript("OnMouseWheel", function(_, delta) scrollBy(delta) end)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, -1)
    row.name:SetPoint("RIGHT", row.btn, "LEFT", -4, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    row.info = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.info:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
    row.info:SetPoint("RIGHT", row.btn, "LEFT", -4, 0)
    row.info:SetJustifyH("LEFT")
    row.info:SetWordWrap(false)

    row.btn:SetScript("OnEnter", function(self)
        local u = row.u
        if not u then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local lv = G.lvl(u)
        GameTooltip:AddLine(upgradeName(u, lv))
        GameTooltip:AddLine(u.tip, 1, 1, 1, true)
        if isLocked(u) then
            GameTooltip:AddLine(unlockText(u) .. ". Once learned, it's yours for good.", 1, 0.2, 0.2, true)
        else
            if not isMaxed(u) then GameTooltip:AddLine("Next: " .. u.info(lv), 0.2, 1, 0.2, true) end
            if u.material then
                local nextMat = MATERIALS[min(floor(db.lv[u.key] / 10) + 2, #MATERIALS)]
                if nextMat ~= materialFor(db.lv[u.key]) then
                    GameTooltip:AddLine(("Upgrades to %s %s at level %d."):format(nextMat.name, u.material,
                        (floor(db.lv[u.key] / 10) + 1) * 10), 0.4, 0.8, 1, true)
                end
            end
            if u.gadget then
                GameTooltip:AddLine(("Cap: %d (max %d) - each new Guardian slain adds %d level%s."):format(levelCap(u), u.max,
                    u.perKill, u.perKill > 1 and "s" or ""), 1, 0.82, 0, true)
                GameTooltip:AddLine("Kept for good. Bought with Gyrochronatoms from Guardians: first kills and Tributes (+1 each).", 0.6, 0.6, 0.6, true)
            end
            GameTooltip:AddLine("Shift-click to buy as many as you can afford. Change the amount with the Buy button above.", 0.6, 0.6, 0.6, true)
        end
        GameTooltip:Show()
    end)
    row.btn:SetScript("OnLeave", GameTooltip_Hide)
    rows[i] = row
end

local function selectTab(i)
    db.uTab = i
    scrollOff = 0
    if i == 2 then gadgetNews = false end
    sound("IG_CHARACTER_INFO_TAB", "IG_MAINMENU_OPTION_CHECKBOX_ON")
    if refresh then refresh() end
end
LW.toolsTab:SetScript("OnClick", function() selectTab(1) end)
LW.gadgetsTab:SetScript("OnClick", function() selectTab(2) end)
end -- upgrade list

-- Buy-amount selector (left-click cycles forward, right-click back).
local amtBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
amtBtn:SetSize(70, 20)
amtBtn:SetPoint("TOPRIGHT", -15, -317) -- on the Tools / Gadgets tab row
amtBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
amtBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Buy amount")
    GameTooltip:AddLine("How many levels each upgrade click buys. MAX buys as many as you can afford.", 1, 1, 1, true)
    GameTooltip:AddLine("Left-click: next   Right-click: previous", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end)
amtBtn:SetScript("OnLeave", GameTooltip_Hide)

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

-- Bottom action bar: [Talents] [Summon / Retreat] [Resurface] in one row, spread evenly
-- (layoutBar). Short labels; the details are in each button's tooltip.
local barRule = f:CreateTexture(nil, "ARTWORK")
barRule:SetColorTexture(1, 0.82, 0, 0.25)
barRule:SetHeight(1)
barRule:SetPoint("BOTTOMLEFT", 15, 48)
barRule:SetPoint("BOTTOMRIGHT", -15, 48)

local talentsBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
talentsBtn:SetSize(96, 26)
talentsBtn:SetText("Talents")
talentsBtn:SetScript("OnClick", function() if ns.ToggleTalents then ns.ToggleTalents() end end)
talentsBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Talents")
    GameTooltip:AddLine("Talent points come only from Guardians: first kills, and Trophies from the Tributes of beaten Guardians (4 Trophies = 1 point). They are banked and paid when you Resurface. Only your active class's talents work; switch class at the surface.", 1, 1, 1, true)
    local c = CLASS_BY_KEY[db.class] or CLASSES[1]
    GameTooltip:AddDoubleLine("Active class", c.name, 1, 1, 1, rgb(classColor(c)))
    GameTooltip:AddDoubleLine("Unspent", tostring(db.tp), 1, 1, 1, 0.2, 1, 0.2)
    GameTooltip:AddDoubleLine("Banked (on Resurface)", tostring(db.tpPending), 1, 1, 1, 1, 0.82, 0)
    GameTooltip:AddDoubleLine("Trophies", ("%d/%d  (+%d banked)"):format(db.trophies, T.trophyPerTP, db.trophyPending),
        1, 1, 1, 1, 0.82, 0)
    GameTooltip:Show()
end)
talentsBtn:SetScript("OnLeave", GameTooltip_Hide)

local resurfaceBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
resurfaceBtn:SetSize(96, 26)
resurfaceBtn:SetMotionScriptsWhileDisabled(true)
resurfaceBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Resurface")
    if canResurface() then
        GameTooltip:AddDoubleLine("You'd get", ("+%d talents, +%d Trophies, +%d shards")
            :format(G.tpGain(), G.trophyGain(), shardGain()), 1, 1, 1, 0.2, 1, 0.2)
        GameTooltip:AddLine(G.shardSplitText(), 0.4, 0.8, 1)
    else
        GameTooltip:AddLine(("Reach depth %d first."):format(T.resurfaceDepth), 1, 0.3, 0.3)
    end
    GameTooltip:AddLine(("Reset your ore, depth, upgrades, level and Momentum. Your banked talent points and Trophies are paid, and the deepest Guardian you slew or passed - and how far you dug into the stratum below it - becomes Core Shards (each +%d%% damage and ore; the deeper, the more). Every Guardian's worn-down HP resets. Requires depth %d.")
        :format(floor(T.shardBonus * 100 + 0.5), T.resurfaceDepth), 1, 1, 1, true)
    GameTooltip:AddLine(" ")
    local share = G.runShare()
    GameTooltip:AddDoubleLine("Expedition", ("%s / %s"):format(G.clockText(db.runTime), G.clockText(T.fullRun)),
        1, 1, 1, share >= 1 and 0.2 or 1, share >= 1 and 1 or 0.82, share >= 1 and 0.2 or 0)
    if share < 1 then
        GameTooltip:AddLine(("A shorter expedition pays %d%% of the shards and keeps no Trophies. Offline time counts at %d%%.")
            :format(floor(share * 100), floor(offlineEff() * 100 + 0.5)), 0.6, 0.6, 0.6, true)
    end
    GameTooltip:Show()
end)
resurfaceBtn:SetScript("OnLeave", GameTooltip_Hide)

-- "14:20" from seconds.
function G.clockText(s)
    s = floor(s or 0)
    return ("%d:%02d"):format(floor(s / 60), s % 60)
end

-- Summon / Retreat: the middle of the action bar (greyed out until the next Guardian is reachable).
local summonBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
summonBtn:SetSize(96, 26)
summonBtn:SetMotionScriptsWhileDisabled(true)
summonBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp") -- right-click: Auto-Summon on/off

-- Places the shown action-bar buttons side by side across the window's 300 px.
local function layoutBar()
    local shown = {}
    for _, b in ipairs({ talentsBtn, summonBtn, resurfaceBtn }) do
        if b:IsShown() then shown[#shown + 1] = b end
    end
    local gap = 6
    local w = floor((300 - gap * (#shown - 1)) / max(1, #shown))
    for i, b in ipairs(shown) do
        b:ClearAllPoints()
        b:SetSize(w, 26)
        b:SetPoint("BOTTOMLEFT", 15 + (i - 1) * (w + gap), 14)
    end
end
summonBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    local cg = currentGuardian()
    if cg then
        GameTooltip:AddLine("Retreat", 1, 0.3, 0.3)
        GameTooltip:AddLine(("%s leaves and the vein you were mining comes back. It keeps the HP you took off it until you Resurface, and you can summon it again at once (stocked mines are used up).")
            :format(cg.name), 1, 1, 1, true)
        GameTooltip:Show()
        return
    end
    local n = G.nextGuardian()
    local g = guardianInfo(n)
    GameTooltip:AddLine(g.label, rgb(g.color))
    GameTooltip:AddLine(g.where, 0.7, 0.7, 0.7)
    GameTooltip:AddLine(g.tip, 1, 1, 1, true)
    if G.asleep() then
        GameTooltip:AddLine(G.sleepText(), 0.6, 0.6, 1, true)
        GameTooltip:AddLine("One new Guardian per expedition: Resurface, grow stronger, and it wakes. Its seal face can still be worked for ore and XP.",
            0.6, 0.6, 0.6, true)
    elseif db.runBest < G.summonDepth(n) then
        GameTooltip:AddLine(("Reach depth %d to summon it."):format(G.summonDepth(n)), 1, 0.3, 0.3)
    elseif G.regroupLeft(n) > 0 then
        GameTooltip:AddLine(("Regrouping: back in %d s."):format(math.ceil(G.regroupLeft(n))), 1, 0.3, 0.3)
    elseif G.parked() then
        GameTooltip:AddLine(("Rides you to depth %d and summons."):format(db.depth), 0.4, 0.8, 1)
    end
    if T.seal then
        local auto = G.autoLeft()
        GameTooltip:AddDoubleLine("Auto-Summon", db.autoSummon and "on" or "off", 1, 1, 1,
            db.autoSummon and 0.2 or 1, db.autoSummon and 1 or 0.3, db.autoSummon and 0.2 or 0.3)
        if auto and auto > 0 then
            GameTooltip:AddLine(("Auto in %s%s"):format(G.clockText(math.ceil(auto)),
                G.autoWait > T.gRegroup and " - you need more power" or ""), 1, 0.82, 0)
        end
        GameTooltip:AddLine("At its seal it is called automatically whenever it's ready (never while you're logged out). Right-click: Auto-Summon on/off.",
            0.6, 0.6, 0.6, true)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("HP", fmt(guardianHP(n)), 1, 1, 1, 1, 1, 1)
    if g.regen > 0 then
        GameTooltip:AddLine(("Heals %.1f%%/s"):format(g.regen * (1 - 0.20 * tr("sunder")) * 100), 1, 0.4, 0.4)
    else
        GameTooltip:AddLine("Doesn't heal", 0.4, 1, 0.4)
    end
    G.encounterLines(n)
    GameTooltip:AddLine(G.rewardLine(n))
    if n >= T.wakeFrom then -- the Wake rule
        GameTooltip:AddLine("Its first kill makes the deep stir: the next Guardian sleeps until you Resurface.", 0.6, 0.6, 1, true)
    end
    G.schematicLine(n)
    GameTooltip:AddLine(("Slayer's Momentum +%d%%"):format(floor(T.momentum * 100 + 0.5)), 0.4, 0.8, 1)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(("Fought as at depth %d, whatever your depth. The block in front of you waits until the encounter is over. Beaten Guardians are skipped.")
        :format(G.summonDepth(n)), 0.6, 0.6, 0.6, true)
    G.afterLine()
    GameTooltip:Show()
end)
summonBtn:SetScript("OnLeave", GameTooltip_Hide)

--------------------------------------------------------------------
-- Resurface panel (replaces a plain yes/no popup)
--------------------------------------------------------------------
local panel = CreateFrame("Frame", "StonedeepResurfaceFrame", f, "BasicFrameTemplateWithInset")
panel:SetSize(300, 352) -- grows in refreshPanel when wrapped lines need more room
panel:SetPoint("CENTER", f, "CENTER")
panel:SetFrameStrata("DIALOG")
panel:SetToplevel(true)
panel:EnableMouse(true)
panel:Hide()
tinsert(UISpecialFrames, "StonedeepResurfaceFrame")
local P, nextClass = {}, nil
do -- (scoped: the main chunk is near the 200-locals limit)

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
P.shardSplit = pBelow("GameFontHighlightSmall", P.nextPt, 4) -- where the shards come from
P.capNote = pBelow("GameFontHighlightSmall", P.shardSplit, 4) -- "Next expedition: level cap 60" (empty if no first kill)
P.resolveNote = pBelow("GameFontHighlightSmall", P.capNote, 4) -- Resolve now / after this Resurface (empty if none)
local rule3 = panel:CreateTexture(nil, "ARTWORK")
rule3:SetColorTexture(1, 1, 1, 0.15)
rule3:SetHeight(1)
rule3:SetPoint("TOPLEFT", P.resolveNote, "BOTTOMLEFT", -2, -8)
rule3:SetPoint("RIGHT", panel, "RIGHT", -14, 0)
P.keep = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
P.keep:SetPoint("TOPLEFT", rule3, "BOTTOMLEFT", 2, -8)
P.keep:SetText("|cff40ff40Keep:|r talents, shards, trophies, gems, gadgets")
P.reset = pBelow("GameFontHighlightSmall", P.keep, 4)
P.reset:SetText("|cffff6060Reset:|r ore, depth, upgrades, level")
-- Long slain lists collapse to a count; hover the line for the names.
P.slainHover = CreateFrame("Frame", nil, panel)
P.slainHover:SetAllPoints(P.slain)
P.slainHover:EnableMouse(true)
P.slainHover:SetScript("OnEnter", function(self)
    if not db or #db.runSlain == 0 then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Slain or paid Tribute this run")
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

-- Class picker: which class the next expedition uses (applied when you Resurface).
-- (nextClass is declared above the panel: chosen in the picker; nil = keep the current one)
P.classLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
P.classLabel:SetPoint("BOTTOMLEFT", 18, 76)
P.classBtns = {}
for i, c in ipairs(CLASSES) do
    local b = CreateFrame("Button", nil, panel)
    b:SetSize(28, 28)
    b:SetPoint("BOTTOMLEFT", 22 + (i - 1) * 44, 44)
    b.ring = b:CreateTexture(nil, "BACKGROUND")
    b.ring:SetPoint("TOPLEFT", -2, 2)
    b.ring:SetPoint("BOTTOMRIGHT", 2, -2)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    setClassIcon(b.icon, c)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnClick", function()
        nextClass = c.key
        sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(c.name, rgb(classColor(c)))
        GameTooltip:AddLine("Click to dig your next expedition as this class. Your ranks in every class are kept.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b.class = c
    P.classBtns[i] = b
end

local function refreshPanel()
    if not db then return end
    if not canResurface() then panel:Hide(); return end
    local L = G.level()
    local layer = layerFor(db.runBest)
    P.reached:SetText(("Reached depth %d - %s"):format(db.runBest, layer.vein))
    P.level:SetText(L >= G.levelCap() and ("Level %d (max)"):format(L) or ("Level %d"):format(L))
    -- a first kill this run raised the cap for good
    P.capNote:SetText((tonumber(db.runNewKills) or 0) > 0
        and ("|cffffcc33Next expedition: level cap %d|r"):format(G.levelCap()) or "")
    P.resolveNote:SetText(G.resolvePanelText())
    local share = G.runShare()
    P.tp:SetText(("|cff40ff40+%d|r"):format(G.tpGain()))
    -- Trophies after paying: carried + banked (a short run keeps none; see the expedition line)
    P.tpNote:SetText(("(%d banked, Trophies %d/%d)"):format(db.tpPending,
        (db.trophies + G.trophyGain()) % T.trophyPerTP, T.trophyPerTP))
    local shards = db.shards + shardGain()
    P.shards:SetText(("|cff40ff40+%d|r"):format(shardGain()))
    P.shardNote:SetText(("(%d total, +%d%%)"):format(shards, floor(shards * T.shardBonus * 100 + 0.5)))
    P.shardSplit:SetText("|cff66ccffShards:|r " .. G.shardSplitText())
    local names = {}
    for _, n in ipairs(db.runSlain) do names[#names + 1] = guardianInfo(n).label end
    if #names == 0 then
        P.slain:SetText("Guardians this run:  |cff999999none|r")
    elseif #names <= 2 then
        P.slain:SetText("Guardians this run:  " .. table.concat(names, ", "))
    else
        P.slain:SetText(("Guardians this run:  %d  |cff999999(hover for names)|r"):format(#names))
    end
    local g = currentGuardian()
    if g then
        P.stop:SetText(("Fighting:  |cffff5050%s|r  (best: %d%% HP left)"):format(g.label, floor(db.gFight.best * 100 + 0.5)))
    else
        local wall = G.nextGuardian()
        local worn = G.savedHP(wall) < 1
            and ("\n%s - best this run: %d%% HP left"):format(guardianInfo(wall).label, floor(G.savedHP(wall) * 100 + 0.5)) or ""
        P.stop:SetText(("Stopped at:  depth %d  -  Momentum x%.2f%s"):format(db.depth, momentumMult(), worn))
    end
    if share < 1 then
        local lost = db.trophyPending > 0 and ("\n|cff777777+%d Trophies (needs a %d min expedition)|r")
            :format(db.trophyPending, floor(T.fullRun / 60 + 0.5)) or ""
        P.nextPt:SetText(("Expedition %s / %s  |cffffd100- short run %d%%|r%s"):format(G.clockText(db.runTime),
            G.clockText(T.fullRun), floor(share * 100), lost))
    else
        P.nextPt:SetText(("Expedition %s  |cff40ff40(full)|r"):format(G.clockText(db.runTime)))
    end
    local pick = CLASS_BY_KEY[nextClass or db.class] or CLASSES[1]
    P.classLabel:SetText(("Next expedition as:  |cff%02x%02x%02x%s|r"):format(
        floor(classColor(pick)[1] * 255), floor(classColor(pick)[2] * 255), floor(classColor(pick)[3] * 255), pick.name))
    for _, b in ipairs(P.classBtns) do
        local on = b.class == pick
        local c = classColor(b.class)
        b.ring:SetColorTexture(c[1], c[2], c[3], on and 1 or 0)
        b.icon:SetDesaturated(not on)
        b.icon:SetAlpha(on and 1 or 0.6)
    end
    -- Long wrapped lines (endless names, a worn-down wall, the shard split) push the Keep/Reset
    -- lines down: grow the panel so they stay clear of the class picker (label at 76 px + 12).
    local top, bottom = panel:GetTop(), P.reset:GetBottom()
    if top and bottom then
        local want = max(352, floor(top - bottom + 100 + 0.5))
        if math.abs(panel:GetHeight() - want) >= 1 then panel:SetHeight(want) end
    end
end
local panelAcc = 0
panel:SetScript("OnShow", function() nextClass = nil; refreshPanel() end)
panel:SetScript("OnUpdate", function(_, dt)
    panelAcc = panelAcc + dt
    if panelAcc >= 0.25 then panelAcc = 0; refreshPanel() end
end)
end -- panel

--------------------------------------------------------------------
-- The lift: Up / Down arrows right of the depth line, and the depth tooltip
--------------------------------------------------------------------
-- Lift icon as inline text (art is 64x64 with the drawing in the top 13 of 16 rows: cropped).
G.LIFT_ICON = "Interface\\AddOns\\" .. ADDON .. "\\media\\lift_icon"
function G.liftIconText(size)
    size = size or 14
    return ("|T%s:%d:%d:0:0:64:64:0:64:0:52|t"):format(G.LIFT_ICON, floor(size * 13 / 16 + 0.5), size)
end
-- Rides and says why not. dir: "up", "down", "deep", or a depth.
function G.doLift(dir)
    local target
    if dir == "up" then
        target = G.liftUpTarget()
        if not target then return false, "There's no stop above you." end
    elseif dir == "down" then
        local d, ok = G.liftDownTarget()
        if not ok then return false, "You're already at the deepest depth." end
        target = d
    elseif dir == "deep" then
        target = nil
    else
        target = dir
    end
    local ok, why = G.liftTo(target)
    if ok then sound("IG_MAINMENU_OPTION_CHECKBOX_ON") end
    if refresh then refresh() end
    return ok, why
end
-- The stop list with expected ore/s (same functions as the game: G.oreRate / G.hardGoing).
function G.liftTooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
    local wd = G.workDepth()
    GameTooltip:AddLine(G.liftIconText(16) .. " " .. (G.parked() and ("Depth %d  (deepest %d)"):format(wd, db.depth)
        or ("Depth %d"):format(wd)))
    local hard = G.strataGuardian(G.layerOf(wd))
    if hard and G.isWorn(wd) then
        -- Worn Shafts: "You've dug this rock before: worn to x10 (fresh: x159K). Past depth 98 it's fresh, hardened rock."
        GameTooltip:AddLine(("You've dug this rock before: worn to x%s (fresh: x%s). Past depth %d it's fresh, hardened rock.")
            :format(G.multText(G.wornHardness(G.layerOf(wd))), G.multText(G.hardness(G.layerOf(wd))), floor(tonumber(db.wornTo) or 0)),
            0.85, 0.75, 0.55, true)
    elseif hard then
        GameTooltip:AddLine(("Beyond %s's seal the rock is harder and richer: HP and ore x%s.")
            :format(hard.short or hard.name, G.multText(G.hardness(G.layerOf(wd)))), 0.85, 0.75, 0.55, true)
    end
    GameTooltip:AddLine(("Gem Pocket chance %s%s"):format(G.pct1(gemChance()),
        G.parked() and (" (x%s while parked)"):format(tostring(T.liftGemMult)) or ""), 0.4, 1, 0.8)
    if G.atSeal() then
        local g = guardianInfo(G.nextGuardian())
        GameTooltip:AddLine(G.sealText() .. ("  (%d%% HP)"):format(floor(G.savedHP(G.nextGuardian()) * 100 + 0.5)))
        GameTooltip:AddLine(("%s blocks the shaft. Beat it to dig deeper. Your drill hits it for %d%% (%d%% while flying), your clicks for %d%%.")
            :format(g.name, floor(T.gDrillFrac * 100 + 0.5), floor(T.gDrillFrac * travelMultFor(TRAVEL_BY_KEY.taxi) * 100 + 0.5),
                floor(T.gClickMult * 100 + 0.5)), 1, 1, 1, true)
        GameTooltip:AddLine(" ")
    end
    local dps = G.liveDPS()
    if T.hardGoingOn then
        local hg = G.hardGoing(wd, dps)
        if hg < 1 then
            GameTooltip:AddLine(("Hard going - the rock fights back. Ore x%.2f"):format(hg), 1, 0.5, 0.3)
        else
            GameTooltip:AddLine("Good going: full ore here.", 0.4, 1, 0.4)
        end
        GameTooltip:AddLine(("A block pays less ore when your damage needs more than %d s to break it (now: %s s here)."):format(
            T.hgRef, dps > 0 and fmt(blockHP(wd) / dps) or "-"), 0.6, 0.6, 0.6, true)
    end
    local stops = G.liftStops()
    if #stops == 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("The lift opens once you pass depth 25. It stops every 25 depths you have passed this run.",
            0.6, 0.6, 0.6, true)
        GameTooltip:Show()
        return
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Lift stops", "ore/s now", 1, 0.82, 0, 1, 0.82, 0)
    local liftRows = {}
    for _, d in ipairs(stops) do liftRows[#liftRows + 1] = d end
    liftRows[#liftRows + 1] = db.depth
    local best, bestRate = nil, -1
    for _, d in ipairs(liftRows) do
        local r = G.oreRate(d, dps)
        if r > bestRate then best, bestRate = d, r end
    end
    for _, d in ipairs(liftRows) do
        local here = d == wd
        local name = (d == db.depth and "Deepest %d" or "Depth %d"):format(d)
        local h = G.hardGoing(d, dps)
        local right = fmt(G.oreRate(d, dps)) .. (h < 1 and ("  |cffff8050x%.2f|r"):format(h) or "")
        local r, g, b = 1, 1, 1
        if d == best then r, g, b = 0.2, 1, 0.2 end
        GameTooltip:AddDoubleLine((here and "> " or "   ") .. name, right, r, g, b, r, g, b)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(("Parked at a stop you mine that layer over and over - a gem gallery (Gem Pockets x%s) - but with less ore per strike, no depth, no XP, no Guardians or Tributes. Pushing deeper is still the only way forward.")
        :format(tostring(T.liftGemMult)), 0.6, 0.6, 0.6, true)
    GameTooltip:AddLine("Lift arrows (top left): ride up / down a stop. Shift-click down: straight to the deepest.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end
do -- (scoped: the main chunk is near the 200-locals limit)
local LIFT_BTN = 26
local function liftArrow(dir)
    local b = CreateFrame("Button", nil, f)
    b:SetSize(LIFT_BTN, LIFT_BTN)
    local base = "Interface\\Buttons\\UI-ScrollBar-Scroll" .. dir .. "Button-"
    b:SetNormalTexture(base .. "Up")
    b:SetPushedTexture(base .. "Down")
    b:SetDisabledTexture(base .. "Disabled")
    b:SetHighlightTexture(base .. "Highlight", "ADD")
    b:SetMotionScriptsWhileDisabled(true)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:Hide()
    return b
end
-- The lift lives in the top-left corner of the window: up over down, with the cage icon and a
-- "Lift" label beside them, clear of the centred ore and depth lines.
G.liftUpBtn = liftArrow("Up")
G.liftUpBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -26)
G.liftDownBtn = liftArrow("Down")
G.liftDownBtn:SetPoint("TOP", G.liftUpBtn, "BOTTOM", 0, 2)
G.liftIcon = f:CreateTexture(nil, "OVERLAY")
G.liftIcon:SetTexture(G.LIFT_ICON)
G.liftIcon:SetTexCoord(0, 1, 0, 52 / 64)
G.liftIcon:SetSize(24, 20)
G.liftIcon:SetPoint("TOPLEFT", G.liftUpBtn, "TOPRIGHT", 0, -3)
G.liftLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
G.liftLabel:SetPoint("TOP", G.liftIcon, "BOTTOM", 0, -1)
G.liftLabel:SetText("Lift")
G.liftIcon:Hide()
G.liftLabel:Hide()
local function arrowTip(self, up)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(G.liftIconText(16) .. (up and " Lift up" or " Lift down"))
    if db.kind == "guardian" then
        GameTooltip:AddLine("Finish the fight or retreat first.", 1, 0.3, 0.3, true)
    elseif up then
        local d = G.liftUpTarget()
        GameTooltip:AddLine(d and ("Ride up to depth %d."):format(d) or "No stop above you.", 1, 1, 1, true)
        GameTooltip:AddLine(("Ride up to an older gallery: its gems (Gem Pockets x%s here) and rare veins. Ore per strike is lower up there, and you won't dig deeper.")
            :format(tostring(T.liftGemMult)), 0.6, 0.6, 0.6, true)
    else
        local d, ok = G.liftDownTarget()
        if not ok then GameTooltip:AddLine("You're at the deepest depth.", 1, 1, 1, true)
        else
            GameTooltip:AddLine(d and ("Ride down to depth %d."):format(d) or ("Ride down to the deepest depth (%d)."):format(db.depth), 1, 1, 1, true)
            GameTooltip:AddLine("Shift-click: straight to the deepest.", 0.6, 0.6, 0.6, true)
        end
    end
    GameTooltip:Show()
end
G.liftUpBtn:SetScript("OnEnter", function(self) arrowTip(self, true) end)
G.liftDownBtn:SetScript("OnEnter", function(self) arrowTip(self, false) end)
G.liftUpBtn:SetScript("OnClick", function(self)
    G.doLift("up")
    if GameTooltip:IsOwned(self) then arrowTip(self, true) end
end)
G.liftDownBtn:SetScript("OnClick", function(self)
    G.doLift(IsShiftKeyDown() and "deep" or "down")
    if GameTooltip:IsOwned(self) then arrowTip(self, false) end
end)
-- Hover the depth line for the stop list.
local hover = CreateFrame("Frame", nil, f)
hover:SetPoint("TOPLEFT", depthText, "TOPLEFT", -4, 3)
hover:SetPoint("BOTTOMRIGHT", depthText, "BOTTOMRIGHT", 4, -3)
hover:EnableMouse(true)
hover:SetScript("OnEnter", function(self) G.liftTooltip(self) end)
hover:SetScript("OnLeave", GameTooltip_Hide)
-- Called by refreshHeader.
function G.refreshLift()
    local any = #G.liftStops() > 0
    local fighting = db.kind == "guardian"
    G.liftUpBtn:SetShown(any)
    G.liftDownBtn:SetShown(any)
    G.liftIcon:SetShown(any)
    G.liftLabel:SetShown(any)
    if any then
        G.liftUpBtn:SetEnabled(not fighting and G.liftUpTarget() ~= nil)
        G.liftDownBtn:SetEnabled(not fighting and G.parked())
        -- First time the lift appears (ever): point it out once.
        if not db.liftSeen and f:IsShown() then
            db.liftSeen = true
            scene:Banner("The lift is open! Ride it from the top left.", 1, 0.82, 0)
        end
    end
end
end -- lift

--------------------------------------------------------------------
-- Refresh
--------------------------------------------------------------------
local shownSerial -- which block the scene is currently drawing
do -- (scoped: the main chunk is near the 200-locals limit)

local function refreshHeader()
    oreText:SetText(("|cffffd100%s|r ore"):format(fmt(db.ore)))
    if G.parked() then
        depthText:SetText(("Depth %d  |cff999999(deepest %d)|r"):format(db.liftAt, db.depth))
    elseif G.atSeal() then
        depthText:SetText(("Depth %d - %s"):format(db.depth, G.sealText()))
    else
        depthText:SetText(("Depth %d"):format(db.depth))
    end
    G.refreshLift()
    local expedition = ""
    if db.resurfaces > 0 then
        expedition = ("   |cff999999Expedition %d|r"):format(db.resurfaces + 1)
        title:SetText(("Stonedeep - Expedition %d"):format(db.resurfaces + 1))
    end
    if G.parked() then
        -- The "Parked" tag takes the line under the depth (shards are on the Resurface panel).
        shardText:SetText("|cff999999Parked - no XP, no Guardians|r")
    elseif db.shards > 0 then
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
        -- Stalled at its stall point: say how much more damage would get it moving again.
        local need = G.neededPct(fight.ratio)
        statText:SetText(need and ("|cffff5050Stalled: you need about +%d%% damage|r   Best: %d%% left"):format(need, bestLeft)
            or ("|cffff5050Stalled: it heals as fast as you hit|r   Best: %d%% left"):format(bestLeft))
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
    local wd = G.workDepth()
    local layerNum = floor((wd - 1) / T.tierSize) + 1
    scene:SetLift(G.parked())
    local sealed = not G.parked() and G.atSeal()
    scene:SetSeal(sealed and guardianInfo(G.nextGuardian()).color or nil)
    -- the Wake rule: the sleeping Guardian waits behind its seal
    scene:SetSleeper(sealed and not g and G.asleep() and guardianInfo(G.nextGuardian()).sprite or nil)
    local above = not g and G.strataGuardian(layerNum)
    scene:SetHardened(above and above.color or nil, G.isWorn(wd)) -- worn rock: a fainter overlay
    -- Slayer's Momentum shows here until the artist's skull pips exist.
    local kills = #db.runSlain
    scene:SetLayerText(("Layer %d  -  %d/%d%s%s"):format(layerNum, (wd - 1) % T.tierSize + 1, T.tierSize,
        g and "  |cffff5050Guardian|r" or "",
        kills > 0 and ("  |cff66ccffMomentum x%.2f|r"):format(momentumMult()) or ""))
    local L = G.level()
    scene:SetXP((db.xp - xpForLevel(L)) / xpToNext(L), L, G.levelCap())
    scene:SetSlam(tr("seismicSlam") > 0 and slamCharge or nil, T.slamEvery)
    scene:SetHealing(g ~= nil and guardianRegen() > 0 and db.hp < db.maxHP)
    -- gadgets and class effects
    scene:SetMines(gl("landmine") > 0 and db.mines or 0)
    scene:SetBoots(gl("boots") > 0 and currentTravel.key ~= "idle")
    scene:SetSieve(gl("sieve"))
    scene:SetDragonling(gl("dragonling") > 0, itemIcon(4396, "INV_Misc_Head_Dragon_Bronze"))
    scene:SetBurning(R.igniteT > 0)
    scene:SetReckless(R.recklessT > 0)
end

-- Something on the Gadgets tab worth a look: a new unlock, or a gadget you can afford.
local function gadgetsWaiting()
    if gadgetNews then return true end
    for _, u in ipairs(GADGETS) do
        if not isLocked(u) and not isMaxed(u) and upgradeCost(u) <= db.gyros then return true end
    end
    return false
end

local function styleTab(tab, on)
    tab.bg:SetColorTexture(0.85, 0.65, 0.35, on and 0.40 or 0.12)
    tab.line:SetColorTexture(1, 0.82, 0, on and 1 or 0)
    tab.text:SetTextColor(on and 1 or 0.7, on and 0.82 or 0.7, on and 0 or 0.7)
end

local function refreshRows()
    local tab = db.uTab or 1
    styleTab(LW.toolsTab, tab == 1)
    styleTab(LW.gadgetsTab, tab == 2)
    local waiting = tab == 1 and gadgetsWaiting()
    LW.gadgetsTab.text:SetText("Gadgets  " .. G.gyroText(db.gyros) .. (waiting and " |cff40ff40(!)|r" or ""))
    setGlow(LW.gadgetsTab, waiting)
    LW.refund:SetShown(tab == 2)
    LW.refund:SetEnabled(G.canRefundGadgets() and G.gyrosSpent() > 0)
    LW.refund:GetNormalTexture():SetDesaturated(not LW.refund:IsEnabled())

    local list = shownUpgrades()
    scrollOff = max(0, min(max(0, #list - ROWS), scrollOff))
    local scrolls = #list > ROWS
    LW.upArrow:SetShown(scrolls)
    LW.downArrow:SetShown(scrolls)
    LW.upArrow:SetEnabled(scrollOff > 0)
    LW.downArrow:SetEnabled(scrollOff < #list - ROWS)
    LW.scrollText:SetText(scrolls and ("%d\n/\n%d"):format(scrollOff + ROWS, #list) or "")
    for i, row in ipairs(rows) do
        local u = list[i + scrollOff]
        row.u = u
        row:SetShown(u ~= nil)
        if u then
            row:SetWidth(scrolls and 280 or 300)
            local lvl = G.lvl(u)
            local locked = isLocked(u)
            row.icon:SetTexture(upgradeIcon(u, lvl))
            row.icon:SetDesaturated(locked)
            row.lock:SetShown(locked)
            if locked then
                row.name:SetText("|cff999999" .. upgradeName(u, lvl) .. "|r")
                row.info:SetText("|cffff6060" .. unlockText(u) .. "|r")
                row.btn:SetText("Locked")
                row.btn:Disable()
            else
                if u.gadget then
                    row.name:SetText(("%s |cff999999Lv %d/%d (max %d)|r"):format(upgradeName(u, lvl), lvl, levelCap(u), u.max))
                else
                    row.name:SetText(("%s |cff999999Lv %d|r"):format(upgradeName(u, lvl), lvl))
                end
                -- price text: ore, or "[gear] 4" for gadgets
                local function price(c) return u.gadget and G.gyroText(c) or fmt(c) end
                if isMaxed(u) then
                    -- At the cap but under max: the next level waits for a new Guardian (cost greyed).
                    -- The Land Mine row keeps showing its stock.
                    local capped = u.max and lvl < u.max
                    row.info:SetText(u.key == "landmine" and u.info(lvl)
                        or capped and ("|cffff6060Slay %s to raise|r"):format(G.nextFoeName()) or "Maxed")
                    row.btn:SetText(capped and price(upgradeCost(u)) or "MAX")
                    row.btn:Disable()
                else
                    row.info:SetText(u.info(lvl))
                    local n, c, ok = buyPlan(u)
                    local text = buyAmount() == 1 and price(c) or ("x%d %s"):format(n, price(c))
                    -- One rule: lit when you can afford what it says, greyed out when you can't.
                    row.btn:SetText(text)
                    row.btn:SetEnabled(ok)
                end
            end
        end
    end
    local a = buyAmount()
    amtBtn:SetText(a == 0 and "Buy MAX" or ("Buy x%d"):format(a))
end

local function refreshButtons()
    talentsBtn:SetShown(not ns.TalentsUnlocked or ns.TalentsUnlocked())
    talentsBtn:SetText(db.tp > 0 and ("Talents (%d)"):format(db.tp) or "Talents")
    setGlow(talentsBtn, db.tp > 0)
    local fighting = currentGuardian() ~= nil
    -- Short labels; what you'd get is in the tooltip and the Resurface panel.
    resurfaceBtn:SetText("Resurface")
    resurfaceBtn:SetEnabled(canResurface())
    setGlow(resurfaceBtn, canResurface() and not fighting and db.tpPending > 0)
    -- Summon / Retreat
    if fighting then
        summonBtn:SetText("|cffff4040Retreat|r")
        summonBtn:Enable()
        setGlow(summonBtn, false)
    else
        -- Names the wall: the lowest unbeaten Guardian (the skull says "summon"; details in the tooltip).
        local n = G.nextGuardian()
        local wall = guardianInfo(n)
        local regroup = G.regroupLeft()
        local hp = G.savedHP(n) < 1 and (" %d%%"):format(floor(G.savedHP(n) * 100 + 0.5)) or ""
        local auto = G.autoLeft()
        if G.asleep() then
            -- the Wake rule: it sleeps until the next expedition ("Zz Skullthumper")
            local name = wall.short or wall.name
            if #name > 12 then name = name:match("(%S+)$") or name end
            summonBtn:SetText("Zz " .. name)
        elseif auto and auto > 0 then
            summonBtn:SetText(("Auto %s%s"):format(G.clockText(math.ceil(auto)), hp))
        elseif regroup > 0 and db.runBest >= G.summonDepth() then
            summonBtn:SetText(("Regrouping %ds"):format(math.ceil(regroup)))
        elseif hp ~= "" then
            -- 96 px: with the HP suffix the skull goes, and long names keep their last word
            local name = wall.short or wall.name
            if #name > 12 then name = name:match("(%S+)$") or name end
            summonBtn:SetText(name .. hp)
        else
            summonBtn:SetText(("|T%s:14:14|t %s"):format(SKULL, wall.short or wall.name))
        end
        -- Always enabled so right-click (Auto-Summon on/off) works; a left-click that can't
        -- summon does nothing, and the label is greyed out instead.
        summonBtn:Enable()
        summonBtn:GetFontString():SetTextColor(G.canSummon() and 1 or 0.5, G.canSummon() and 0.82 or 0.5, G.canSummon() and 0 or 0.5)
        setGlow(summonBtn, G.canSummon() and (db.summonSeen or 0) < G.nextGuardian())
    end
    layoutBar()
end

refresh = function()
    if not db or not f:IsShown() then return end
    refreshHeader()
    local name, icon = blockLook()
    blockText:SetText(("|T%s:16:16|t %s"):format(icon, name))
    bar:SetValue(db.hp / db.maxHP)
    local g, n = currentGuardian()
    G.setBossPlate(g, n)
    local staggered = g ~= nil and G.staggered()
    for i, t in ipairs(bar.ticks) do
        t:SetShown(g ~= nil)
        if g and G.staggerPassed(n) >= i then t:SetColorTexture(1, 0.82, 0, 1) else t:SetColorTexture(1, 1, 1, 0.55) end
    end
    if staggered then bar:SetStatusBarColor(1, 0.7, 0.15) else bar:SetStatusBarColor(0.85, 0.25, 0.2) end
    if g then
        if staggered then
            bar.text:SetText(("|cffffd100STAGGERED %ds|r  %s / %s"):format(math.ceil(db.gFight.staggerT), fmt(db.hp), fmt(db.maxHP)))
        else
            bar.text:SetText(("%s / %s  (+%.2g%%/s)"):format(fmt(db.hp), fmt(db.maxHP), nominalRegen() / db.maxHP * 100))
        end
        local left = G.timeLeft()
        bar.timer:SetText(G.clockText(math.ceil(left)))
        if left < 10 then bar.timer:SetTextColor(1, 0.25, 0.25) else bar.timer:SetTextColor(1, 1, 1) end
    else
        bar.text:SetText(fmt(db.hp) .. " / " .. fmt(db.maxHP))
        bar.timer:SetText("")
    end
    local mult, why = travelMult()
    refreshScene(mult)
    refreshStats(mult, why)
    refreshRows()
    refreshButtons()
    -- Fresh hardened rock can be far beyond your gear (ORECHIP keeps the ore coming, but depth
    -- crawls): say so once per expedition (db.liftHintRun = the Resurface count it was shown in).
    -- With Worn Shafts this only happens on new rock, where it's intended; riding up never pays
    -- more ore (pacing-fixes.md), so the hint no longer points at the lift.
    if db.liftHintRun ~= db.resurfaces and f:IsShown() and not g and not G.parked() and db.depth > T.tierSize then
        local dps = G.liveDPS()
        if dps > 0 and db.hp / dps > 60 then
            db.liftHintRun = db.resurfaces
            scene:Banner("Hardened rock - slow going, but every strike pays ore. Keep upgrading: next expedition this rock will be worn.",
                1, 0.82, 0)
        end
    end
end
end -- refresh

--------------------------------------------------------------------
-- Interactions
--------------------------------------------------------------------
-- Floating text for a blast (Dynamite, Sheep): orange BOOM, or PYROBLAST.
local function popBlast(dmg, crit, pyro, prefix)
    if pyro then popText((prefix or "") .. "PYROBLAST " .. fmt(dmg), 1, 0.3, 0.05)
    else popText((prefix or "") .. "BOOM " .. fmt(dmg) .. (crit and "!" or ""), 1, 0.55, 0.1) end
end
-- The extras on a hit: Dynamite, Cold Blood, Recklessness starting.
local function showHitExtras(hit, fromX)
    if not f:IsShown() then return end
    if hit.boom then
        scene:Dynamite(fromX, hit.pyro)
        popBlast(hit.boom, hit.boomCrit, hit.pyro)
    end
    if hit.cold then
        scene:ColdBlood()
        popText("Cold Blood! +" .. fmt(hit.cold), 0.5, 0.8, 1)
    end
    if hit.reckless then scene:Banner("Recklessness!", 1, 0.3, 0.2) end
end

rock:SetScript("OnClick", function()
    if G.rideT > 0 then return end -- in the lift cage
    local hit = mineClick()
    scene:Swing(hit.crit)
    if hit.slam then
        scene:Slam()
        popText(fmt(hit.dmg) .. "!!", 1, 0.5, 0.1)
    elseif hit.crit then
        popText(fmt(hit.dmg) .. "!", 1, 0.85, 0.1)
    else
        popText(fmt(hit.dmg), 1, 1, 1)
    end
    showHitExtras(hit)
    refresh()
end)

-- Gadget effects from the game loop (only drawn while the window is open).
onGadgetFx = function(kind, a, b, c)
    if not f:IsShown() then return end
    if kind == "mines" then
        scene:MinesGo(a, b, c)
        if b then popText(("Land Mines x%d!"):format(a), 1, 0.55, 0.1) end
    elseif kind == "sheep" then
        scene:Sheep(a, itemIcon(4384, "Spell_Nature_Polymorph"))
    elseif kind == "sheepBoom" then
        popBlast(a, b, c, "Baa! ")
    elseif kind == "dragon" then
        scene:DragonHit(a.crit)
        showHitExtras(a, "dragon")
    elseif kind == "grenade" then
        scene:Grenade()
    end
end

-- A new material (or the very first drill) gets a banner, and so does a gadget's new name.
local function announceUpgrade(u, before)
    if not f:IsShown() then return end
    if u.names then
        local now = upgradeName(u, G.lvl(u))
        if before > 0 and now ~= upgradeName(u, before) then scene:Banner(now .. "!", 1, 0.65, 0.2) end
        return
    end
    if not u.material then return end
    local mat = materialFor(db.lv[u.key])
    if mat ~= materialFor(before) or (u.key == "drill" and before == 0) then
        scene:Banner(mat.name .. " " .. u.material .. "!", rgb(mat.color))
        scene:Celebrate(mat.color)
    end
end

for _, row in ipairs(rows) do
    row.btn:SetScript("OnClick", function()
        local u = row.u
        if not u or isLocked(u) then return end
        local before = G.lvl(u)
        local limit
        if not IsShiftKeyDown() then
            local n, _, ok = buyPlan(u)
            if not ok then refresh() return end
            limit = n
        end
        if buy(u, true, limit) > 0 then
            sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
            announceUpgrade(u, before)
        end
        refresh()
    end)
end

amtBtn:SetScript("OnClick", function(_, button)
    local i = db.buyAmt or 1
    i = button == "RightButton" and (i - 2) % #BUY_AMOUNTS + 1 or i % #BUY_AMOUNTS + 1
    db.buyAmt = i
    sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    refresh()
end)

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
    local chosen = nextClass
    if not resurface() then return end
    if chosen and CLASS_BY_KEY[chosen] then db.class = chosen end
    lastLayer = nil
    gadgetNews = false
    sound("IG_QUEST_LIST_COMPLETE")
    scene:Banner("Back to the surface!", 0.4, 0.8, 1)
    refresh()
    if db.tp > 0 and ns.ShowTalents then ns.ShowTalents() end
end)
resurfaceBtn:SetScript("OnClick", function()
    if panel:IsShown() then panel:Hide() else panel:Show() end
end)

local function say(msg) print("|cff33ff99Stonedeep|r: " .. msg) end

-- Auto-Summon on/off (right-click Summon, /dig autosummon).
function G.toggleAuto()
    db.autoSummon = not db.autoSummon
    if not db.autoSummon then G.autoWait = 0 end
    say("Auto-Summon at the seal is " .. (db.autoSummon and "ON" or "OFF"))
    sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    refresh()
end
-- "|cffRRGGBBSealed by Hogger|r" for the sealing Guardian.
function G.sealText()
    local g = guardianInfo(G.nextGuardian())
    local c = g.color
    return ("|cff%02x%02x%02xSealed by %s|r%s"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255), g.short or g.name,
        G.asleep() and " |cff9999cc(asleep)|r" or "")
end
-- "Skullthumper sleeps - next expedition." (the Wake rule), for tooltips and chat.
function G.sleepText()
    local g = guardianInfo(G.nextGuardian())
    return ("%s sleeps - it will face you on your next expedition."):format(g.short or g.name)
end

-- Refund all gadgets (the button on the Gadgets tab).
LW.refund:SetScript("OnClick", function(self)
    local back = G.refundGadgets()
    if back > 0 then
        sound("IG_MAINMENU_OPTION_CHECKBOX_OFF")
        say(("gadgets refunded: %s Gyrochronatom%s back to spend."):format(G.gyroText(back), back == 1 and "" or "s"))
    end
    refresh()
    if GameTooltip:IsOwned(self) then self:GetScript("OnEnter")(self) end
end)

-- Summon and Retreat (also /dig summon, /dig retreat). Return true if something happened.
-- auto = Auto-Summon at the seal: quiet (no raid-warning sound every try).
function G.doSummon(auto)
    local g = G.summon(auto)
    if not g then return false end
    if not auto then sound("RAID_WARNING", "IG_QUEST_LIST_OPEN") end
    if f:IsShown() then
        shownSerial = blockSerial
        scene:SetLook(sceneLook())
        scene:Celebrate(g.color)
        if g.yell then
            -- A boss: heavy landing, the scene darkens, and its name, title and yell.
            scene:BossIntro()
            scene:Banner(("%s%s\n\"%s\""):format(g.name:upper(), g.title and ("\n" .. g.title) or "", g.yell), rgb(g.color))
        else
            scene:Banner(g.name .. " answers the call!", rgb(g.color))
        end
    end
    refresh()
    return true
end
-- Stagger: its yell, a knock-back and a burst in its colour.
G.onStagger = function(g)
    if not f:IsShown() then return end
    scene:Stagger(g.color)
    scene:Banner(("%s  |cffffffff(staggered: no healing, +%d%% damage taken)|r"):format(g.staggerYell or (g.name .. " staggers!"),
        floor((T.gStaggerMult - 1) * 100 + 0.5)), 1, 0.82, 0.2)
    sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
end
-- An encounter ended without a kill (Retreat, or the timer ran out): show it and say what's kept.
G.onWithdraw = function(g, frac, timedOut)
    local left = floor(frac * 100 + 0.5)
    local msg = timedOut and ("%s withdraws - %d%% HP left. It will be waiting."):format(g.name, left)
        or ("%s withdraws - %d%% HP left, kept until you Resurface."):format(g.name, left)
    local try = G.lastTry
    local auto = try and try.auto
    if not auto then sound("IG_QUEST_LIST_CLOSE", "IG_MAINMENU_OPTION_CHECKBOX_OFF") end
    if f:IsShown() then
        scene:Break() -- placeholder until the artist's withdraw effect exists
        shownSerial = blockSerial
        scene:SetLook(sceneLook())
        scene:Banner(msg, 0.8, 0.8, 0.8)
    elseif auto then
        -- Closed window, auto try: a progress line only when it took a real bite (no spam).
        if try.from - try.to >= T.gLogMin then
            say(("%s: %d%% -> %d%% (auto)"):format(g.name, floor(try.from * 100 + 0.5), left))
        end
    elseif timedOut then
        say(msg)
    end
    refresh()
end
function G.doRetreat()
    local g, frac = G.retreat()
    if not g then return false end
    G.onWithdraw(g, frac, false)
    return true
end
-- Nothing is lost by retreating any more (the HP is kept), so there's no confirmation.
function G.askRetreat() return G.doRetreat() end
summonBtn:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
        G.toggleAuto()
    elseif currentGuardian() then G.askRetreat()
    elseif G.canSummon() then G.doSummon() end
    if GameTooltip:IsOwned(self) then self:GetScript("OnEnter")(self) end
end)

onGadgetUnlocked = function(u)
    gadgetNews = (db.uTab or 1) ~= 2
    if f:IsShown() then
        scene:Banner("Schematic learned: " .. upgradeName(u, 0) .. "!", 1, 0.65, 0.2)
    else
        say(("Schematic learned: %s! It's on the Gadgets tab from now on."):format(upgradeName(u, 0)))
    end
end

onBreak = function(reward, kind, kill, how)
    if how == "seaforium" and f:IsShown() then scene:Seaforium() end
    local killText
    if kill then
        -- "Hogger slain! +1 talent point banked - Momentum x1.33" / "+1 Trophy (3/4)"
        local g = guardianInfo(kill.n)
        local gain = ""
        if kill.points and kill.points > 0 then
            gain = (" +%d talent point%s banked -"):format(kill.points, kill.points > 1 and "s" or "")
        elseif kill.trophy then
            local have = (db.trophies + db.trophyPending - 1) % T.trophyPerTP + 1
            gain = (" +1 Trophy (%d/%d)%s -"):format(have, T.trophyPerTP,
                G.runShare() < 1 and (", needs a %d min expedition"):format(floor(T.fullRun / 60 + 0.5)) or "")
        end
        killText = ("%s slain!%s Momentum x%.2f"):format(g.name, gain, momentumMult())
        if kill.capTo then killText = killText .. (" - Level cap %d -> %d"):format(kill.capFrom, kill.capTo) end
        if kill.first or kill.trophy then say(killText) end
        if kill.gyros and kill.gyros > 0 then
            say(("+%d Gyrochronatoms (first kill: %s) - spend them on the Gadgets tab."):format(kill.gyros, g.name))
            popText(("+%d Gyrochronatoms"):format(kill.gyros), 0.85, 0.7, 0.35)
        end
        -- A hardened stratum opens: say once in chat what changed (the banner shows it too).
        if kill.sealBroken and (kill.hardness or 1) > 1 then
            say(("Beyond %s's seal the rock is harder and richer: HP and ore x%s."):format(g.short or g.name, G.multText(kill.hardness)))
        end
        if kill.wakes then
            local w = guardianInfo(kill.wakes)
            say(("The deep stirs. %s will face you on your next expedition."):format(w.short or w.name))
        end
    end
    local reveal = kill and kill.sealBroken and (kill.hardness or 1) > 1
    if f:IsShown() then
        scene:Break()                -- burst in the old block's colors...
        shownSerial = blockSerial
        scene:SetLook(sceneLook())   -- ...then show the new block
        if kill then scene:Banner(killText, rgb(guardianInfo(kill.n).color)) end
        if kill and kill.sealBroken then
            scene:SealBreak()
            if reveal then
                -- "The seal breaks - Mithril Deposit lies beyond (hardened x2,500)"
                local beyond = layerFor(db.depth)
                scene:Banner(("The seal breaks - %s lies beyond (hardened x%s)"):format(beyond.vein, G.multText(kill.hardness)),
                    unpack(ORES[beyond.ore].color))
                scene:Celebrate(ORES[beyond.ore].color)
            else
                scene:Banner("The seal breaks - the shaft opens!", rgb(guardianInfo(kill.n).color))
            end
        end
        local layer = layerFor(G.workDepth())
        if lastLayer and layer ~= lastLayer and not reveal then
            scene:Banner("New layer: " .. layer.vein, unpack(ORES[layer.ore].color))
            scene:Celebrate(ORES[layer.ore].color)
        end
        lastLayer = layer
    end
    if kind == "guardian" then popText("+" .. fmt(reward), 1, 0.45, 0.2)
    elseif kind == "ooze" then popText("+" .. fmt(reward), 0.55, 1, 0.45)
    elseif kind == "rare" then popText("+" .. fmt(reward), 1, 0.55, 0)
    elseif kind == "gem" then popText("+" .. fmt(reward), 0, 1, 0.8)
    else popText("+" .. fmt(reward), 1, 0.82, 0) end
end

-- capped: this level-up reached the expedition cap. That banner shows once per expedition
-- (db.capRun = the Resurface count it was shown in); the bar turns gold either way.
onLevelUp = function(level, capped)
    if not f:IsShown() then return end
    if capped and db.capRun ~= db.resurfaces then
        db.capRun = db.resurfaces
        scene:Banner(("Level %d - expedition max!  +%d%% damage and ore"):format(level,
            floor(T.levelBonus * (level - 1) * 100 + 0.5)), 1, 0.82, 0.25)
        return
    end
    scene:Banner(("Level %d!  +%d%% damage and ore"):format(level, floor(T.levelBonus * (level - 1) * 100 + 0.5)), 0.75, 0.55, 1)
end

onSummonReady = function(g)
    if f:IsShown() then
        scene:Banner(("%s can be summoned!"):format(g.name), rgb(g.color))
    else
        say(("%s can be summoned. /dig summon when you're ready."):format(g.label))
    end
end

-- Returns true if the banner was shown (so it's only marked as seen when it really was).
onGuardianStuck = function()
    if not f:IsShown() then return false end
    local g = currentGuardian()
    if not g then return false end
    local need = G.neededPct(db.gFight.ratio)
    scene:Banner(need and ("Stalled: it heals as fast as you hit. You need about +%d%% damage."):format(need)
        or "Stalled: it heals as fast as you hit.", 1, 0.35, 0.3)
    return true
end

-- A beaten Guardian bows out as you pass its depth.
G.onTribute = function(g, ore, trophy, gyros)
    local text = ("%s pays Tribute: +%s ore, Momentum x%.2f%s"):format(g.name, fmt(ore), momentumMult(),
        trophy and " +1 Trophy" or "")
    if f:IsShown() then
        scene:Celebrate({ 1, 0.82, 0.2 }) -- placeholder until the artist's Tribute moment exists
        scene:Banner(text, 1, 0.82, 0.2)
        popText("+" .. fmt(ore), 1, 0.82, 0.2)
        if gyros and gyros > 0 then popText(("+%d Gyrochronatom%s (Tribute)"):format(gyros, gyros == 1 and "" or "s"), 0.85, 0.7, 0.35) end
    elseif trophy then
        say(text)
    end
end

-- The lift moved: the cage rides, the wall fades to the new layer. No "New layer" banner for it.
G.onRide = function(from, to, quiet)
    lastLayer = layerFor(to)
    if quiet or not f:IsShown() then return end
    local old = layerFor(from)
    shownSerial = blockSerial
    scene:SetLook(sceneLook())
    scene:LiftRide(to < from, old.wall, T.liftRide)
    scene:Banner(to == db.depth and not G.parked() and ("Down to the deepest: depth %d"):format(to)
        or ("Lift: depth %d"):format(to), 0.85, 0.75, 0.5)
end

onRubbleCapped = function()
    popText("Rubble picked clean", 0.6, 0.6, 0.6)
end

-- Animation + UI refresh (only runs while the window is visible)
do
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
    -- Stagger: a light sweeps along the HP bar once a second
    if db and G.staggered() then
        bar.sweepT = (bar.sweepT + dt) % 1
        bar.sweep:ClearAllPoints()
        bar.sweep:SetPoint("CENTER", bar, "LEFT", 220 * bar.sweepT, 0)
        bar.sweep:Show()
    elseif bar.sweep:IsShown() then
        bar.sweep:Hide()
    end
    uiAcc = uiAcc + dt
    if uiAcc >= 0.1 then uiAcc = 0; refresh() end
end)
end -- animation
f:SetScript("OnShow", function()
    rubblePending = 0 -- rubble earned while closed isn't popped all at once on opening
    refresh()
end)

--------------------------------------------------------------------
-- Game loop (always runs, even with the window closed)
--------------------------------------------------------------------
do
local ticker = CreateFrame("Frame")
local saveAcc = 0
ticker:SetScript("OnUpdate", function(_, dt)
    if not db then return end
    clock = clock + dt
    db.runTime = db.runTime + dt
    updateTravel(dt)
    if G.rideT > 0 then G.rideT = max(0, G.rideT - dt) end
    if slamPause > 0 then slamPause = slamPause - dt end
    if deepWoundsT > 0 then deepWoundsT = deepWoundsT - dt end
    if rhythmStacks > 0 and clock - lastClick > T.rhythmWindow then rhythmStacks = 0 end
    local dps = drillDPS()
    if dps > 0 then dealDamage(dps * travelMult() * dt, "drill", nil, T.gDrillFrac) end
    -- Seal training (miner-level.md): XP over time at the seal face, frame-rate independent.
    if not G.atCap() then
        local train = G.sealTrainRate()
        if train > 0 then addXP(train * dt) end
    end
    updateGadgets(dt)
    if db.kind == "guardian" then updateGuardian(dt) end
    -- Auto-Summon: at the seal (not parked, no fight, not regrouping) the Guardian is called
    -- again, even with the window closed. Never offline: this only runs while you're logged in.
    if G.autoWait > 0 then G.autoWait = max(0, G.autoWait - dt) end
    if db.autoSummon and db.kind ~= "guardian" and not db.liftAt and G.rideT <= 0 and G.autoWait <= 0
        and G.atSeal() and G.canSummon() and G.doSummon then
        G.doSummon(true)
    end
    -- Regroup cooldown after a timeout
    local rg = db.gRegroupUntil
    if type(rg) == "table" then
        rg.t = (tonumber(rg.t) or 0) - dt
        if rg.t <= 0 then db.gRegroupUntil = nil end
    end
    saveAcc = saveAcc + dt
    if saveAcc > 30 then saveAcc = 0; db.lastSeen = time() end
end)
end -- game loop

-- Totemic Mastery (foreman): buys the cheapest affordable tool every few seconds (never gadgets).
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
-- Auto-open state (a table, to stay under the 200-locals limit).
local AO = { suppressHide = false, autoOpened = false, userClosedFlight = false, hiddenForCombat = false,
             talentsHiddenWithMain = false }

-- Auto-hide (combat, landing) takes the talent window along, and auto-show brings it back.
local function hideQuietly()
    AO.suppressHide = true
    f:Hide()
    AO.suppressHide = false
    if ns.TalentsShown and ns.TalentsShown() then
        ns.HideTalents()
        AO.talentsHiddenWithMain = true
    end
end
local function showQuietly()
    f:Show()
    if AO.talentsHiddenWithMain and ns.ShowTalents then ns.ShowTalents() end
    AO.talentsHiddenWithMain = false
end

f:SetScript("OnHide", function()
    if not AO.suppressHide and isAirborne() then AO.userClosedFlight = true end
    AO.autoOpened = false
end)

C_Timer.NewTicker(1, function()
    if not db or not db.autoFly or InCombatLockdown() then return end
    if isAirborne() then
        if not f:IsShown() and not AO.userClosedFlight then
            showQuietly()
            AO.autoOpened = true
        end
    else
        AO.userClosedFlight = false
        if AO.autoOpened then hideQuietly() end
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
local updateMinimapButton
do -- (scoped: the main chunk is near the 200-locals limit)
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
        if G.parked() then
            GameTooltip:AddDoubleLine("Depth", ("%s %d (parked, deepest %d)"):format(G.liftIconText(14), db.liftAt, db.depth),
                1, 1, 1, 1, 1, 1)
        else
            GameTooltip:AddDoubleLine("Depth", tostring(db.depth), 1, 1, 1, 1, 1, 1)
        end
        if G.atSeal() then
            GameTooltip:AddLine(("%s (%d%%)"):format(G.sealText(), floor(G.savedHP(G.nextGuardian()) * 100 + 0.5)))
        end
        local resolve = G.resolveText()
        if resolve then GameTooltip:AddLine(resolve, 1, 0.82, 0.25, true) end
        if db.tp > 0 then GameTooltip:AddDoubleLine("Talent points", tostring(db.tp), 1, 1, 1, 0.2, 1, 0.2) end
        if db.gyrosEarned > 0 then
            GameTooltip:AddDoubleLine("Gyrochronatoms", ("%s  (%d earned)"):format(G.gyroText(db.gyros), db.gyrosEarned),
                1, 1, 1, 0.85, 0.7, 0.35)
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click to open or close.", 0.6, 0.6, 0.6)
    GameTooltip:AddLine("Drag to move. /dig minimap to hide.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
mm:SetScript("OnLeave", GameTooltip_Hide)

updateMinimapButton = function()
    if db.minimap.hide then mm:Hide() else mm:Show(); placeMinimapButton() end
end
end -- minimap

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
        if ns.TalentsUnlocked and not ns.TalentsUnlocked() then
            say("talents unlock when a Resurface pays your first talent point. Slay Guardians for points.")
        elseif ns.ToggleTalents then ns.ToggleTalents() end
    elseif msg == "summon" then
        if not G.doSummon() then
            if currentGuardian() then say("you're already fighting a Guardian.")
            elseif G.asleep() then say(G.sleepText())
            else
                local n = G.nextGuardian()
                if db.runBest >= G.summonDepth(n) and G.regroupLeft(n) > 0 then
                    say(("%s is regrouping: back in %d s."):format(guardianInfo(n).label, math.ceil(G.regroupLeft(n))))
                else
                    say(("%s can be summoned from depth %d (this run)."):format(guardianInfo(n).label, G.summonDepth(n)))
                end
            end
        end
    elseif msg == "lift" or msg:sub(1, 5) == "lift " then
        local arg = strtrim(msg:sub(6))
        if arg == "" then
            local stops = G.liftStops()
            if #stops == 0 then
                say("the lift opens once you pass depth 25 this run.")
            else
                local list = {}
                for _, d in ipairs(stops) do list[#list + 1] = d == db.liftAt and ("[" .. d .. "]") or tostring(d) end
                list[#list + 1] = (G.parked() and "deepest " or "[deepest ") .. db.depth .. (G.parked() and "" or "]")
                say(("lift stops: %s. You're at depth %d%s. /dig lift <depth>, up, down or deep.")
                    :format(table.concat(list, ", "), G.workDepth(), G.parked() and " (parked)" or ""))
            end
        else
            local target = (arg == "up" or arg == "down" or arg == "deep") and arg or tonumber(arg)
            if not target then say("/dig lift [up | down | deep | <depth>]")
            else
                if target == db.depth then target = "deep" end -- the frontier is "deepest", not a stop
                local ok, why = G.doLift(target)
                if ok then say(("lift: depth %d%s."):format(G.workDepth(), G.parked() and " (parked - no XP, no Guardians)" or ""))
                elseif why then say(why) end
            end
        end
    elseif msg == "autosummon" then
        G.toggleAuto()
    elseif msg == "retreat" then
        if not G.askRetreat() then say("no Guardian to retreat from.") end
    elseif msg == "wipe" then
        StaticPopup_Show("STONEDEEP_WIPE")
    elseif msg == "help" then
        say("/dig - toggle window, /dig talents - talent window, /dig summon - summon the lowest unbeaten Guardian, /dig retreat - leave a Guardian fight (its lost HP is kept this run), /dig lift [up|down|deep|<depth>] - ride the lift, /dig autosummon - Auto-Summon at a seal on/off, /dig auto - auto-open on flight paths, /dig combat - hide in combat, /dig minimap - show/hide minimap button, /dig wipe - erase all progress")
    else
        Stonedeep_Toggle()
    end
end

--------------------------------------------------------------------
-- Save data
--------------------------------------------------------------------
-- Save-data helpers live in a table (the main chunk is near the 200-locals limit).
local SV = {}
SV.DEFAULTS = {
    ore = 0, totalOre = 0, depth = 1, best = 1, runBest = 1,
    shards = 0, resurfaces = 0,
    autoFly = true, hideInCombat = true,
    xp = 0, bestLevel = 1, tp = 0, tpTotal = 0, runKills = 0, foreman = true,
    mines = 0, mineTimer = 0, uTab = 1, freeRespec = false,
    tpPending = 0, trophyPending = 0, trophies = 0, runTime = 0,
    gyros = 0, gyrosEarned = 0,
    autoSummon = true, -- Auto-Summon at the seal (sealGrace stays nil until the load check)
    liftBlocks = 0, -- blocks broken while parked (every 10th is Ooze); liftAt / frontierBlock default to nil
    chip = 0, runNewKills = 0, -- miner-level.md: ORECHIP share of the block paid; first kills this run
    resolve = 0, -- pacing-fixes.md (wornTo has no default: SV.migratePacing sets it for old saves)
    -- (lvlRework stays nil until SV.migrateLevels has run; capRun nil = cap banner not shown yet)
}
-- Saved tables every save needs (created empty, never shared between saves).
SV.TABLE_FIELDS = { "talents", "guardians", "gemsFound", "runZones", "runSlain", "unlocked", "procs", "schematics",
    "gHP", "gRubble", "gadgets", "gStagger" }
SV.PROC_FIELDS = { "dyn", "sheep", "crit", "blast" }

-- Saves from before classes: every rank stays where it is (keys didn't change). The active
-- class is the one holding the most ranks (ties: the first in CLASSES, Warrior). Anyone with
-- talents gets one free full reset, anywhere, and a one-time notice.
function SV.migrateClasses()
    if db.classVersion then return end
    local count, any = {}, false
    for key, r in pairs(db.talents) do
        if type(r) == "number" and r > 0 then
            any = true
            local c = CLASS_OF[key]
            if c then count[c] = (count[c] or 0) + r end
        end
    end
    local best, bestN = CLASSES[1].key, 0
    for _, c in ipairs(CLASSES) do
        if (count[c.key] or 0) > bestN then best, bestN = c.key, count[c.key] end
    end
    db.class = best
    if any then db.freeRespec, db.classNotice = true, true end
    db.classVersion = 1
end

StaticPopupDialogs["STONEDEEP_CLASSES"] = {
    text = "Stonedeep: talents are now classes. Your active class is %s.\n\nYou may reset all talents once for free (talent window), even deep down. Switching class only works at the surface (depth 24 or less, or right after a Resurface).",
    button1 = OKAY,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- Guardian rework (beaten for good, timed encounters). Runs on every load; the one-time part
-- is behind db.guardianVersion. Never touches kills, Trophies or other progress.
function SV.migrateGuardians()
    if db.gRegroupUntil ~= nil and type(db.gRegroupUntil) ~= "table" then db.gRegroupUntil = nil end
    local old = not db.guardianVersion
    if old then
        db.guardianVersion = 1
        if slainCount() > 0 then db.guardianNotice = true end
        db.summonReady, db.summonSeen = nil, nil -- recomputed from the new nextGuardian()
    end
    if db.kind ~= "guardian" or not db.guardian then return end
    local n = db.guardian
    if guardianKills(n) > 0 then
        -- An old repeat-kill fight: it withdraws at once and pays its Tribute.
        G.restoreStash()
        G.tribute(n)
        return
    end
    -- Keep the fight at the same HP fraction if Guardian HP was retuned since it was saved.
    local maxHP = guardianHP(n)
    if type(db.hp) ~= "number" or type(db.maxHP) ~= "number" or db.maxHP <= 0 then db.hp, db.maxHP = maxHP, maxHP end
    db.hp, db.maxHP = max(0, min(1, db.hp / db.maxHP)) * maxHP, maxHP
    if old then db.gFight.t = 0 end -- a fight from before timers starts its timer fresh
    -- a resumed fight (or one from before Stagger) doesn't stagger for lines it is already below
    G.markStaggerLines(n, db.hp / db.maxHP)
end

-- Permanent gadgets. Saves from before: the per-run gadget levels in db.lv are dropped (ore is
-- per run anyway, so nothing to refund), and the account gets the Gyrochronatoms its Guardians
-- would have paid: first kills, plus ~3 Tributes per past Resurface (all capped at what every
-- gadget at max costs). Levels start at 0 so the player builds them; a one-time notice says so.
-- Kills, talents, shards and everything else are untouched. New saves just get the version.
function SV.migrateGadgets()
    for _, u in ipairs(GADGETS) do
        db.lv[u.key] = nil -- only tools live in db.lv now (every load: harmless)
        if type(db.gadgets[u.key]) ~= "number" then db.gadgets[u.key] = 0 end
    end
    if db.gadgetVersion then return end
    db.gadgetVersion = 1
    local g, all = 0, 0
    for _, u in ipairs(GADGETS) do all = all + u.gyro * u.max * (u.max + 1) / 2 end
    for n, rec in pairs(db.guardians) do
        if type(n) == "number" and type(rec) == "table" and (rec.kills or 0) > 0 then g = g + G.firstGyros(n) end
    end
    g = min(all, g + 3 * (db.resurfaces or 0))
    if g > 0 then
        db.gyros, db.gyrosEarned = db.gyros + g, db.gyrosEarned + g
        db.gadgetNotice = g
    end
end

-- Land Mines keep arming while you're away, up to the stock cap.
function SV.armMinesOffline(away)
    local cap = G.mineCap()
    if cap <= 0 or away <= 0 then return end
    local t = away + db.mineTimer
    local arm = G.mineArmTime()
    db.mines = min(cap, db.mines + floor(t / arm))
    db.mineTimer = db.mines >= cap and 0 or (t % arm)
end

-- Average damage per second of the gadgets that work offline: Explosive Sheep and the
-- Mechanical Dragonling (crits averaged in, no Dynamite).
function SV.offlineGadgetDPS()
    local dps = 0
    if gl("sheep") > 0 then dps = dps + drillDPS() * G.sheepPower() / G.sheepEvery() end
    local frac = G.dragonFrac()
    if frac > 0 then
        local cc = min(1, critChance())
        dps = dps + clickDamage() * frac * T.dragonRate * (1 + cc * (critMultiplier() - 1))
    end
    return dps
end

-- Saves from before talents: credit the current run with XP for the depth it already
-- reached, and thank veterans with 5 talent points per past Resurface (max 40).
-- Shards are untouched, and no Guardian counts as slain.
function SV.migrateTalents()
    if db.talentVersion then return end
    local xp = 0
    for d = 1, db.runBest - 1 do xp = xp + blockXP(d) * 1.25 end
    db.xp = xp
    db.bestLevel = max(db.bestLevel, levelFor(xp))
    db.tp = min(40, 5 * db.resurfaces)
    db.tpTotal = db.tp
    db.talentVersion = 1
end

-- Miner level rework (miner-level.md). Every load: XP is clamped to this expedition's cap (a bad
-- value becomes 0). Once (db.lvlRework): the flood-era bestLevel is clamped too, and old saves get
-- one chat line. Kills, shards, talents, gadgets and Guardian HP are untouched.
function SV.migrateLevels()
    if type(db.xp) ~= "number" or db.xp ~= db.xp or db.xp < 0 then db.xp = 0 end
    db.xp = min(db.xp, G.capXP())
    if type(db.chip) ~= "number" then db.chip = 0 end
    if type(db.runNewKills) ~= "number" then db.runNewKills = 0 end
    if db.lvlRework then return end
    db.lvlRework = 1
    db.bestLevel = min(tonumber(db.bestLevel) or 1, G.levelCap())
    if db.totalOre > 0 then db.levelNotice = G.levelCap() end
end

-- Pacing fixes (pacing-fixes.md). Every load: Resolve and wornTo must be sane numbers, and the
-- hardness caches start empty. Once (no wornTo yet): old saves get 25 x their highest Guardian ever
-- slain (a seal they surely reached) and one chat line; new saves get 0. Nothing else is touched.
function SV.migratePacing()
    local r = tonumber(db.resolve)
    if not r or r ~= r or r < 0 then db.resolve = 0 else db.resolve = min(floor(r), T.resolveGrace + T.resolveMax) end
    local w = db.wornTo
    if type(w) ~= "number" or w ~= w or w < 0 or w == math.huge then
        local k = 0
        for n, rec in pairs(db.guardians) do
            if type(n) == "number" and type(rec) == "table" and (tonumber(rec.kills) or 0) > 0 and n > k then k = n end
        end
        db.wornTo = k * T.tierSize
        if db.wornTo > 0 then db.wornNotice = true end
    end
    G.hardCache, G.wornCache = {}, {}
end

-- Offline progress: drills earn ore at reduced efficiency (no depth gained).
-- During a Guardian fight they only scavenge rubble, and give no XP. Never summons on its own.
function SV.offlineProgress()
    if not db.lastSeen then return end
    local away = min(time() - db.lastSeen, offlineCap())
    if away <= 0 then return end
    -- The expedition clock counts offline time at offline efficiency.
    db.runTime = db.runTime + away * offlineEff()
    SV.armMinesOffline(away)
    -- The regroup cooldown runs out in real time.
    if type(db.gRegroupUntil) == "table" then
        db.gRegroupUntil.t = (tonumber(db.gRegroupUntil.t) or 0) - away
        if db.gRegroupUntil.t <= 0 then db.gRegroupUntil = nil end
    end
    local dps = drillDPS() + SV.offlineGadgetDPS()
    local eff = away * offlineEff() -- effective seconds
    local g = currentGuardian()
    if g and db.gFight then
        -- The encounter clock runs at offline efficiency. Drills only scavenge rubble from a
        -- Guardian while it's there; if its time runs out, it withdraws first and the drills
        -- mine normally for the rest.
        local left = G.timeLeft()
        local fightEff = min(eff, left)
        db.gFight.t = db.gFight.t + fightEff
        local before = db.ore
        if dps > 0 then addRubble(dps * fightEff) end
        rubblePending = 0
        local earned = db.ore - before
        if eff < left then
            if away > 60 and earned > 0 then
                say(("you're still fighting %s (%s left) - your drills scavenged |cffffd100%s|r ore of rubble.")
                    :format(g.label, G.clockText(G.timeLeft()), fmt(earned)))
            elseif away > 60 then
                say(("you're still fighting %s (%s left). /dig to fight on, or /dig retreat."):format(g.label, G.clockText(G.timeLeft())))
            end
            return
        end
        local wg, frac = G.endEncounter(true)
        -- The cooldown ran while you were away too.
        if type(db.gRegroupUntil) == "table" then
            db.gRegroupUntil.t = db.gRegroupUntil.t - (eff - fightEff) / offlineEff()
            if db.gRegroupUntil.t <= 0 then db.gRegroupUntil = nil end
        end
        if wg then
            say(("%s withdrew while you were away - %d%% HP left. It will be waiting."):format(wg.label, floor(frac * 100 + 0.5)))
        end
        eff = eff - fightEff
        away = eff / offlineEff()
    end
    if away <= 60 or dps <= 0 then return end
    local blocks = dps * eff / db.maxHP
    -- At the parked depth if parked, with Hard Going at the offline damage rate.
    local wd = G.workDepth()
    local earned = blocks * blockReward(wd, "normal") * G.hardGoing(wd, dps)
    addOre(earned)
    local journal = tr("travelJournal")
    if journal > 0 and not G.parked() then -- parked: no XP, so no Travel Journal
        -- At most one level's worth per login: drills chew through many blocks offline,
        -- and uncapped this turned 8 h into hundreds of talent points.
        local xp = min(blocks * blockXP(db.depth) * 0.50 * journal, xpToNext(levelFor(db.xp)))
        addXP(xp)
        say(("your drills mined |cffffd100%s|r ore and |cffbb88ff%s|r XP while you were away. /dig to play.")
            :format(fmt(earned), fmt(xp)))
    else
        say(("your drills mined |cffffd100%s|r ore while you were away. /dig to play."):format(fmt(earned)))
    end
end

-- Cartographer: a Survey Cache the first time you enter each zone during a run.
function SV.surveyZone()
    if not db or tr("cartographer") <= 0 or not GetRealZoneText then return end
    local zone = GetRealZoneText()
    if not usable(zone) or type(zone) ~= "string" or zone == "" or db.runZones[zone] then return end
    db.runZones[zone] = true
    -- During a Guardian fight the ore shares the rubble cap (only what's left of it is paid), so
    -- flying through new zones mid-fight can't farm ore. The XP is always paid.
    local blocks = T.cartoOre
    local g = currentGuardian()
    if g then
        blocks = min(blocks, max(0, T.gRubbleCap - db.gFight.rubble))
        db.gFight.rubble = db.gFight.rubble + blocks
    end
    local ore = blocks * blockReward(fightDepth(), "normal", g ~= nil) -- mid-fight: rubble, true hardness
    if not g then ore = ore * G.hardGoing(fightDepth()) end -- block ore: Hard Going applies
    addOre(ore)
    if not G.parked() then addXP(T.cartoXP * blockXP(db.depth)) end -- parked: no XP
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
        for k, v in pairs(SV.DEFAULTS) do if db[k] == nil then db[k] = v end end
        for _, k in ipairs(SV.TABLE_FIELDS) do if type(db[k]) ~= "table" then db[k] = {} end end
        SV.migrateTalents()
        SV.migrateClasses()
        if not CLASS_BY_KEY[db.class] then db.class = CLASSES[1].key end
        for _, k in ipairs(SV.PROC_FIELDS) do if type(db.procs[k]) ~= "number" then db.procs[k] = 0 end end
        if type(db.gFight) ~= "table" then db.gFight = freshFight() end
        for k, v in pairs(freshFight()) do if db.gFight[k] == nil then db.gFight[k] = v end end
        db.lv = db.lv or {}
        for _, u in ipairs(UPGRADES) do if not u.gadget then db.lv[u.key] = db.lv[u.key] or 0 end end
        SV.migrateGadgets()
        -- Idle rebalance: old saves keep their levels (the pick got weaker, the drill stronger);
        -- tell them once on login why. New saves just get the flag.
        if not db.rebalanceVersion then
            if db.totalOre > 0 then db.rebalanceNotice = true end
            db.rebalanceVersion = 1
        end
        -- Gadgets this run has already earned (saves from before gadgets, mid-run).
        checkUnlocks(false)
        -- Worn Shafts and Resolve: before anything below rolls a block (block HP reads db.wornTo).
        SV.migratePacing()
        -- The lift: a parked depth that isn't a valid stop any more (corrupt save, past the
        -- frontier, or somehow mid-fight) goes back to the frontier.
        if type(db.liftBlocks) ~= "number" then db.liftBlocks = 0 end
        if db.frontierBlock ~= nil and type(db.frontierBlock) ~= "table" then db.frontierBlock = nil end
        -- A frontier block saved before the last block-data change has the old HP: drop it (the
        -- ride down rolls a fresh one). Checked before anything below can restore it.
        if db.blockVersion ~= BLOCK_VERSION then db.frontierBlock = nil end
        if db.liftAt ~= nil and (db.kind == "guardian" or not G.isStop(db.liftAt)) then
            db.liftAt = nil
            if db.kind == "guardian" then db.frontierBlock = nil else G.restoreFrontier() end
        elseif db.liftAt == nil then
            db.frontierBlock = nil
        end
        -- Guardian Seals: a run already past its seal keeps going as before until the next
        -- Resurface (one chat line on login); everyone else is sealed at once.
        if db.sealGrace == nil then
            db.sealGrace = db.depth > G.sealDepth()
            if db.sealGrace then db.sealNotice = true end
        end
        -- The sleeping Guardian (db.runFirst, nil = none): only a Guardian number is valid. Saves
        -- from before it get nil, so a run already past Hogger isn't put to sleep retroactively.
        if db.runFirst ~= nil and type(db.runFirst) ~= "number" then db.runFirst = nil end
        -- New save, or a block from an older version: roll a fresh block at the same depth.
        -- Version 5 (hardened strata): a live Guardian fight is kept (SV.migrateGuardians rescales
        -- it to the same HP fraction) and the block it stashed is rolled fresh when it ends; a
        -- frontier block saved by the lift is dropped too, so no old-HP block survives anywhere.
        if db.maxHP and db.blockVersion ~= BLOCK_VERSION and db.kind == "guardian" and db.guardian then
            db.stash = nil -- G.restoreStash rolls a fresh block without a stash
            db.blockVersion = BLOCK_VERSION
        elseif not db.maxHP or db.blockVersion ~= BLOCK_VERSION or (db.kind == "guardian" and not db.guardian) then
            newBlock()
        end
        -- A stash only belongs to a Guardian fight.
        if db.stash ~= nil and (db.kind ~= "guardian" or type(db.stash) ~= "table") then db.stash = nil end
        SV.migrateGuardians()
        SV.migrateLevels()
        db.minimap = db.minimap or {}
        db.minimap.angle = db.minimap.angle or 220
        updateMinimapButton()
        if db.pos then
            f:ClearAllPoints()
            f:SetPoint(db.pos[1], UIParent, db.pos[2], db.pos[3], db.pos[4])
        end

    elseif event == "PLAYER_LOGIN" then
        SV.offlineProgress()
        db.lastSeen = time()
        if db.rebalanceNotice then
            db.rebalanceNotice = nil
            say(("the drill has been re-geared: it now does the heavy lifting, even while you travel. Guardians take %d%% from the drill and %d%% from your clicks. Your levels are kept.")
                :format(floor(T.gDrillFrac * 100 + 0.5), floor(T.gClickMult * 100 + 0.5)))
        end
        if db.guardianNotice then
            db.guardianNotice = nil
            say("Guardians have changed: once beaten, a Guardian stays beaten for good. Passing its depth pays a Tribute (half its ore, its XP, +1 Momentum). Summon now calls the lowest unbeaten one, every encounter is timed, and Guardians no longer tire - but the HP you take off one is kept until you Resurface. Your kills, Trophies and talents are kept.")
        end
        if db.gadgetNotice then
            say(("Gadgets are now permanent - you have %d Gyrochronatoms to spend on the Gadgets tab. Guardians pay more: first kills, and +1 for every Tribute.")
                :format(tonumber(db.gadgetNotice) or db.gyros))
            db.gadgetNotice = nil
        end
        if db.levelNotice then
            say(("Miner levels now cap each expedition: level %d for you, +%d for every Guardian you beat. At a seal face you train steadily instead of per block. Your kills, shards, talents and gadgets are kept.")
                :format(tonumber(db.levelNotice) or G.levelCap(), T.lvlCapPerKill))
            db.levelNotice = nil
        end
        if db.wornNotice then
            db.wornNotice = nil
            say("Old shafts are worn: rock you've dug before is faster now. Guardians are as tough as ever.")
        end
        if db.sealNotice then
            db.sealNotice = nil
            say("The deep has shifted: from your next expedition, unbeaten Guardians seal the shaft.")
        end
        if db.classNotice then
            db.classNotice = nil
            StaticPopup_Show("STONEDEEP_CLASSES", (CLASS_BY_KEY[db.class] or CLASSES[1]).name)
        end

    elseif event == "PLAYER_LOGOUT" then
        db.lastSeen = time()

    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        SV.surveyZone()

    elseif event == "PLAYER_REGEN_DISABLED" then
        if db.hideInCombat and f:IsShown() then
            AO.hiddenForCombat = true
            hideQuietly()
        end

    elseif event == "PLAYER_REGEN_ENABLED" then
        if AO.hiddenForCombat then
            AO.hiddenForCombat = false
            showQuietly()
        end
    end
end)

--------------------------------------------------------------------
-- Shared with Talents.lua (loaded after this file)
--------------------------------------------------------------------
ns.T = T
ns.CLASSES = CLASSES
ns.CLASS_BY_KEY = CLASS_BY_KEY
ns.CLASS_OF = CLASS_OF -- filled by Talents.lua
ns.setClassIcon = setClassIcon
ns.classColor = classColor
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
