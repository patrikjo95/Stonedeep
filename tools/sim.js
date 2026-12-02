// Simulates Stonedeep's economy run by run, with the real formulas and constants,
// to check Guardian pacing. Node, no dependencies.
//   node tools/sim.js [runs] [clicksPerSecond]       e.g.  node tools/sim.js 10 5
//
// The tables below are COPIES of the ones in Stonedeep.lua (T, GUARDIANS, UPGRADES, LAYERS)
// and Talents.lua (TALENTS). Keep them in sync when you change balance numbers.
//
// The simulated player: clicks at a steady rate (one click per step), always has the drill
// running, never travels (so no travel bonus), buys the upgrade with the best damage-or-ore
// gain per ore (and saves up for it), spends talent points as soon as they're paid using the
// PRIORITY list, turns the Foreman off (it buys better itself), summons the lowest unbeaten
// Guardian with the policy in playRun (PUSH= depths past its depth; timed encounters, HP kept
// for the run, Tributes from beaten ones), and Resurfaces after a full expedition once a new
// Guardian has died or two tries took nothing off it.
//   node tools/sim.js tune    retunes Guardian HP to the design's pace (see the tuner below)
//
// guardian-pacing.md (hardened strata, the Wake rule, Stagger, stratum shards) is ported in. Switches:
//   FPS=60      the game's drill break cap (25 blocks per frame); FPS=5 = the old sim (one hit per step)
//   LIFTSTUCK=1 the player rides the lift up from a frontier block that would take > stuckTime s (off by default since pacing-fixes.md)
//   STRATA=0 / STAGGER=0 / T_wakeFrom=99   turn hardened strata / Stagger / the Wake rule off
//   ORECHIP=0   turn off ORECHIP (in the addon since miner-level.md: blocks pay their ore as the damage lands)
//   TRACE=1     power once a minute
// pacing-fixes.md is ported in. Switches: SEALPAY=0 (old capped seal overflow), T_wornJ=1e300 (no wear),
//   T_resolveStep=0 (no Resolve), T_wakeFrom=3 (old Hogger gate), T_endlessHP=2500 (old endless HP).
// miner-level.md (expedition level cap, seal training, ORECHIP) is ported in. LVLCAP=0 plays the old
// uncapped level with per-block XP at the seal face (for before/after comparisons).

"use strict";

// ---- copied from Stonedeep.lua -------------------------------------------------------------
const T = {
  hpBase: 8, hpGrowth: 1.10, oreBase: 1, oreGrowth: 1.12, tierSize: 25,
  oozeEvery: 10, oozeHP: 5, oozeOre: 10, rareChance: 0.08, rareHP: 1.5, rareOre: 6,
  gemChance: 0.03, gemOre: 15, critMult: 3, shardBonus: 0.10, resurfaceDepth: 50,
  offlineEff: 0.5, fullRun: 2100, shardDepth: 1,
  xpBase: 10, xpDepthScale: 25, xpOoze: 3, xpRare: 2, xpGem: 3, xpGuardian: 10,
  levelBonus: 0.02, lvlBase: 20, lvlStep: 25,
  lvlCapBase: 20, lvlCapPerKill: 10, sealTrainXP: 2, // miner-level.md: cap = 20 + 10 per Guardian ever beaten; seal training XP/s = 2 x blockXP
  tpFirst: [0, 0, 2, 2, 2, 2, 3, 3], tpFirstEndless: 2, // guardian-pacing.md: kills come 2-3 runs apart
  trophyFrom: 3, trophyCap: 3, trophyPerTP: 4, momentum: 0.10, momentumCap: 15,
  gRubble: 0.10, gRubbleCap: 5, gOreBlocks: 30, gDpsWindow: 5, gStuckTime: 45, gLosingTime: 15,
  gDrillFrac: 0.30, gClickMult: 0.7, // vs Guardians: drill and Sheep do 30%, your own clicks (and their Dynamite) x0.7
  endlessRegen: 0.02,
  // Guardian pacing (guardian-pacing.md): hardened strata, one new Guardian per expedition, Stagger
  strataFrom: 3, strataGuard: 4, shardStrata: 0.5,
  // pacing-fixes.md: seal pay by damage, Worn Shafts, Resolve, endless HP, the Hogger gate, the gem gallery
  wakeFrom: 2, sealPay: 1, wornJ: 10, resolveStep: 0.5, resolveGrace: 1, resolveMax: 8, // resolveStep 0.25 -> 0.5 (retune: idle gaps > 6)
  endlessHP: 16, endlessGrowth: 1, liftGemMult: 2,
  gStaggerAt: [0.66, 0.33], gStaggerTime: 5, gStaggerMult: 1.5,
  // sim-only: after a first kill keep digging the new stratum until the next seal, or afterKill s, before Resurfacing
  afterKill: 900,
  // Guardian Seals (idle-depth.md): the frontier stops at 25n while Guardian n is unbeaten; at the
  // seal it is auto-summoned (gAutoWait s after a hopeless try: damage/heal < gAutoHopeless)
  seal: 1, gAutoWait: 120, gAutoHopeless: 0.5,
  loreReq: 30, loreBonus: 0.05, slamEvery: 20, slamMult: 15, slamPause: 0.75, gHealFloor: 0.8,
  gTimeBase: 60, gTimePer: 5, gRegroup: 20, lanternTime: 10, tributeOre: 0.5, oldFoesOre: 0.30, oldFoesTime: 15,
  rhythmWindow: 1.0, rhythmMax: 10, executeAt: 0.25, deepWoundsTime: 3,
  foremanBonus: 0.30, satchelBonus: 0.05,
  // class talents
  tierStep: 3, sweepingCarry: 0.25, recklessEvery: 60, recklessTime: 5, coldBloodEvery: 8, coldBloodMult: 3,
  firePower: 0.25, impact: 0.02, igniteFrac: 0.35, igniteTime: 4, blastWave: 0.15, arcanePower: 0.12,
  masterElements: 0.60, pyroEvery: 10, pyroMult: 5, pyroBlocks: 3,
  // sim-only: the summon policy (see playRun); lanternFrac: buy a Lantern level when it costs at most this share of the next pick level
  gPush: 10, gRetryPush: 5, gMinChip: 0.01, gMaxFails: 2, gGiveUp: 2700,
  // gadgets
  // gadgets: permanent, bought with Gyrochronatoms (gyros)
  gyroFirst: [4, 6, 8, 10, 12, 14, 16, 18], gyroFirstEndless: 20, gyroTribute: 1, gyroRagnaros: 50,
  dynBase: 0.03, dynPerLvl: 0.015, dynMult: 6, bootsPerLvl: 0.12, sieveGem: 0.008, sieveRare: 0.008,
  grenadeDmg: 0.12, grenadeFrom: 3, grenadeEvery: 10, grenadePause: 1.5,
  sheepBase: 30, sheepStep: 1.5, sheepSeconds: 8, sheepPerLvl: 0.15, sheepWalk: 1.2,
  dragonBase: 0.20, dragonPerLvl: 0.08, dragonRate: 0.6, seaforiumPerLvl: 0.04,
  mineArmBase: 40, mineArmPerLvl: 2.25, mineCapBase: 2, mineOozeOre: 0.05, mineGuardPct: 0.01, mineGuardPerLvl: 0.15, mineGuardCap: 0.15,
  // the lift and Hard Going
  hardGoingOn: false, // same switch as the addon (T_hardGoingOn=1 to test it)
  liftRide: 1.0, hgRef: 30, hgExp: 0.5, hgWindow: 10, // hgRef 20 in the design; 30 after this sim (Guardians 6-7 fell >10% later at 20)
  // sim-only lift policy: every liftEvery s (not in a fight) park at the best stop if the next upgrade
  // costs more than liftCost s of income, else push at the frontier
  liftEvery: 30, liftCost: 60,
  // sim-only: a player whose frontier block would take more than stuckTime s rides the lift up to the best stop
  // it can mine, and back down once the frontier takes under stuckTime / 2 (only with LIFTSTUCK=1)
  stuckTime: 60,
};
// SEAL=0: the old rules (no seals, drill 10% vs Guardians, push-past summon policy)
if (process.env.SEAL === "0") { T.seal = 0; T.gDrillFrac = 0.10; T.gClickMult = 2.0; }
// SEALPAY=0: the old seal overflow (whole blocks, at most the hit's 25-break cap: frame-rate bound)
if (process.env.SEALPAY === "0") T.sealPay = 0;
// Experiments: T_x=value overrides a constant, e.g.  T_grenadeDmg=0.05 node tools/sim.js
for (const [k, v] of Object.entries(process.env)) if (k.startsWith("T_")) T[k.slice(2)] = Number(v);
if (process.env.PUSH) T.gPush = Number(process.env.PUSH); // PUSH=20: summon 20 depths past a Guardian's depth
const GUARDIANS = [
  { name: "Timber Wolf",                hpBlocks: 8,     regen: 0.00 },
  { name: "Kobold Tunneler",            hpBlocks: 40,    regen: 0.01 },
  { name: "Hogger",                     hpBlocks: 7.0e5,   regen: 0.02 },
  { name: "Stonesplinter Skullthumper", hpBlocks: 3.0e4,   regen: 0.02 }, // pacing-fixes.md retune (was 6.4e4)
  { name: "Greater Rock Elemental",     hpBlocks: 100,     regen: 0.02 }, // was 265
  { name: "Dark Iron Taskmaster",       hpBlocks: 30,      regen: 0.02 }, // was 17
  { name: "Core Hound",                 hpBlocks: 150,     regen: 0.02 }, // was 300
  { name: "Firelord",                   hpBlocks: 600,     regen: 0.02 }, // was 2500
];
// SEAL=0 plays the old rules with the old (push-past) Guardian HP.
if (process.env.SEAL === "0") {
  [8, 40, 3.0e6, 2.0e8, 1.0e10, 1.5e11, 1.0e12, 7.0e12].forEach((v, i) => { GUARDIANS[i].hpBlocks = v; });
  T.endlessGrowth = 1e5; T.endlessHP = 7.0e12 * 1e5; T.sealPay = 0; T.wornJ = 1e300; T.resolveStep = 0;
  T.strataFrom = 99; T.wakeFrom = 99; T.shardStrata = 0; T.gStaggerAt = []; // none of guardian-pacing.md
}
// OLD=1: the rules before guardian-pacing.md (for COMPARE-style before/after runs in this sim)
if (process.env.OLD) {
  [8, 40, 1.1e4, 8.2e4, 2.0e5, 9.3e5, 1.5e6, 4.0e6].forEach((v, i) => { GUARDIANS[i].hpBlocks = v; });
  T.endlessGrowth = 100; T.endlessHP = 4.0e6 * 100; T.tpFirst = [0, 0, 1, 1, 1, 1, 2, 2]; T.tpFirstEndless = 1;
  T.sealPay = 0; T.wornJ = 1e300; T.resolveStep = 0;
  T.strataFrom = 99; T.wakeFrom = 99; T.shardStrata = 0; T.gStaggerAt = []; T.afterKill = 0;
}
// STRATA=0: no hardened strata (the rock past a seal is as before)
if (process.env.STRATA === "0") T.strataFrom = 99;
// STAGGER=0: no Stagger beats
if (process.env.STAGGER === "0") T.gStaggerAt = [];
const ENDLESS_NAMES = ["Molten Giant", "Lava Surger", "Ancient Core Hound", "Lava Annihilator"];
const UPGRADES = [
  { key: "pick", base: 15, growth: 1.13 },
  { key: "drill", base: 12, growth: 1.12 },
  { key: "crit", base: 100, growth: 1.6, max: 25 },
  { key: "fortune", base: 50, growth: 1.25 },
  // gadgets: guardian = whose first kill teaches it; cost of level L = gyro * L gyros;
  // cap = min(max, perKill * (Guardians slain - guardian + 1))
  { key: "dynamite",   gyro: 1, perKill: 2, max: 10, guardian: 1 },
  { key: "grenade",    gyro: 1, perKill: 2, max: 10, guardian: 2 },
  { key: "lantern",    gyro: 1, perKill: 1, max: 10, guardian: 3 },
  { key: "sieve",      gyro: 2, perKill: 1, max: 5,  guardian: 3 },
  { key: "boots",      gyro: 2, perKill: 1, max: 5,  guardian: 4 },
  { key: "sheep",      gyro: 2, perKill: 2, max: 10, guardian: 5 },
  { key: "landmine",   gyro: 2, perKill: 2, max: 10, guardian: 6 },
  { key: "dragonling", gyro: 3, perKill: 2, max: 10, guardian: 7 },
  { key: "seaforium",  gyro: 3, perKill: 1, max: 5,  guardian: 8 },
];
// NO=grenade,landmine leaves gadgets out (NO=all: none), to compare runs with and without them.
const NO = new Set((process.env.NO || "").split(",").filter(Boolean));
if (NO.has("all")) for (const u of UPGRADES) if (u.guardian) NO.add(u.key);
const COST_TALENT = { pick: ["journeymanSmith", 0.10], drill: ["cheapParts", 0.10], fortune: ["smelting", 0.10] };
// rare: does the layer have a rare vein. gems: its Gem Pocket item IDs.
const LAYERS = [
  { rare: false, gems: [774, 818, 1210] },
  { rare: true,  gems: [1210, 1206, 1705] },
  { rare: true,  gems: [1705, 1529, 3864] },
  { rare: true,  gems: [3864, 7909, 7910] },
  { rare: true,  gems: [7910, 12361, 12799, 12364] },
  { rare: false, gems: [12361, 12799, 12364, 12800, 12363] },
  { rare: false, gems: [11754, 12800, 12363] },
  { rare: false, gems: [12800, 12363] },
];
// ---- copied from Talents.lua: [class, tier, key, ranks] (class null = Mining profession) ---
const TALENTS = [
  ["warrior", 1, "heavySwing", 3], ["warrior", 1, "journeymanSmith", 2], ["warrior", 2, "rhythm", 2],
  ["warrior", 2, "execute", 2], ["warrior", 3, "sweeping", 2], ["warrior", 3, "masterSmith", 1],
  ["warrior", 4, "seismicSlam", 1], ["warrior", 5, "recklessness", 1],
  ["rogue", 1, "keenEdge", 3], ["rogue", 1, "richVeins", 2], ["rogue", 2, "shatter", 2],
  ["rogue", 2, "findMinerals", 2], ["rogue", 3, "overpower", 2], ["rogue", 3, "deepPockets", 1],
  ["rogue", 4, "satchel", 1], ["rogue", 5, "coldBlood", 1],
  ["hunter", 1, "huntersMark", 3], ["hunter", 1, "trophyHunter", 2], ["hunter", 2, "sunder", 2],
  ["hunter", 2, "siegeEngine", 2], ["hunter", 3, "deepWounds", 2], ["hunter", 3, "bounty", 1],
  ["hunter", 4, "trophyRoom", 1], ["hunter", 5, "oldFoes", 1],
  ["mage", 1, "firePower", 3], ["mage", 1, "impact", 2], ["mage", 2, "ignite", 2], ["mage", 2, "blastWave", 2],
  ["mage", 3, "arcanePower", 2], ["mage", 3, "masterElements", 1], ["mage", 4, "combustion", 1],
  ["mage", 5, "pyroblast", 1],
  ["shaman", 1, "overclock", 3], ["shaman", 1, "cheapParts", 2], ["shaman", 2, "reinforcedBit", 2],
  ["shaman", 2, "autoHammer", 2], ["shaman", 3, "overdrive", 2], ["shaman", 4, "arcaniteGears", 2],
  ["shaman", 5, "foreman", 1],
  ["druid", 1, "wanderlust", 3], ["druid", 1, "pathfinder", 2], ["druid", 2, "flightMaster", 2],
  ["druid", 2, "riding", 2], ["druid", 3, "bedroll", 2], ["druid", 3, "longHaul", 1],
  ["druid", 4, "travelJournal", 1], ["druid", 5, "cartographer", 1],
  [null, 0, "prospect", 2], [null, 0, "thickOoze", 1], [null, 0, "smelting", 2], [null, 0, "geologist", 1],
].map(([cls, tier, key, ranks]) => ({ cls, tier, key, ranks }));
const TALENT_BY_KEY = Object.fromEntries(TALENTS.map((t) => [t.key, t]));
// --------------------------------------------------------------------------------------------

// The simulated player's class (CLASS=mage node tools/sim.js) and talent order per class
// (sensible, not proven optimal). Mining comes after the class tree; points left over go into
// a second class (dormant, only to reach Lore's 40 points), then Lore soaks up everything.
// Druid does nothing for a player who never travels.
const CLASS = process.env.CLASS || "warrior";
const PRIORITIES = {
  warrior: [["heavySwing", 3], ["rhythm", 2], ["journeymanSmith", 2], ["execute", 2], ["sweeping", 2],
    ["masterSmith", 1], ["seismicSlam", 1], ["recklessness", 1]],
  rogue: [["keenEdge", 3], ["richVeins", 2], ["shatter", 2], ["findMinerals", 2], ["overpower", 2],
    ["deepPockets", 1], ["satchel", 1], ["coldBlood", 1]],
  hunter: [["huntersMark", 3], ["trophyHunter", 2], ["sunder", 2], ["siegeEngine", 2], ["deepWounds", 2],
    ["bounty", 1], ["trophyRoom", 1], ["oldFoes", 1]],
  mage: [["firePower", 3], ["impact", 2], ["arcanePower", 2], ["ignite", 2], ["blastWave", 2],
    ["masterElements", 1], ["combustion", 1], ["pyroblast", 1]],
  shaman: [["overclock", 3], ["cheapParts", 2], ["reinforcedBit", 2], ["autoHammer", 2], ["overdrive", 2],
    ["arcaniteGears", 2], ["foreman", 1]],
  druid: [["wanderlust", 3], ["flightMaster", 2], ["pathfinder", 2], ["riding", 2], ["bedroll", 2],
    ["longHaul", 1], ["travelJournal", 1], ["cartographer", 1]],
};
const MINING = [["prospect", 2], ["smelting", 2], ["thickOoze", 1], ["geologist", 1]];
const PRIORITY = [...PRIORITIES[CLASS], ...MINING,
  ...Object.entries(PRIORITIES).filter(([c]) => c !== CLASS).flatMap(([, p]) => p)];

// Small seeded RNG so results are repeatable.
let seed = Number(process.env.SEED) || 12345; // SEED=7 node tools/sim.js to try another random path
function random() { seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648; }

if (process.env.EG) T.endlessGrowth = Number(process.env.EG); // experiment: EG=2.5 node tools/sim.js
// experiment: HP=8,40,1600,... overrides the Guardians' hpBlocks (blank entries keep the table value)
if (process.env.HP) process.env.HP.split(",").forEach((v, i) => { if (v !== "" && GUARDIANS[i]) GUARDIANS[i].hpBlocks = Number(v); });
// TRAVEL=0.5: the player spends that share of the time on a flight path (default 0: standing still).
// Averaged in: drills (and Sheep) run at 1 + share * the flight-path bonus, XP gets Nature's Grace.
const TRAVEL = Number(process.env.TRAVEL) || 0;
// LIFT=1: the lift policy (see T.liftEvery). T_hgExp=0 turns Hard Going off (the old economy).
// COMPARE=1 node tools/sim.js [runs]: runs no-Hard-Going / push only / lift side by side.
const LIFT = !!process.env.LIFT;
const RUNS = Number(process.argv[2]) || 10;
const CPS = Number(process.argv[3]) || 5;
const DT = 1 / CPS;          // one step per 1/CPS s
// The game's drill hits every frame and each hit breaks at most 25 blocks (seal overflow too), so its
// break cap is 25 x FPS per second; one sim step stands for FPS * DT frames (FPS=5 = the old sim: one hit per step).
const FPS = Number(process.env.FPS) || 60;
const DRILL_BREAKS = 25 * Math.max(1, Math.round(FPS * DT));
// pacing-fixes.md: riding up is always a loss for ore now, so the stuck-lift policy is opt-in (LIFTSTUCK=1)
const LIFTSTUCK = !!process.env.LIFTSTUCK && !process.env.NOLIFT;
const ORECHIP = process.env.ORECHIP !== "0";
const LVLCAP = process.env.LVLCAP !== "0";
// Idle player: CLICKS=0 (clicks per second, default CPS: one per step); BUY_EVERY=300 shops only every
// 300 s (default: every step). TRAVEL=0.3 already mixes in flight-path time.
const CLICKS = process.env.CLICKS !== undefined ? Number(process.env.CLICKS) : CPS;
const BUY_EVERY = Number(process.env.BUY_EVERY) || 0;
const MAX_RUN = 4 * 3600;    // give up on a run after 4 h of play

// ---- account state (survives Resurface) ----
// gyros / gyrosEarned: Gyrochronatoms banked / ever earned; gadgetLv: permanent gadget levels.
// wornTo / resolve: pacing-fixes.md (the addon's db.wornTo / db.resolve); sealSeen: Guardians whose seal some run reached
const A = { shards: 0, tp: 0, tpTotal: 0, talents: {}, guardians: {}, gemsFound: new Set(), gyros: 0, gyrosEarned: 0, gadgetLv: {},
  wornTo: 0, resolve: 0, sealSeen: {} };
// ---- run state ----
let S;

// Only the active class's talents work (ALLCLASS=1: the old rules, everything active).
const tr = (k) => {
  const t = TALENT_BY_KEY[k];
  if (t && t.cls && t.cls !== CLASS && !process.env.ALLCLASS) return 0;
  return A.talents[k] || 0;
};
const gl = (k) => (S.lv[k] || 0);
const dynChance = (l = gl("dynamite")) => (l > 0 ? T.dynBase + T.dynPerLvl * l + T.impact * tr("impact") : 0);
const dynMult = (l = gl("dynamite")) => T.dynMult + Math.floor(2 * l / 5);
const grenadeMult = (l = gl("grenade")) => 1 + T.grenadeDmg * l;
const sheepEvery = (l = gl("sheep")) => (T.sheepBase - T.sheepStep * l) * (1 - T.blastWave * tr("blastWave"));
const sheepPower = (l = gl("sheep")) => T.sheepSeconds * (1 + T.sheepPerLvl * l);
const dragonFrac = (l = gl("dragonling")) => (l > 0 ? T.dragonBase + T.dragonPerLvl * l : 0);
const mineArmTime = (l = gl("landmine")) => T.mineArmBase - T.mineArmPerLvl * l;
const mineCap = (l = gl("landmine")) => (l > 0 ? T.mineCapBase + Math.floor(l / 2) : 0);
const mineGuardFrac = (n, l = gl("landmine")) => Math.min(T.mineGuardCap, n * T.mineGuardPct * (1 + T.mineGuardPerLvl * l));
const travelMult = (boots = gl("boots")) => 1 + TRAVEL * (1.5 + 0.40 * tr("flightMaster"))
  * (1 + 0.20 * tr("wanderlust")) * (1 + T.bootsPerLvl * boots);
// Average blast multiplier from Mage talents (Fire Power, Combustion, Pyroblast), for shopping.
const blastAvg = () => (1 + T.firePower * tr("firePower")) * (1 + Math.min(1, tr("combustion")) * (critMultiplier() - 1))
  * (tr("pyroblast") > 0 ? 1 + (T.pyroMult - 1) / T.pyroEvery : 1) * (1 + T.igniteFrac * tr("ignite"));
// Hardened strata (same as the addon's G.hardness): breaking Guardian n's seal (n >= strataFrom)
// multiplies the rock below it by J(n) = hpBlocks(n) / (1.1 * strataGuard); H(layer) = product above it.
const HP_MAX = 1e300;
const layerOf = (d) => Math.floor((d - 1) / T.tierSize) + 1;
let hardCache = [], wornCache = [];
function hardness(L) {
  if (hardCache[L] !== undefined) return hardCache[L];
  let h = 1;
  for (let n = T.strataFrom; n < L; n++) h = Math.min(HP_MAX, h * guardianInfo(n).hpBlocks / (1.1 * T.strataGuard));
  hardCache[L] = h;
  return h;
}
// Worn Shafts (the addon's G.wornHardness / G.hardAt): rock at depth <= A.wornTo counts each stratum at most x wornJ.
// fresh = true: the true hardness (Guardians, kill ore, rubble, Tributes).
function wornHardness(L) {
  if (wornCache[L] !== undefined) return wornCache[L];
  let h = 1;
  for (let n = T.strataFrom; n < L; n++) h = Math.min(HP_MAX, h * Math.min(guardianInfo(n).hpBlocks / (1.1 * T.strataGuard), T.wornJ));
  wornCache[L] = h;
  return h;
}
const hardAt = (d, fresh) => (!fresh && d <= A.wornTo ? wornHardness(layerOf(d)) : hardness(layerOf(d)));
const blockHP = (d, fresh) => Math.min(HP_MAX, T.hpBase * Math.pow(T.hpGrowth, d - 1) * hardAt(d, fresh));
// Resolve (the addon's G.resolveStacks / G.resolveMult)
const resolveStacks = () => Math.max(0, Math.min(T.resolveMax, Math.floor(A.resolve) - T.resolveGrace));
const resolveMult = () => 1 + T.resolveStep * resolveStacks();
const slainCount = () => Object.values(A.guardians).filter((k) => k > 0).length;
const shardMult = () => 1 + T.shardBonus * A.shards;
const levelMult = () => 1 + T.levelBonus * (S.level - 1); // same as the addon (S.level = G.level(), kept by addXP)
const loreMult = () => 1 + T.loreBonus * tr("lore");
const trophyMult = () => 1 + 0.05 * tr("trophyRoom") * slainCount();
const satchelMult = () => (tr("satchel") > 0 ? 1 + T.satchelBonus * A.gemsFound.size : 1);
const momentumMult = () => Math.pow(1 + T.momentum, Math.min(S.kills.length, T.momentumCap)); // Slayer's Momentum (kills + Tributes, capped)
const critChance = (l = S.lv.crit) => { const k = 0.03 * tr("keenEdge"); return Math.min(0.05 + 0.02 * l + k, 0.55 + k); };
const critMultiplier = () => T.critMult + 0.75 * tr("shatter");
const clickDamage = (l = S.lv.pick) => (1 + l) * 0.5 * Math.pow(2 + 0.15 * tr("masterSmith"), Math.floor(l / 10))
  * shardMult() * levelMult() * (1 + 0.20 * tr("heavySwing")) * loreMult() * trophyMult() * (1 + T.arcanePower * tr("arcanePower"))
  * momentumMult() * resolveMult();
function drillDPS(l = S.lv.drill, critL = S.lv.crit) {
  let dps = l * 1.5 * Math.pow(2 + 0.08 * tr("arcaniteGears"), Math.floor(l / 10))
    * shardMult() * levelMult() * (1 + 0.20 * tr("overclock") + 0.25 * tr("overdrive")) * loreMult() * trophyMult()
    * (1 + T.arcanePower * tr("arcanePower")) * momentumMult() * resolveMult();
  if (tr("foreman") > 0) dps *= 1 + T.foremanBonus;
  const h = tr("autoHammer");
  if (h > 0) dps *= 1 + Math.min(1, critChance(critL)) * 0.5 * h * (critMultiplier() - 1);
  return dps;
}
const fortuneMult = (l = S.lv.fortune) => 1 + 0.25 * l;
const rareChance = () => T.rareChance + 0.03 * tr("prospect") + T.sieveRare * gl("sieve");
// parked: the gem gallery (pacing-fixes.md), Gem Pockets x liftGemMult
const gemChance = () => (T.gemChance + 0.02 * tr("findMinerals") + T.sieveGem * gl("sieve")) * (S.liftAt != null ? T.liftGemMult : 1);
const blockXP = (d) => T.xpBase * (1 + d / T.xpDepthScale);
const xpForLevel = (L) => (L - 1) * (T.lvlBase + T.lvlStep * L / 2);
function levelFor(xp) { // same as the addon: solve the quadratic, then nudge for rounding
  const a = T.lvlStep / 2, b = T.lvlBase - a;
  let L = Math.max(1, Math.floor((-b + Math.sqrt(b * b + 4 * a * (T.lvlBase + xp))) / (2 * a)));
  while (xpForLevel(L + 1) <= xp) L++;
  while (L > 1 && xpForLevel(L) > xp) L--;
  return L;
}
// miner-level.md: the expedition cap (same as the addon's G.levelCap / G.capXP)
const levelCap = () => (LVLCAP ? T.lvlCapBase + T.lvlCapPerKill * slainCount() : Infinity);
const capXP = () => (LVLCAP ? xpForLevel(levelCap()) : Infinity);
// Resurface pay (same as the addon): L = share of a full expedition, k = highest Guardian slain.
const runShare = () => Math.min(1, S.t / T.fullRun); // the sim plays online only
const highestSlain = () => S.kills.reduce((a, k) => Math.max(a, k.n), 0);
// p = how far into the stratum below the deepest Guardian (this run) you dug: the next seal counts as half a Guardian
const stratumP = (k) => Math.max(0, Math.min(1, (S.runBest - T.tierSize * k) / T.tierSize));
const shardGain = () => { const k = highestSlain();
  return Math.floor((T.shardDepth + Math.pow(k + T.shardStrata * stratumP(k), 1.5)) * runShare()); };
const trophyGain = () => (runShare() >= 1 ? S.trophyPending : 0);
const canResurface = () => S.runBest >= T.resurfaceDepth;
const firstPoints = (n) => (n > GUARDIANS.length ? T.tpFirstEndless : (T.tpFirst[n - 1] || 0));
// Gadgets (same as the addon's levelCap / gyroCost).
const GADGETS = UPGRADES.filter((u) => u.guardian);
const gadgetCap = (u) => ((A.guardians[u.guardian] || 0) > 0 ? Math.min(u.max, u.perKill * (slainCount() - u.guardian + 1)) : 0);
const gyroCost = (u) => u.gyro * ((A.gadgetLv[u.key] || 0) + 1);
// Spend policy: Dynamite = Grenade > Lantern > Sieve > Sheep > Boots (travel only) > Land Mine >
// Dragonling > Seaforium. Buys the cheapest affordable level within the top two open tiers, and
// otherwise saves up for them.
const GYRO_TIERS = [["dynamite", "grenade"], ["lantern"], ["sieve"], ["sheep"], ["boots"], ["landmine"], ["dragonling"], ["seaforium"]];
function spendGyros() {
  for (;;) {
    const open = GYRO_TIERS.map((t) => t.map((k) => GADGETS.find((u) => u.key === k))
      .filter((u) => !NO.has(u.key) && !(u.key === "boots" && TRAVEL <= 0) && (A.gadgetLv[u.key] || 0) < gadgetCap(u)))
      .filter((t) => t.length > 0).slice(0, 2).flat();
    let best = null;
    for (const u of open) if (gyroCost(u) <= A.gyros && (!best || gyroCost(u) < gyroCost(best))) best = u;
    if (!best) return;
    A.gyros -= gyroCost(best);
    A.gadgetLv[best.key] = (A.gadgetLv[best.key] || 0) + 1;
    if (S) S.lv[best.key] = A.gadgetLv[best.key];
  }
}
function addGyros(n) { A.gyros += n; A.gyrosEarned += n; if (S) S.gyrosRun += n; spendGyros(); }
const upgradeCost = (u) => {
  const c = COST_TALENT[u.key];
  return Math.floor(u.base * Math.pow(u.growth, S.lv[u.key]) * (c ? 1 - c[1] * tr(c[0]) : 1));
};
const layerFor = (d) => LAYERS[Math.min(Math.floor((d - 1) / T.tierSize), LAYERS.length - 1)];

function guardianInfo(n) {
  if (n <= GUARDIANS.length) return GUARDIANS[n - 1];
  return { name: `${ENDLESS_NAMES[(n - GUARDIANS.length - 1) % ENDLESS_NAMES.length]} (${n * 25})`,
    hpBlocks: Math.min(HP_MAX, T.endlessHP * Math.pow(T.endlessGrowth, n - GUARDIANS.length - 1)), // pacing-fixes.md: their own HP
    regen: T.endlessRegen };
}
// Beaten for good: the next Guardian is the lowest unbeaten one (account-wide).
const nextGuardian = () => { let n = 1; while ((A.guardians[n] || 0) > 0) n++; return n; };
const encounterTime = (n) => T.gTimeBase + T.gTimePer * Math.min(n, GUARDIANS.length) + T.lanternTime * gl("lantern")
  + T.oldFoesTime * tr("oldFoes");
const killOre = (gd) => (T.gOreBlocks + 50 * tr("bounty")) * blockReward(gd, "normal", true) * (1 + 0.40 * tr("trophyHunter"));
const guardianXP = (gd) => T.xpGuardian * blockXP(gd) * (1 + 0.40 * tr("trophyHunter"));

function oreMult() {
  return fortuneMult() * shardMult() * levelMult() * (1 + 0.30 * tr("richVeins")) * loreMult() * trophyMult() * satchelMult()
    * momentumMult() * resolveMult();
}
function blockReward(d, kind, fresh) { // fresh: true hardness (Guardian ore, rubble, Tributes)
  let r = Math.min(HP_MAX, T.oreBase * Math.pow(T.oreGrowth, d - 1) * hardAt(d, fresh) * oreMult());
  if (kind === "ooze") r *= T.oozeOre + 10 * tr("thickOoze");
  else if (kind === "rare") r *= T.rareOre;
  else if (kind === "gem") r *= T.gemOre + 25 * tr("deepPockets");
  return r;
}
// A Guardian is fought as at its own depth 25n.
// The lift (same as the addon): S.liftAt = parked depth or null; work depth = where blocks come from.
const workDepth = () => (S.liftAt != null ? S.liftAt : S.depth);
// Guardian Seals (same as the addon's G.sealDepth / G.atSeal / G.held)
const sealDepth = () => nextGuardian() * T.tierSize;
const asleep = () => S.runFirst != null; // the Wake rule (the addon's G.asleep)
const atSeal = () => T.seal && S.depth >= sealDepth();
const held = () => S.liftAt != null || atSeal();
function heldBreak(kind) { // the count can be fractional since seal pay
  const b = S.liftBlocks; S.liftBlocks++;
  if (kind === "ooze") S.oozeOwed = false;
  if (Math.floor(S.liftBlocks / T.oozeEvery) > Math.floor(b / T.oozeEvery)) S.oozeOwed = true;
}
const fightDepth = () => (S.kind === "guardian" ? S.guardian * T.tierSize : workDepth());
// live damage per second (the addon: drill x travel + the last 10 s of clicks and blasts; here the average)
const liveDPS = () => totalDPS(S.lv, false);
function hardGoing(d, dps = liveDPS()) {
  if (dps <= 0) return 1;
  if (!T.hardGoingOn) return 1;
  return Math.min(1, Math.pow(T.hgRef / (blockHP(d) / dps), T.hgExp));
}
const oreRate = (d, dps = liveDPS()) => dps / blockHP(d) * blockReward(d, "normal") * hardGoing(d, dps);
// Expected ore per HP at depth d over the block kinds (Ooze every 10th, rare veins, Gem Pockets x gemMult), for the lift check.
function orePerHP(d, gemMult) {
  const baseGem = T.gemChance + 0.02 * tr("findMinerals") + T.sieveGem * gl("sieve");
  const rare = layerFor(d).rare ? rareChance() : 0, gem = (1 - rare) * baseGem * gemMult, p = 1 - 1 / T.oozeEvery;
  const hp = (1 - p) * T.oozeHP + p * (rare * T.rareHP + (1 - rare));
  const ore = (1 - p) * (T.oozeOre + 10 * tr("thickOoze")) + p * (rare * T.rareOre + gem * (T.gemOre + 25 * tr("deepPockets")) + (1 - rare - gem));
  return ore / hp * blockReward(d, "normal") / blockHP(d);
}
let LIFT_EX = null;
// Stops: 25n below the frontier whose Guardian is slain (account-wide).
function liftStops() { const r = []; for (let d = T.tierSize; d < S.depth; d += T.tierSize) r.push(d); return r; }
function liftTo(d) {
  if (S.kind === "guardian" || d === S.liftAt) return;
  if (S.liftAt == null) S.frontierBlock = { kind: S.kind, hp: S.hp, maxHP: S.maxHP, gem: S.gem, chip: S.chip, blockT: S.blockT };
  S.liftAt = d;
  S.igniteLeft = 0; S.igniteT = 0;
  if (d != null) newBlock();
  else {
    const f = S.frontierBlock; S.frontierBlock = null; newBlock();
    if (f) { S.kind = f.kind; S.hp = f.hp; S.maxHP = f.maxHP; S.gem = f.gem; S.chip = f.chip || 0; S.blockT = f.blockT; }
  }
  S.ride = T.liftRide; S.rides++;
}
const XP_KIND = { ooze: T.xpOoze, rare: T.xpRare, gem: T.xpGem };

function freshFight() { return { t: 0, best: 1, rubble: 0, stuck: false, losing: 0, still: 0, mark: 1, ratio: 0, dmg: [], heal: [], mined: false, staggerT: 0 }; }

function newBlock() {
  const d = workDepth();
  const layer = layerFor(d);
  let kind = "normal", hp = blockHP(d);
  S.guardian = null; S.gem = null; S.stash = null;
  const ooze = held() ? S.oozeOwed === true : d % T.oozeEvery === 0;
  if (ooze) { kind = "ooze"; hp *= T.oozeHP; }
  else if (layer.rare && random() < rareChance()) { kind = "rare"; hp *= T.rareHP; }
  else if (random() < gemChance()) { kind = "gem"; S.gem = layer.gems[Math.floor(random() * layer.gems.length)]; }
  S.kind = kind; S.maxHP = hp; S.hp = hp; S.chip = 0; S.blockT = S.t;
  S.fight = freshFight();
  S.grenadeAcc = 0;
}

// XP past the cap isn't banked (same as the addon's addXP). S.capAt: run time the cap was first reached.
function addXP(x) {
  const cap = capXP();
  if (S.xp >= cap) return;
  S.xp = Math.min(cap, S.xp + x * (1 + TRAVEL * 0.15 * tr("pathfinder")));
  S.level = Math.min(levelFor(S.xp), levelCap());
  if (S.xp >= cap && S.capAt == null) S.capAt = S.t;
}
// seal training XP per second (the addon's G.sealTrainRate): at the seal face, not parked, no fight, not riding
const sealTrainRate = () => (S.liftAt == null && S.kind !== "guardian" && S.ride <= 0 && atSeal()
  ? T.sealTrainXP * blockXP(S.depth) * (1 + 0.20 * tr("geologist")) : 0);

// Summon Guardian n (the next one): the current block waits in the stash.
// HP (S.gHP) and rubble (S.gRubble) are kept per Guardian for the run.
function summon() {
  if (S.liftAt != null) liftTo(null); // parked: ride down and summon
  const n = nextGuardian();
  S.stash = { kind: S.kind, hp: S.hp, maxHP: S.maxHP, gem: S.gem, chip: S.chip };
  S.kind = "guardian"; S.guardian = n; S.gem = null; S.chip = 0;
  S.maxHP = Math.min(HP_MAX, blockHP(n * T.tierSize, true) * guardianInfo(n).hpBlocks);
  const frac = S.gHP[n] === undefined ? 1 : S.gHP[n];
  S.hp = frac * S.maxHP;
  S.fight = freshFight(); S.grenadeAcc = 0;
  S.fight.best = S.fight.mark = S.fight.start = frac;
  // lines it's already below count as passed (the addon's G.markStaggerLines)
  S.gStagger[n] = Math.max(S.gStagger[n] || 0, T.gStaggerAt.filter((l) => frac < l).length);
  S.fight.rubble = S.gRubble[n] || 0;
  S.attempts[n] = (S.attempts[n] || 0) + 1;
}
// Timeout or retreat: keep HP and rubble for the run; a timeout starts the regroup cooldown.
function endEncounter(timedOut) {
  const n = S.guardian;
  S.gHP[n] = S.hp / S.maxHP; S.gRubble[n] = S.fight.rubble;
  if (timedOut) S.regroup = { n, t: T.gRegroup };
  S.longestFight = Math.max(S.longestFight, S.fight.t);
  const chip = S.fight.start - S.gHP[n];
  const g = guardianInfo(n);
  S.autoWait = (!timedOut || (g.regen > 0 && S.fight.ratio < T.gAutoHopeless)) ? T.gAutoWait : 0;
  const sl = S.seals[n]; if (sl) { sl.tries++; sl.hp.push(Math.round(S.gHP[n] * 100)); if (chip >= T.gMinChip) sl.prog = S.t; }
  restoreStash();
  return chip;
}
// Passing a beaten Guardian's depth (same as the addon's G.tribute).
function tribute(n) {
  if (!(A.guardians[n] > 0) || S.kills.some((k) => k.n === n)) return;
  S.ore += T.tributeOre * killOre(n * T.tierSize) * (1 + T.oldFoesOre * tr("oldFoes"));
  addXP(guardianXP(n * T.tierSize));
  if (n >= T.trophyFrom && S.trophyPending < T.trophyCap) S.trophyPending++;
  S.kills.push({ n, t: S.t, fight: 0, tribute: true });
  addGyros(T.gyroTribute);
}
// After a kill or a retreat: the stashed block comes back.
function restoreStash() {
  const s = S.stash;
  S.kind = s.kind; S.hp = s.hp; S.maxHP = s.maxHP; S.gem = s.gem; S.chip = s.chip || 0;
  S.guardian = null; S.stash = null;
  S.fight = freshFight(); S.grenadeAcc = 0;
}

// Gadgets: the schematic comes from Guardian u.guardian's first kill, kept for good (NO=... leaves some out).
function checkUnlocks() {
  for (const u of UPGRADES) {
    if (!u.guardian || S.unlocked[u.key] || NO.has(u.key)) continue;
    if ((A.guardians[u.guardian] || 0) > 0) S.unlocked[u.key] = true;
  }
}

function breakBlock(oreMul = 1, how) {
  const d = S.depth, kind = S.kind;
  if (kind === "guardian") {
    // paid at the Guardian's depth 25n; no depth gained, the stashed block comes back
    const n = S.guardian, gd = n * T.tierSize;
    S.ore += killOre(gd);
    addXP(guardianXP(gd));
    if (!A.guardians[n]) { S.tpPending += firstPoints(n); S.firstKills++; S.newKill = true; }
    else if (n >= T.trophyFrom && S.trophyPending < T.trophyCap) S.trophyPending++;
    const firstKill = !A.guardians[n];
    const opens = firstKill && atSeal() && S.depth === gd;
    if (firstKill && n === 3) { // regression: Hogger's numbers from the state that beat him
      const drill = drillDPS(), heal = guardianInfo(3).regen * S.maxHP * (1 - 0.20 * tr("sunder"));
      const one = clickDamage();
      S.hog = `drill L${S.lv.drill}, pick L${S.lv.pick}: heals ${heal.toPrecision(3)}/s; drill vs him standing ${(drill * T.gDrillFrac).toPrecision(3)}/s,`
        + ` flying ${(drill * T.gDrillFrac * 2.5).toPrecision(3)}/s, 3 cps clicks ${(one * T.gClickMult * 3).toPrecision(3)}/s`
        + `; at this power depth 76 / 99 blocks take ${(blockHP(76) / liveDPS()).toPrecision(3)} / ${(blockHP(99) / liveDPS()).toPrecision(3)} s`
        + ` (HP ${blockHP(76).toPrecision(3)} / ${blockHP(99).toPrecision(3)}); Skullthumper HP ${(blockHP(100, true) * guardianInfo(4).hpBlocks).toPrecision(3)},`
        + ` heals ${(guardianInfo(4).regen * blockHP(100, true) * guardianInfo(4).hpBlocks).toPrecision(3)}/s`;
    }
    A.guardians[n] = (A.guardians[n] || 0) + 1;
    if (firstKill) addGyros(n > GUARDIANS.length ? T.gyroFirstEndless : T.gyroFirst[n - 1]);
    // the Wake rule: after a first kill of n >= wakeFrom the deeper Guardians sleep until Resurface
    if (firstKill && n >= T.wakeFrom) S.bigFirsts++;
    if (firstKill) S.firstResolve.push({ n, stacks: resolveStacks() }); // pacing-fixes.md metric (b)
    if (firstKill && n >= T.wakeFrom && S.runFirst == null) S.runFirst = n;
    delete S.gStagger[n];
    S.kills.push({ n, t: S.t, fight: S.fight.t, tries: S.attempts[n] || 1 });
    delete S.gHP[n]; delete S.gRubble[n];
    S.longestFight = Math.max(S.longestFight, S.fight.t);
    if (opens) {
      S.stash = null; S.depth = gd + 1; S.runBest = Math.max(S.runBest, S.depth);
      S.liftBlocks = 0; S.oozeOwed = false;
      newBlock();
      const sl = S.seals[n]; if (sl) sl.open = S.t;
      // first-pass block time just below the broken seal, at the power that broke it
      S.strata.push({ n, open: S.t, t0: blockHP(gd + 1) / liveDPS(), reach: null });
      S.lastOpen = S.t;
    } else restoreStash();
    S.autoWait = 0;
    checkUnlocks();
    return;
  }
  S.longestBlock = Math.max(S.longestBlock, S.t - S.blockT);
  // ORECHIP: S.chip of the block's ore was paid as the damage landed; the break pays the rest (same as the addon)
  if (S.liftAt != null) {
    S.ore += blockReward(S.liftAt, kind) * hardGoing(S.liftAt) * Math.max(0, oreMul - (S.chip || 0));
    if (kind === "gem" && S.gem) A.gemsFound.add(S.gem);
    heldBreak(kind);
    newBlock();
    if (how !== "seaforium" && random() < T.seaforiumPerLvl * gl("seaforium")) breakBlock(1, "seaforium");
    return;
  }
  S.ore += blockReward(d, kind) * hardGoing(d) * Math.max(0, oreMul - (S.chip || 0));
  if (kind === "gem" && S.gem) A.gemsFound.add(S.gem);
  // the seal face: frontier stays, and (miner-level.md) no per-block XP: it trains over time instead
  if (atSeal()) {
    if (!LVLCAP) addXP(blockXP(d) * (XP_KIND[kind] || 1) * (1 + 0.20 * tr("geologist")));
    heldBreak(kind); newBlock(); return "seal";
  }
  addXP(blockXP(d) * (XP_KIND[kind] || 1) * (1 + 0.20 * tr("geologist")));
  S.depth = d + 1;
  S.runBest = Math.max(S.runBest, S.depth);
  for (const m of [25, 50, 75, 100, 150]) if (S.depth >= m && S.reach[m] === undefined) S.reach[m] = S.t;
  newBlock();
  checkUnlocks();
  if (d % T.tierSize === 0) tribute(d / T.tierSize);
  if (how !== "seaforium" && S.kind !== "guardian" && random() < T.seaforiumPerLvl * gl("seaforium")) breakBlock(1, "seaforium");
}

function guardianMult(fromDrill) {
  let m = (1 + 0.25 * tr("huntersMark")) * grenadeMult();
  if (S.fight.staggerT > 0) m *= T.gStaggerMult; // Stagger: it takes more from everything
  if (S.hp / S.maxHP < T.executeAt) m *= 1 + 0.40 * tr("execute");
  if (fromDrill) m *= 1 + 0.50 * tr("siegeEngine");
  return m;
}
// src: what dealt the damage, for the Guardian damage breakdown (click/blast/burn/drill/mine)
// noWindow: the Land Mine opener, kept out of the fight window like in the addon
function guardianHit(dmg, src, noWindow) {
  if (!noWindow) S.stepDmg += dmg;
  if (src) S.gStat[src] = (S.gStat[src] || 0) + dmg;
  const f = S.fight;
  if (f.rubble >= T.gRubbleCap) return;
  const fd = fightDepth();
  const blocks = Math.min(dmg / blockHP(fd, true) * T.gRubble, T.gRubbleCap - f.rubble);
  f.rubble += blocks;
  if (f.rubble >= T.gRubbleCap - 1e-9) f.rubble = T.gRubbleCap;
  S.ore += blocks * blockReward(fd, "normal", true);
}
// gMod scales the hit only against a Guardian (same as the addon)
function dealDamage(amount, source, maxBreaks = 25, gMod = 1) {
  if (S.ride > 0) return; // in the lift cage
  let breaks = 0;
  while (amount > 0 && breaks < maxBreaks) {
    const g = S.kind === "guardian";
    let mult = 1;
    if (g) mult = guardianMult(source === "drill") * gMod;
    else if (S.kind === "ooze" || S.kind === "rare") {
      if (source === "drill") mult = 1 + 0.40 * tr("reinforcedBit");
      else if (source === "blast") mult = 1 + T.masterElements * tr("masterElements");
    }
    const dmg = amount * mult;
    if (dmg >= S.hp) {
      amount -= S.hp / mult;
      if (g) guardianHit(S.hp, source);
      const at = breakBlock(); breaks++;
      if (at === "seal") { // the leftover (same as the addon's G.sealOverflow)
        // T.sealPay (pacing-fixes.md): paid by damage, fractional and uncapped, one multiplication, no XP.
        // Old rule: whole seal blocks, at most the hit's remaining breaks (frame-rate bound).
        const hp = blockHP(S.depth);
        let n = amount > 0 && hp > 0 ? amount / hp : 0;
        if (!T.sealPay) n = Math.min(Math.floor(n), maxBreaks - breaks);
        if (n > 0 && Number.isFinite(n)) {
          const ore = n * blockReward(S.depth, "normal") * hardGoing(S.depth);
          if (ore > 0) S.ore = Math.min(HP_MAX * 1e6, S.ore + ore);
          if (!LVLCAP && !T.sealPay) addXP(n * blockXP(S.depth) * (1 + 0.20 * tr("geologist"))); // miner-level.md: no seal XP
          // overflow doesn't advance the Ooze counter (same as the addon)
        }
        amount = 0;
      }
      if (g && source === "blast") amount = 0;
      if (source === "click") amount *= 1 + T.sweepingCarry * tr("sweeping");
    } else {
      S.hp -= dmg;
      // ORECHIP (the addon since miner-level.md): a block pays its ore as the damage lands, the break pays the rest
      if (ORECHIP && !g) {
        const f = Math.min(dmg / S.maxHP, 1 - S.chip);
        if (f > 0) { S.chip += f; S.ore += f * blockReward(workDepth(), S.kind) * (T.hardGoingOn ? hardGoing(workDepth()) : 1); }
      }
      if (g) guardianHit(dmg, source);
      amount = 0;
    }
  }
}

function blastPower(dmg) {
  dmg *= 1 + T.firePower * tr("firePower");
  if (tr("combustion") > 0) dmg *= critMultiplier(); // one rank: blasts always crit
  let pyro = false;
  if (tr("pyroblast") > 0) { S.blasts++; if (S.blasts % T.pyroEvery === 0) { dmg *= T.pyroMult; pyro = true; } }
  return [dmg, pyro];
}
function dealBlast(dmg, pyro, already = 0, gMod = 1) {
  dealDamage(dmg - already, "blast", pyro ? 1 + T.pyroBlocks : 2, gMod);
  if (tr("ignite") > 0) { S.igniteLeft += T.igniteFrac * tr("ignite") * dmg; S.igniteT = T.igniteTime; }
}

// auto = the Mechanical Dragonling's hit
function mineClick(auto) {
  let dmg;
  if (auto) dmg = clickDamage() * dragonFrac();
  else {
    if (tr("rhythm") > 0) {
      if (S.t - S.lastClick <= T.rhythmWindow) S.rhythm = Math.min(T.rhythmMax, S.rhythm + 1); else S.rhythm = 0;
    }
    S.lastClick = S.t;
    dmg = clickDamage() * (1 + 0.025 * tr("rhythm") * S.rhythm);
    if (tr("recklessness") > 0 && S.reckless <= 0 && S.t - S.recklessLast >= T.recklessEvery) {
      S.reckless = T.recklessTime; S.recklessLast = S.t;
    }
  }
  const crit = (!auto && S.reckless > 0) || random() < critChance();
  if (crit) {
    dmg *= critMultiplier();
    if (random() < 0.20 * tr("overpower")) dmg *= 2;
    if (S.kind === "guardian" && tr("deepWounds") > 0) S.deepWounds = T.deepWoundsTime;
    if (tr("coldBlood") > 0) {
      S.crits++;
      if (S.crits % T.coldBloodEvery === 0) {
        dmg *= T.coldBloodMult;
        let blocks = T.gemOre;
        if (S.kind === "guardian") { blocks = Math.min(blocks, Math.max(0, T.gRubbleCap - S.fight.rubble)); S.fight.rubble += blocks; }
        S.ore += blocks * blockReward(fightDepth(), "normal", S.kind === "guardian");
      }
    }
  }
  if (!auto && tr("seismicSlam") > 0) {
    S.slam++;
    if (S.slam >= T.slamEvery) { S.slam = 0; dmg *= T.slamMult; S.slamPause = T.slamPause; }
  }
  const boom = random() < dynChance();
  const gMod = auto ? 1 : T.gClickMult;
  dealDamage(dmg, "click", 25, gMod);
  if (boom) { const [b, pyro] = blastPower(dmg * dynMult()); dealBlast(b, pyro, dmg, gMod); }
}

function useMines() {
  if (S.kind === "guardian" && !S.fight.mined) {
    S.fight.mined = true;
    const n = S.mines;
    if (n <= 0 || gl("landmine") <= 0) return;
    S.mines = 0;
    const dmg = mineGuardFrac(n) * S.maxHP;
    if (dmg >= S.hp) { guardianHit(S.hp, "mine", true); breakBlock(); }
    else { S.hp -= dmg; guardianHit(dmg, "mine", true); S.fight.best = S.fight.mark = S.hp / S.maxHP; }
  } else if (S.kind === "ooze" && S.mines > 0 && gl("landmine") > 0) {
    S.mines--;
    breakBlock(1 + T.mineOozeOre * gl("landmine"), "mine");
  }
}
function updateGadgets(dt) {
  const cap = mineCap();
  if (cap > 0 && S.mines < cap) {
    S.mineTimer += dt;
    if (S.mineTimer >= mineArmTime()) { S.mineTimer -= mineArmTime(); S.mines++; }
  } else S.mineTimer = 0;
  useMines();
  if (gl("sheep") > 0) {
    S.sheepAcc += dt;
    if (S.sheepAcc >= sheepEvery() + T.sheepWalk) {
      S.sheepAcc = 0;
      const raw = sheepPower() * drillDPS() * travelMult();
      if (raw > 0) { const [b, pyro] = blastPower(raw); dealBlast(b, pyro, 0, T.gDrillFrac); }
    }
  }
  if (gl("dragonling") > 0) {
    S.dragonAcc += dt * T.dragonRate;
    while (S.dragonAcc >= 1) { S.dragonAcc -= 1; mineClick(true); }
  }
  if (S.grenadePause > 0) S.grenadePause -= dt;
  if (S.kind === "guardian" && gl("grenade") >= T.grenadeFrom) {
    S.grenadeAcc += dt;
    if (S.grenadeAcc >= T.grenadeEvery) { S.grenadeAcc = 0; S.grenadePause = T.grenadePause; }
  }
  if (S.igniteT > 0) {
    let burn = S.igniteLeft * Math.min(1, dt / S.igniteT);
    S.igniteT -= dt;
    if (S.igniteT <= 0) { burn = S.igniteLeft; S.igniteT = 0; }
    S.igniteLeft -= burn;
    if (burn > 0) dealDamage(burn, "burn", 1);
  }
  if (S.reckless > 0) S.reckless -= dt;
}

// No tiring any more: the encounter timer bounds the fight (same as the addon).
function guardianRegen() {
  if (S.kind !== "guardian" || S.slamPause > 0 || S.grenadePause > 0 || S.fight.staggerT > 0) return 0;
  let r = guardianInfo(S.guardian).regen * S.maxHP * (1 - 0.20 * tr("sunder"));
  if (S.deepWounds > 0) r *= 1 - 0.15 * tr("deepWounds");
  return r;
}

// Same stuck ("stalled") test as the addon: fight >= 45 s and losing on the 5 s window for 15 s.
function updateGuardian(dt) {
  const f = S.fight;
  // Stagger (same as the addon's G.checkStagger): crossing 66% / 33% HP, once per Guardian per run
  if (f.staggerT > 0) {
    f.staggerT = Math.max(0, f.staggerT - dt);
    if (f.staggerT <= 0) f.calmAt = f.t + T.gDpsWindow; // keep the stagger window out of the ratio a while longer
  } else {
    const passed = S.gStagger[S.guardian] || 0, line = T.gStaggerAt[passed];
    if (line !== undefined && S.hp / S.maxHP < line) { S.gStagger[S.guardian] = passed + 1; f.staggerT = T.gStaggerTime; S.staggers++; }
  }
  const heal = guardianRegen();
  // heals faster the more hurt it is; the window counts the full rate (same as the addon)
  const shape = T.gHealFloor + (1 - T.gHealFloor) * (1 - S.hp / S.maxHP);
  S.hp = Math.min(S.maxHP, S.hp + heal * shape * dt);
  f.dmg.push(S.stepDmg); f.heal.push(heal * dt);
  const keep = Math.round(T.gDpsWindow / dt);
  if (f.dmg.length > keep) { f.dmg.shift(); f.heal.shift(); }
  f.t += dt;
  f.best = Math.min(f.best, S.hp / S.maxHP);
  const span = Math.max(1, Math.min(f.t, T.gDpsWindow));
  const dps = f.dmg.reduce((a, b) => a + b, 0) / span, hps = f.heal.reduce((a, b) => a + b, 0) / span;
  // a Stagger and the window after it hold the ratio and the losing clock still (same as the addon)
  const calm = !(f.staggerT > 0) && f.t >= (f.calmAt || 0);
  if (calm && hps > 0 && f.t >= T.gDpsWindow) {
    const r = dps / hps;
    f.ratio = f.ratio > 0 ? f.ratio + (r - f.ratio) * Math.min(1, dt / 10) : r;
  }
  if (calm) f.losing = dps < hps ? f.losing + dt : 0;
  if (f.best < f.mark - 0.005) { f.mark = f.best; f.still = 0; } else f.still += dt;
  const heals = guardianInfo(S.guardian).regen > 0;
  f.stuck = heals && f.t >= T.gStuckTime && (f.losing >= T.gLosingTime || f.still >= T.gLosingTime);
  if (f.stuck && !S.firstStuck) S.firstStuck = { t: S.t, n: S.guardian };
}

// ---- the player's choices ----
// Average click damage per second; vsGuardian: manual clicks get gClickMult, the Dragonling doesn't.
function avgClickDPS(lv, vsGuardian) {
  const cc = critChance(lv.crit), cm = critMultiplier(), op = 0.20 * tr("overpower");
  const one = clickDamage(lv.pick) * (1 + cc * (cm * (1 + op) - 1));
  let d = one * (1 + 0.025 * tr("rhythm") * T.rhythmMax);
  if (tr("seismicSlam") > 0) d *= 1 + (T.slamMult - 1) / T.slamEvery;
  d = d * CLICKS * (vsGuardian ? T.gClickMult : 1) + one * dragonFrac(lv.dragonling || 0) * T.dragonRate;
  return d * (1 + dynChance(lv.dynamite || 0) * (dynMult(lv.dynamite || 0) * blastAvg() - 1));
}
// Damage per second against what's in front of you: a block, or (vsGuardian) a Guardian, which
// resists the drill and Sheep (gDrillFrac) and takes gClickMult from manual clicks.
function totalDPS(lv, vsGuardian) {
  const drill = drillDPS(lv.drill, lv.crit) * travelMult(lv.boots || 0);
  const sh = lv.sheep || 0;
  const sheep = sh > 0 ? drill * sheepPower(sh) * blastAvg() / (sheepEvery(sh) + T.sheepWalk) : 0;
  if (vsGuardian) return avgClickDPS(lv, true) + (drill * (1 + 0.50 * tr("siegeEngine")) + sheep) * T.gDrillFrac;
  return avgClickDPS(lv, false) + drill + sheep;
}
// Best gain per ore: damage gain for pick/drill/crit and the damage gadgets, ore gain for
// Prospector's Eye, Gem Sieve and Land Mines (rough estimates). Rocket Boots do nothing here.
function bestUpgrade(cheapest) {
  const vsG = S.kind === "guardian"; // value upgrades by the damage that hits the current target
  const base = totalDPS(S.lv, vsG);
  let best = null;
  for (const u of UPGRADES) {
    if (u.max && S.lv[u.key] >= u.max) continue;
    if (u.guardian) continue; // gadgets are bought with gyros (spendGyros)
    const l = S.lv[u.key];
    const cost = upgradeCost(u);
    let gain;
    if (u.key === "fortune") gain = 0.25 / fortuneMult();
    else { const lv = { ...S.lv, [u.key]: l + 1 }; gain = totalDPS(lv, vsG) / base - 1; }
    const value = cheapest ? -cost : gain / cost;
    if (!best || value > best.value) best = { u, cost, value };
  }
  return best;
}
function shop(anyAffordable) {
  for (let i = 0; i < 2000; i++) {
    const b = bestUpgrade(anyAffordable);
    if (!b || b.cost > S.ore) return;
    S.ore -= b.cost; S.spent += b.cost; S.lv[b.u.key]++;
  }
}

// Ranks as learned (dormant classes count), for tier and Lore requirements.
const rawRank = (k) => A.talents[k] || 0;
const spentIn = (cls) => TALENTS.filter((t) => t.cls === cls).reduce((a, t) => a + rawRank(t.key), 0);
const spentTotal = () => TALENTS.reduce((a, t) => a + rawRank(t.key), 0);
function spendTalents() {
  while (A.tp > 0) {
    let learned = false;
    for (const [key, target] of PRIORITY) {
      const t = TALENT_BY_KEY[key];
      if (rawRank(key) < Math.min(target, t.ranks) && (!t.cls || spentIn(t.cls) >= T.tierStep * (t.tier - 1))) {
        A.talents[key] = rawRank(key) + 1; A.tp--; learned = true; break;
      }
    }
    if (!learned) {
      if (spentTotal() >= T.loreReq) { A.talents.lore = rawRank("lore") + 1; A.tp--; } else break;
    }
  }
}

// One run with the summon policy: summon the lowest unbeaten Guardian n once depth >= 25n + gPush
// (+ gRetryPush per failed try) and it isn't regrouping. Each encounter is timed; on a timeout its
// HP is kept. A try that took off less than gMinChip of its HP is a fail: mine gRetryPush more
// depths, and try again. It keeps going while its tries keep chipping, up to gMaxFails fails (2:
// the design's "stops getting it lower -> Resurface"; T_gMaxFails=99 T_gRetryPush=10 for a player who
// keeps digging) or gGiveUp seconds of run time: then no more tries. Resurface once the run
// is a full expedition (fullRun) and either a new Guardian (first kill ever) has died or it gave up.
function playRun(stopAt) {
  const lv = {};
  for (const u of UPGRADES) lv[u.key] = u.guardian ? (A.gadgetLv[u.key] || 0) : 0; // gadgets are kept
  S = { depth: 1, runBest: 1, ore: 0, xp: 0, lv, t: 0, unlocked: {},
    lastClick: -100, rhythm: 0, slam: 0, slamPause: 0, deepWounds: 0, stepDmg: 0, kills: [], firstKills: 0,
    mines: 0, mineTimer: 0, sheepAcc: 0, dragonAcc: 0, grenadeAcc: 0, grenadePause: 0, igniteLeft: 0, igniteT: 0,
    reckless: 0, recklessLast: -1000, crits: 0, blasts: 0, gStat: {},
    tpPending: 0, trophyPending: 0, reach: {}, firstStuck: null, stash: null, newKill: false, longestFight: 0, fails: 0, extra: {},
    gHP: {}, gRubble: {}, regroup: null, attempts: {}, wallAt: null, gyrosRun: 0,
    seals: {}, autoWait: 0, oozeOwed: false, liftAt: null, liftBlocks: 0, frontierBlock: null, ride: 0, rides: 0, parkedT: 0, liftAcc: 0, spent: 0,
    tbOver: { 20: 0, 49: 0, 74: 0, 100: 0 }, tbT: 0, exA: null,
    runFirst: null, stuckParks: 0, bigFirsts: 0, gStagger: {}, staggers: 0, strata: [], lastOpen: null,
    level: 1, capAt: null, longestBlock: 0, blockT: 0,
    // pacing-fixes.md: the wall at the start of the run, whether an earlier run reached its seal, Resolve at first kills
    wallN: nextGuardian(), wallSeen: !!A.sealSeen[nextGuardian()], firstResolve: [] };
  spendGyros();
  checkUnlocks();
  newBlock();
  let reason = "done";
  while (true) {
    S.stepDmg = 0;
    // an idle player still clicks (and shops) at the start of a run until the first drill is bought
    const opening = S.lv.drill < 1;
    if (opening && CLICKS < CPS) { // an idle player buys its first drill as soon as it can (then stops clicking)
      const du = UPGRADES.find((u) => u.key === "drill"), c = upgradeCost(du);
      if (S.ore >= c) { S.ore -= c; S.spent += c; S.lv.drill = 1; }
    }
    S.clickAcc = (S.clickAcc || 0) + (opening ? CPS : CLICKS) * DT;
    while (S.clickAcc >= 1) { S.clickAcc -= 1; mineClick(); }
    const dps = drillDPS();
    if (dps > 0) dealDamage(dps * travelMult() * DT, "drill", DRILL_BREAKS, T.gDrillFrac);
    if (LVLCAP) { const train = sealTrainRate(); if (train > 0) addXP(train * DT); } // seal training (miner-level.md)
    updateGadgets(DT);
    if (S.kind === "guardian") updateGuardian(DT);
    if (S.slamPause > 0) S.slamPause -= DT;
    if (S.deepWounds > 0) S.deepWounds -= DT;
    if (S.regroup && (S.regroup.t -= DT) <= 0) S.regroup = null;
    if (S.ride > 0) S.ride -= DT;
    if (S.autoWait > 0) S.autoWait -= DT;
    S.t += DT;
    // TRACE=1: power once a minute (how fast a run snowballs)
    if (process.env.TRACE && Math.floor(S.t / 60) !== Math.floor((S.t - DT) / 60)) {
      console.log(`        t ${(S.t / 60).toFixed(0)}m depth ${S.depth} pick ${S.lv.pick} drill ${S.lv.drill} lvl ${S.level}/${levelCap()}`
        + ` dps ${totalDPS(S.lv, false).toPrecision(3)} vsG ${totalDPS(S.lv, true).toPrecision(3)} block ${blockHP(S.depth).toPrecision(3)}`);
    }
    // seal log: when each seal was reached and how long it held
    if (T.seal && S.kind !== "guardian" && atSeal()) {
      const n = nextGuardian();
      if (!S.seals[n]) S.seals[n] = { reach: S.t, tries: 0, waits: 0, hp: [], prog: S.t, open: null, dps: totalDPS(S.lv, false) };
    }
    if (S.liftAt != null) S.parkedT += DT;
    // pacing-fixes.md: ore per HP one stop up vs the frontier, once, from a real state (expect ~0.64, ~0.74 parked)
    if (!LIFT_EX && S.kind !== "guardian" && S.liftAt == null && S.depth >= 50 && S.depth % T.tierSize === 0) {
      const stop = S.depth - T.tierSize; // one stop up
      if (stop) LIFT_EX = { front: S.depth, stop, plain: orePerHP(stop, 1) / orePerHP(S.depth, 1), gallery: orePerHP(stop, T.liftGemMult) / orePerHP(S.depth, 1) };
    }
    // How often Hard Going bites: share of (non-fight) time the frontier block takes > 20/49/100 s.
    if (S.kind !== "guardian") {
      const tB = blockHP(S.depth) / liveDPS();
      S.tbT += DT;
      for (const k of [20, 49, 74, 100]) if (tB > k) S.tbOver[k] += DT;
    }
    // The lift policy (LIFT=1).
    // A stuck frontier (stuckTime): ride up to the best stop that can be mined, and back down when strong enough.
    // Checked when the player looks (every liftEvery s, or on an idle player's shopping round).
    if (LIFTSTUCK && !LIFT && S.kind !== "guardian" && (BUY_EVERY ? (S.buyAcc || 0) + DT >= BUY_EVERY : (S.stuckAcc = (S.stuckAcc || 0) + DT) >= T.liftEvery)) {
      S.stuckAcc = 0;
      const dps = liveDPS();
      const tFront = blockHP(S.depth) / dps;
      if (S.liftAt == null && tFront > T.stuckTime) {
        let best = null, bestR = -1;
        for (const d of liftStops()) { if (blockHP(d) / dps <= T.stuckTime) { const r = oreRate(d, dps); if (r > bestR) { best = d; bestR = r; } } }
        if (best === null && liftStops().length) best = liftStops()[0];
        if (best !== null) { liftTo(best); S.stuckParks++; }
      } else if (S.liftAt != null && tFront <= T.stuckTime / 2) liftTo(null);
    }
    if (LIFT && S.kind !== "guardian" && (S.liftAcc += DT) >= T.liftEvery) {
      S.liftAcc = 0;
      const dps = liveDPS();
      const cands = [...liftStops(), S.depth];
      let best = S.depth, bestR = -1;
      for (const d of cands) { const r = oreRate(d, dps); if (r > bestR) { best = d; bestR = r; } }
      const nx = bestUpgrade(false);
      const income = oreRate(workDepth(), dps);
      const target = nx && nx.cost > T.liftCost * income ? best : S.depth;
      if (best !== S.depth && !S.exA) {
        S.exA = { t: S.t, front: S.depth, dps, tB: blockHP(S.depth) / dps, hg: hardGoing(S.depth, dps),
          frontRate: oreRate(S.depth, dps), stop: best, stopRate: bestR };
      }
      liftTo(target === S.depth ? null : target);
    }

    const stuck = S.kind === "guardian" && S.fight.stuck && S.fight.rubble >= T.gRubbleCap;
    // once stuck with the rubble gone, a clicker buys anything that helps; an idle player (BUY_EVERY) only shops on its schedule
    if (BUY_EVERY ? (opening || (S.buyAcc = (S.buyAcc || 0) + DT) >= BUY_EVERY) : true) { S.buyAcc = 0; shop(stuck && !BUY_EVERY); }
    if (S.kind === "guardian") {
      if (S.fight.t >= encounterTime(S.guardian)) {
        const n = S.guardian, ratio = S.fight.ratio;
        const chip = endEncounter(true);
        if (S.wallAt === null) S.wallAt = S.t;
        if (!T.seal && chip < T.gMinChip) {
          S.fails++; S.extra[n] = (S.extra[n] || 0) + T.gRetryPush;
          S.lastFail = { n, best: S.gHP[n], ratio };
        }
      }
    } else {
      const n = nextGuardian();
      // a player who's been at it this long Resurfaces for the shards instead
      if (S.t >= T.gGiveUp && S.fails < T.gMaxFails && !S.newKill) { S.fails = T.gMaxFails; S.lastFail = S.lastFail || { n, best: S.gHP[n] === undefined ? 1 : S.gHP[n] }; }
      if (T.seal) {
        // Auto-Summon at the seal: whenever it's ready (regroup / gAutoWait), until the run gives up
        if (atSeal() && !asleep() && S.fails < T.gMaxFails && !S.regroup) {
          if (S.autoWait > 0) { if (!S.waitCounted) { S.seals[n].waits++; S.waitCounted = true; } }
          else { S.waitCounted = false; summon(); }
        }
      } else if (S.fails < T.gMaxFails && !S.regroup && S.depth >= n * T.tierSize + T.gPush + (S.extra[n] || 0)) summon();
    }
    if (stopAt) { // tuner: stop as soon as Guardian stopAt dies, or the policy gives up
      if (S.kills.some((k) => k.n === stopAt && !k.tribute)) return { passed: true };
      if (asleep() || S.fails >= T.gMaxFails || S.t >= (T.seal ? T.gGiveUp : MAX_RUN)) return { passed: false };
    }
    // after a first kill: dig the new stratum to the next seal (or afterKill s) before Resurfacing
    const lapDone = S.lastOpen === null || atSeal() || S.t - S.lastOpen >= T.afterKill;
    if (S.kind !== "guardian" && canResurface() && S.t >= T.fullRun && ((S.newKill && lapDone) || S.fails >= T.gMaxFails)) break;
    if (S.t >= MAX_RUN) { reason = "time limit"; break; }
  }
  // pacing-fixes.md metric (a): minute the run's wall seal was reached (only runs whose wall seal an earlier run reached)
  const wallSl = S.seals[S.wallN];
  const wallSealMin = S.wallSeen ? (wallSl ? wallSl.reach / 60 : Infinity) : null;
  for (const n of Object.keys(S.seals)) A.sealSeen[n] = true;
  const trophies = trophyGain();
  const tp = S.tpPending + Math.floor((A.trophies + trophies) / T.trophyPerTP);
  // miner-level.md: power at Resurface / power on first reaching this run's last seal
  const lastSeal = Math.max(0, ...Object.keys(S.seals).map(Number));
  const powerRatio = lastSeal ? totalDPS(S.lv, false) / S.seals[lastSeal].dps : null;
  // stuck: > 30 min at a seal with no HP progress (the seal log's ** flag)
  // (a sleeping Guardian's seal, never tried, is a wait, not stuck)
  const stuckSeals = Object.values(S.seals).filter((sl) => sl.open === null && sl.tries > 0 && S.t - sl.prog > 1800).length;
  const result = {
    depth: S.runBest, time: S.t, k: highestSlain(), tp, tpFirst: S.tpPending, trophies, shards: shardGain(),
    reason, reach: S.reach, firstStuck: S.firstStuck, longest: S.longestFight, level: S.level, lastFail: S.lastFail,
    cap: levelCap(), capAt: S.capAt, powerRatio, stuckSeals, longestBlock: S.longestBlock,
    gadgets: UPGRADES.filter((u) => u.guardian && S.lv[u.key] > 0).map((u) => `${u.key}${S.lv[u.key]}`).join(" "),
    tributes: S.kills.filter((k) => k.tribute).length,
    kills: S.kills.filter((k) => !k.tribute).map((k) => `${guardianInfo(k.n).name.split(" ")[0]} ${(k.t / 60).toFixed(0)}m/${k.tries}x`),
    newKills: S.firstKills, wall: nextGuardian(), wallHP: S.gHP[nextGuardian()], wallTries: S.attempts[nextGuardian()] || 0,
    wallAt: S.wallAt, lantern: S.lv.lantern, gyrosRun: S.gyrosRun,
    tbOver: S.tbOver, tbT: S.tbT, parkedT: S.parkedT, rides: S.rides, oreEarned: S.ore + S.spent, exA: S.exA,
    killT: S.kills.filter((k) => !k.tribute).map((k) => ({ n: k.n, t: k.t })),
    seals: S.seals, end: S.t, hog: S.hog,
    bigFirsts: S.bigFirsts, staggers: S.staggers, stuckParks: S.stuckParks,
    wallSealMin, firstResolve: S.firstResolve, resolveRun: resolveStacks(),
    // each stratum opened this run: minutes from the kill to the next seal (null = not reached), first block time
    strata: S.strata.map((st) => { const nx = S.seals[st.n + 1];
      return { n: st.n, t0: st.t0, min: nx ? (nx.reach - st.open) / 60 : null, depth: S.runBest }; }),
  };
  A.trophies = (A.trophies + trophies) % T.trophyPerTP;
  A.tp += tp; A.tpTotal += tp;
  A.shards += result.shards;
  // pacing-fixes.md at Resurface (the addon's G.resolveAfter and resurface()): Resolve, then Worn Shafts
  if (S.runFirst != null) A.resolve = 0;
  else if (runShare() >= 1 && S.runBest >= sealDepth()) A.resolve = Math.min(Math.floor(A.resolve) + 1, T.resolveGrace + T.resolveMax);
  A.wornTo = Math.max(A.wornTo, S.runBest);
  hardCache = []; wornCache = [];
  spendTalents(); // spent at once, so the tree milestones below are counted at this Resurface
  return result;
}

const pad = (s, n) => String(s).padEnd(n);

// ---- tuner: node tools/sim.js tune [cps] ----
// Sets Guardian HP so new Guardians fall on the design's pace: Hogger in run 1, then one new
// Guardian every second run (Guardian n first dies in run 2n - 5), and T.endlessGrowth so the
// first endless one (n = 9) dies in run 13. For each, it finds the most HP the player can still
// kill in that run (with the summon policy), then sets TUNE_MARGIN of it. Every later Guardian
// is a wall while an earlier one is tuned.
const TUNE = process.argv[2] === "tune";
const TUNE_MARGIN = Number(process.env.MARGIN) || 0.8;
function snapshot() {
  return { seed, A: { ...A, talents: { ...A.talents }, guardians: { ...A.guardians }, gemsFound: new Set(A.gemsFound),
    gadgetLv: { ...A.gadgetLv }, sealSeen: { ...A.sealSeen } } };
}
function restore(snap) {
  seed = snap.seed;
  Object.assign(A, snap.A, { talents: { ...snap.A.talents }, guardians: { ...snap.A.guardians },
    gemsFound: new Set(snap.A.gemsFound), gadgetLv: { ...snap.A.gadgetLv }, sealSeen: { ...snap.A.sealSeen } });
  hardCache = []; wornCache = [];
}
function setHpBlocks(n, v) {
  hardCache = []; wornCache = [];
  if (n <= GUARDIANS.length) GUARDIANS[n - 1].hpBlocks = v;
  else T.endlessHP = v; // pacing-fixes.md: the tuner sets the endless Guardians' own HP (endlessGrowth stays)
}
if (TUNE) {
  // guardian-pacing.md: Guardians up to Hogger keep their HP. Every later Guardian n first dies
  // TUNE_EVERY runs after Guardian n-1 did (run it with TUNE_EVERY=2 and 3 and take the geometric
  // mean of the two). For each, it finds the most HP the player can still kill in its run, then
  // sets TUNE_MARGIN of it; later Guardians are walls meanwhile. The first endless one sets
  // T.endlessHP (pacing-fixes.md).
  // Caution (2026-12-01): "the most HP killable in its run" puts the kill at the end of a run, and
  // hpBlocks also sets the hardness below it (J), so the next run meets a stratum it can't dig
  // (a block takes hours and pays nothing until it breaks). Check tuned values with a normal run.
  A.trophies = 0;
  const WALL = 1e30;
  // miner-level.md: tune from Hogger (n = 3), his first kill in run TUNE_FIRST (2) of the active profile
  const FROM = Number(process.env.TUNE_FROM) || 3;
  const FIRST = Number(process.env.TUNE_FIRST) || 2;
  for (let n = FROM; n <= GUARDIANS.length; n++) GUARDIANS[n - 1].hpBlocks = WALL;
  T.endlessHP = WALL; // a wall until the first endless one is tuned
  hardCache = [];
  const every = Number(process.env.TUNE_EVERY) || 3;
  const LAST = Number(process.env.TUNE_LAST) || GUARDIANS.length + 1;
  let n = FROM, target = null;
  for (let r = 1; n <= LAST && r <= 80; r++) {
    if (target === r) {
      const snap = snapshot();
      let lo = 1, hi = 1e12; // kill at lo, fail at hi
      for (let i = 0; i < 60 && hi / lo > 1.03; i++) {
        const mid = Math.sqrt(lo * hi);
        setHpBlocks(n, mid);
        restore(snap);
        if (playRun(n).passed) lo = mid; else hi = mid;
      }
      setHpBlocks(n, lo * TUNE_MARGIN);
      restore(snap);
      console.log(`run ${r}: ${guardianInfo(n).name} killable up to ${lo.toPrecision(3)} blocks -> ${(lo * TUNE_MARGIN).toPrecision(3)}`);
      n++;
      target = r + every;
    }
    const x = playRun();
    // pacing-fixes.md: from Skullthumper on, the first kill comes TUNE_EVERY runs after the previous one
    if (target === null && x.killT.some((k) => k.n === FROM - 1)) target = Math.max(r + (FROM > 3 ? every : 1), FIRST);
    console.log(`   run ${r}: ${(x.time / 60).toFixed(0)} min, depth ${x.depth}, k ${x.k}, kills ${x.kills.join(", ") || "-"}, +${x.tp} TP, +${x.shards} shards`);
  }
  console.log("hpBlocks:", GUARDIANS.map((g) => Number(g.hpBlocks.toPrecision(3))).join(", "), " endlessHP:", T.endlessHP.toPrecision(3));
  process.exit(0);
}
const CLASS_RANKS = TALENTS.filter((t) => t.cls === CLASS).reduce((a, t) => a + t.ranks, 0);
const ALL_RANKS = TALENTS.reduce((a, t) => a + t.ranks, 0);

console.log(`Stonedeep economy sim: ${RUNS} runs, ${CPS} clicks/s, class ${CLASS}${process.env.ALLCLASS ? " (all talents active)" : ""},`
  + ` PUSH=${T.gPush}, gadgets left out: ${[...NO].join(",") || "none"}, drill always on, travel ${TRAVEL}, drill break cap at ${FPS} fps, lift when stuck ${LIFTSTUCK ? "on" : "off"}, seal pay ${T.sealPay ? "by damage" : "capped (old)"}\n`);
console.log(pad("Run", 4) + pad("Hours", 7) + pad("Shards", 7) + pad("Depth", 6) + pad("Time", 7) + pad("k", 3) + pad("+TP", 5)
  + pad("Troph", 6) + pad("+Sh", 5) + pad("Trib", 5) + pad("New", 4) + pad("Spent", 6) + "Kills (run min / tries)  | wall at Resurface");
let hours = 0, classAt = null, allAt = null, loreAt = null, maxFight = 0, totalShards = 0, totalNew = 0;
const runMins = [], firstKillRun = {}, firstKillHours = {};
const reachSum = {}, reachN = {}, tbAgg = { 20: 0, 49: 0, 74: 0, 100: 0 };
let tbTot = 0, parkedTot = 0, oreSum = 0, ridesTot = 0, exFirst = null, tpSum = 0, hogLine = null;
const twoFirsts = [], strataAll = []; // runs with two first kills of n >= wakeFrom; every stratum opened
// miner-level.md: power ratios, minutes to the cap, runs stuck > 30 min at a seal, lift rescues, longest block
const ratios = [], capMins = [], stuckRuns = [];
// pacing-fixes.md: minute the wall seal was reached (runs whose wall seal an earlier run reached), Resolve at first kills
const wallMins = [], resolveAtKill = [];
let stuckParksTot = 0, longestBlock = 0;
const median = (a) => (a.length ? [...a].sort((p, q) => p - q)[Math.floor(a.length / 2)] : null);
if (process.env.COMPARE) {
  // Three economies side by side, each a fresh account with the same seed.
  const { execFileSync } = require("child_process");
  // COMPARE=lift: the lift / Hard Going study; COMPARE=1: old rules vs Guardian Seals.
  const cfgs = process.env.COMPARE === "lift"
    ? [["no Hard Going (old)", { T_hgExp: "0" }], ["Hard Going, push only", { T_hardGoingOn: "1" }], ["Hard Going + lift", { T_hardGoingOn: "1", LIFT: "1" }]]
    : [["old rules (SEAL=0)", { SEAL: "0" }], ["Guardian Seals", {}]];
  const res = cfgs.map(([name, env]) => {
    const out = execFileSync(process.execPath, [__filename, ...process.argv.slice(2)],
      { env: { ...process.env, ...env, COMPARE: "", SUMMARY: "1" }, encoding: "utf8", maxBuffer: 1 << 26 });
    const line = out.trim().split("\n").pop();
    return { name, ...JSON.parse(line) };
  });
  const f = (v, d = 1) => (v === null || v === undefined ? "-" : Number(v).toFixed(d));
  console.log(pad("", 24) + res.map((r) => pad(r.name, 24)).join(""));
  const row = (label, fn) => console.log(pad(label, 24) + res.map((r) => pad(fn(r), 24)).join(""));
  for (const m of [50, 75, 100, 150]) row(`avg min to depth ${m}`, (r) => `${f(r.reach[m])} (${r.reachN[m] || 0} runs)`);
  for (let n = 1; n <= 9; n++) row(`G${n} first kill run (h)`, (r) => (r.firstKillRun[n] ? `run ${r.firstKillRun[n]} (${f(r.firstKillHours[n], 2)} h)` : "-"));
  row("talent points per hour", (r) => f(r.tpPerH, 2));
  row("shards per hour", (r) => f(r.shardsPerH, 2));
  row("ore per hour (log10)", (r) => f(Math.log10(r.orePerH), 2));
  row("tB>20/49/74/100s", (r) => [20, 49, 74, 100].map((k) => f(r.tb[k] * 100, 0) + "%").join("/"));
  row("time parked", (r) => f(r.parked * 100, 0) + "% (" + r.rides + " rides)");
  const b = res[0].reach[100], p = res[1].reach[100];
  if (res.length > 2 && b && p) console.log(`\nPush only vs old, time to depth 100: x${(p / b).toFixed(3)} (acceptance: at most x1.10)`);
  const ex = res.length > 2 && res[2].exA;
  if (res.length < 3) {
    if (res[1].hog) console.log(`Hogger regression (${res[1].hog}).`);
  } else if (ex) {
    console.log(`Example A from a real sim state (${f(ex.t / 60, 0)} min into a run): frontier ${ex.front}, liveDPS ${ex.dps.toPrecision(3)}, tB ${f(ex.tB)} s, Hard Going x${f(ex.hg, 3)},`
      + ` frontier ${ex.frontRate.toPrecision(3)} ore/s vs stop ${ex.stop} ${ex.stopRate.toPrecision(3)} ore/s (x${f(ex.stopRate / ex.frontRate, 2)})`);
  } else console.log("Example A: the lift never found a better stop in these runs.");
  process.exit(0);
}
A.trophies = 0;
for (let r = 1; r <= RUNS; r++) {
  const startSh = A.shards;
  const before = new Set(Object.keys(A.guardians).filter((n) => A.guardians[n] > 0));
  const x = playRun();
  for (const n of Object.keys(A.guardians)) if (A.guardians[n] > 0 && !before.has(n)) firstKillRun[n] = r;
  hours += x.time / 3600;
  totalShards += x.shards;
  totalNew += x.newKills;
  runMins.push(x.time / 60);
  for (const n of Object.keys(firstKillRun)) if (firstKillRun[n] === r && firstKillHours[n] === undefined) {
    const k = x.killT.find((q) => String(q.n) === n);
    firstKillHours[n] = hours - x.time / 3600 + (k ? k.t / 3600 : x.time / 3600);
  }
  for (const m of [50, 75, 100, 150]) if (x.reach[m] !== undefined) { reachSum[m] = (reachSum[m] || 0) + x.reach[m] / 60; reachN[m] = (reachN[m] || 0) + 1; }
  for (const k of [20, 49, 74, 100]) tbAgg[k] += x.tbOver[k];
  if (!exFirst && x.exA) exFirst = x.exA;
  tpSum += x.tp;
  if (!hogLine && x.hog) hogLine = x.hog;
  tbTot += x.tbT; parkedTot += x.parkedT; oreSum += x.oreEarned; ridesTot += x.rides;
  if (x.bigFirsts > 1) twoFirsts.push(r);
  if (x.powerRatio) ratios.push(x.powerRatio);
  if (x.capAt != null) capMins.push(x.capAt / 60);
  if (x.stuckSeals) stuckRuns.push(r);
  stuckParksTot += x.stuckParks; longestBlock = Math.max(longestBlock, x.longestBlock);
  for (const st of x.strata) strataAll.push({ r, ...st });
  if (x.wallSealMin !== null) wallMins.push(x.wallSealMin);
  for (const fr of x.firstResolve) resolveAtKill.push(fr);
  maxFight = Math.max(maxFight, x.longest);
  const spent = spentTotal();
  if (!classAt && spentIn(CLASS) >= CLASS_RANKS) classAt = { r, hours };
  if (!allAt && spent >= ALL_RANKS) allAt = { r, hours };
  if (!loreAt && spent >= T.loreReq) loreAt = { r, hours };
  const wall = `${guardianInfo(x.wall).name.split(" ")[0]} ${x.wallHP === undefined ? "untried" : Math.round(x.wallHP * 100) + "% HP, " + x.wallTries + " tries"}`;
  console.log(pad(r, 4) + pad(hours.toFixed(1), 7) + pad(startSh, 7) + pad(x.depth, 6) + pad((x.time / 60).toFixed(0) + "m", 7)
    + pad(x.k, 3) + pad(x.tp, 5) + pad(`${x.trophies}(${A.trophies})`, 6) + pad(x.shards, 5)
    + pad(x.tributes, 5) + pad(x.newKills, 4) + pad(spent, 6) + (x.kills.join(", ") || "-") + "  | " + wall
    + (x.reason !== "done" ? "  [" + x.reason + "]" : ""));
  const mm = (t) => (t === undefined || t === null ? "-" : (t / 60).toFixed(0) + "m");
  for (const [n, sl] of Object.entries(x.seals || {})) {
    const until = sl.open !== null ? sl.open : x.end;
    const flag = sl.open === null && sl.tries > 0 && until - sl.prog > 1800 ? "  ** >30 min at the seal with no HP progress" : "";
    console.log(`      seal ${guardianInfo(Number(n)).name.split(" ")[0]}: reached ${mm(sl.reach)}, held ${mm(until - sl.reach)}`
      + `${sl.open !== null ? " (broken)" : ""}, tries ${sl.tries}, auto waits ${sl.waits}, HP after tries ${sl.hp.join("/") || "-"}%${flag}`);
  }
  for (const st of x.strata) {
    console.log(`      stratum below ${guardianInfo(st.n).name.split(" ")[0]}: first block ${st.t0.toPrecision(2)} s, `
      + (st.min !== null ? `next seal after ${st.min.toFixed(1)} min` : `next seal not reached (depth ${st.depth})`)
      + (st.n >= T.strataFrom ? `, hardened x${hardness(st.n + 1).toPrecision(3)}` : ""));
  }
  if (x.resolveRun > 0 || x.wallSealMin !== null) console.log(`      Resolve this run: ${x.resolveRun} stacks (x${(1 + T.resolveStep * x.resolveRun).toFixed(2)}), wall seal ${x.wallSealMin === null ? "first visit" : Number.isFinite(x.wallSealMin) ? "reached " + x.wallSealMin.toFixed(1) + " min" : "not reached"}`);
  console.log(`      level ${x.level}/${x.cap}${x.capAt != null ? ` (cap reached ${mm(x.capAt)})` : ""}, power at Resurface / at the last seal x${x.powerRatio ? x.powerRatio.toPrecision(3) : "-"}`
    + `, longest block ${(x.longestBlock / 60).toFixed(1)} min`);
  if (x.staggers || x.stuckParks) console.log(`      staggers: ${x.staggers}, rode the lift up from a too-hard frontier: ${x.stuckParks}x, parked ${(x.parkedT / 60).toFixed(0)} min`);
  console.log(`      depth 25/50/75 at ${mm(x.reach[25])}/${mm(x.reach[50])}/${mm(x.reach[75])}, first timeout at ${mm(x.wallAt)}, gyros +${x.gyrosRun} (bank ${A.gyros}, earned ${A.gyrosEarned}), gadgets: ${x.gadgets || "none"}`
    + (x.firstStuck ? `, first stalled at ${guardianInfo(x.firstStuck.n).name.split(" ")[0]} ${mm(x.firstStuck.t)}` : ", never stalled"));
}
const avg = runMins.reduce((a, b) => a + b, 0) / runMins.length;
// guardian-pacing.md checks: runs between first kills, stratum times, the Wake rule
const firstRuns = Object.keys(firstKillRun).map(Number).sort((a, b) => a - b);
const gaps = firstRuns.filter((n) => n >= 4 && firstKillRun[n - 1]).map((n) => ({ n, runs: firstKillRun[n] - firstKillRun[n - 1] }));
const hard = strataAll.filter((st) => st.n >= T.strataFrom);
const reached = hard.filter((st) => st.min !== null);
const strataMins = reached.map((st) => st.min);
if (process.env.SUMMARY) {
  const reach = {}; for (const m of Object.keys(reachSum)) reach[m] = reachSum[m] / reachN[m];
  const tb = {}; for (const k of [20, 49, 74, 100]) tb[k] = tbTot > 0 ? tbAgg[k] / tbTot : 0;
  console.log(JSON.stringify({ reach, reachN, firstKillHours, shardsPerH: totalShards / hours, orePerH: oreSum / hours,
    tb, parked: parkedTot / (hours * 3600), rides: ridesTot, exA: exFirst, firstKillRun, tpPerH: tpSum / hours, hog: hogLine,
    gaps, strata: hard, twoFirsts, classAt, hours, ratioMedian: median(ratios), capMinMedian: median(capMins),
    stuckRuns, stuckParks: stuckParksTot, longestBlock, wallMins: wallMins.map((m) => (Number.isFinite(m) ? m : 999)), resolveAtKill, liftEx: LIFT_EX }));
  process.exit(0);
}
console.log(`\nGuardian pacing (guardian-pacing.md):`);
console.log(`  runs from Guardian n-1's first kill to n's: ${gaps.map((g) => `${guardianInfo(g.n).name.split(" ")[0]} ${g.runs}`).join(", ") || "-"}`);
console.log(`  runs with two first kills of n >= ${T.wakeFrom}: ${twoFirsts.length}${twoFirsts.length ? " (runs " + twoFirsts.join(", ") + ")" : ""}`
  + (T.wakeFrom <= 8 ? (twoFirsts.length ? "  ** ASSERTION FAILED: the Wake rule let two through" : "  (Wake rule on: must be 0)") : "  (Wake rule off)"));
if (hard.length) {
  console.log(`  hardened strata opened: ${hard.length}; reached the next seal in ${reached.length} (${(100 - reached.length / hard.length * 100).toFixed(0)}% of runs ended before it)`);
  if (strataMins.length) console.log(`  minutes from a kill to the next seal: min ${Math.min(...strataMins).toFixed(1)}, median ${strataMins.sort((a, b) => a - b)[Math.floor(strataMins.length / 2)].toFixed(1)}, max ${Math.max(...strataMins).toFixed(1)}`
    + `  (${reached.map((st) => `${guardianInfo(st.n).name.split(" ")[0]} ${st.min.toFixed(1)}`).join(", ")})`);
  console.log(`  first block below a fresh seal: ${hard.map((st) => `${guardianInfo(st.n).name.split(" ")[0]} ${st.t0.toPrecision(2)} s`).join(", ")}`);
}
console.log(`  talent points per hour ${(tpSum / hours).toFixed(2)}, shards per hour ${(totalShards / hours).toFixed(1)}`);
console.log(`
Pacing fixes (pacing-fixes.md: seal pay ${T.sealPay ? "on" : "OFF"}, wornJ ${T.wornJ}, Resolve ${T.resolveStep}/grace ${T.resolveGrace}/max ${T.resolveMax}, endlessHP ${T.endlessHP}, wakeFrom ${T.wakeFrom}):`);
{ const fin = wallMins.filter(Number.isFinite), miss = wallMins.length - fin.length;
  console.log(`  minute the wall seal was reached (runs whose wall seal an earlier run reached): median ${fin.length ? median(fin).toFixed(1) : "-"}, max ${fin.length ? Math.max(...fin).toFixed(1) : "-"}, not reached ${miss} of ${wallMins.length}`
    + `  (target: idle <= 15, active <= 10, travel <= 12, never > 20)`); }
console.log(`  Resolve stacks at each first kill: ${resolveAtKill.map((k) => `${guardianInfo(k.n).name.split(" ")[0]} ${k.stacks}`).join(", ") || "-"}`);
console.log(`  Hogger's first kill: run ${firstKillRun[3] || "-"}` + (T.wakeFrom <= 2 ? (firstKillRun[3] === 1 ? "  ** ASSERTION FAILED: Hogger died in run 1" : "  (must not be run 1)") : "  (wakeFrom > 2: not asserted)"));
if (LIFT_EX) console.log(`  lift: ore per HP at stop ${LIFT_EX.stop} vs frontier ${LIFT_EX.front}: x${LIFT_EX.plain.toFixed(3)}, x${LIFT_EX.gallery.toFixed(3)} with the gem gallery (expect ~0.64 / ~0.74)`);
console.log(`\nMiner level (miner-level.md${LVLCAP ? "" : ": OFF, LVLCAP=0"}, ORECHIP ${ORECHIP ? "on" : "off"}):`);
console.log(`  power at Resurface / at the run's last seal: median x${ratios.length ? median(ratios).toPrecision(3) : "-"}, max x${ratios.length ? Math.max(...ratios).toPrecision(3) : "-"}`
  + ` (target <= 60 active, <= 30 idle)`);
console.log(`  minute the cap was reached: median ${capMins.length ? median(capMins).toFixed(1) : "-"} (${capMins.length}/${RUNS} runs)`);
console.log(`  runs stuck > 30 min at a seal with no progress: ${stuckRuns.length}${stuckRuns.length ? " (runs " + stuckRuns.join(", ") + ")" : ""};`
  + ` lift rides up from a too-hard frontier: ${stuckParksTot}; longest single block ${(longestBlock / 60).toFixed(1)} min`);
if (hogLine) console.log(`  Hogger regression: ${hogLine}`);
console.log(`\nHard Going (hgRef ${T.hgRef} s, exp ${T.hgExp}): frontier block slower than 20/49/74/100 s for ${[20, 49, 74, 100].map((k) => (tbTot > 0 ? tbAgg[k] / tbTot * 100 : 0).toFixed(0) + "%").join("/")} of mining time`
  + (LIFT ? `, parked ${(parkedTot / (hours * 3600) * 100).toFixed(0)}% of the time, ${ridesTot} rides` : ""));
const normalPerH = totalShards / hours, zeroKillPerH = T.shardDepth * 3600 / T.fullRun;
console.log(`\nRuns: ${Math.min(...runMins).toFixed(0)}-${Math.max(...runMins).toFixed(0)} min, average ${avg.toFixed(0)} min (target 30-60)`);
console.log(`New Guardian kills: ${totalNew} in ${RUNS} runs = ${(totalNew / RUNS).toFixed(2)} per run (target ~0.5, one every ~2 runs)`);
console.log(`First kill run: ${Object.keys(firstKillRun).sort((a, b) => a - b).map((n) => `${guardianInfo(Number(n)).name.split(" ")[0]} ${firstKillRun[n]}`).join(", ") || "none"}`);
console.log(`First full ${CLASS} tree (${CLASS_RANKS} ranks): ${classAt ? `run ${classAt.r}, ${classAt.hours.toFixed(1)} h` : "not reached"} (target 10-15 h)`);
console.log(`All ${ALL_RANKS} ranks: ${allAt ? `run ${allAt.r}, ${allAt.hours.toFixed(1)} h` : `not reached (${spentTotal()} spent after ${hours.toFixed(1)} h)`} (target 60 h or more)`);
console.log(`Lore opens (${T.loreReq} spent): ${loreAt ? `run ${loreAt.r}, ${loreAt.hours.toFixed(1)} h` : "not reached"}`);
console.log(`Longest encounter: ${(maxFight / 60).toFixed(1)} min (timer ${T.gTimeBase + T.gTimePer}-${T.gTimeBase + T.gTimePer * GUARDIANS.length} s + Lantern)`);
console.log(`Shards per hour: ${normalPerH.toFixed(1)} normal vs ${zeroKillPerH.toFixed(1)} for a 0-kill loop`
  + ` (x${(normalPerH / zeroKillPerH).toFixed(1)}; target x10 or more)`);
{ // regression: the design note's Examples A/B (oreMult 1: ore/s = dps * ore per HP * Hard Going)
  const hp0 = (d) => T.hpBase * Math.pow(T.hpGrowth, d - 1); // unhardened, as in the note
  const rate = (d, dps) => dps / hp0(d) * T.oreBase * Math.pow(T.oreGrowth, d - 1) * Math.min(1, Math.pow(T.hgRef / (hp0(d) / dps), T.hgExp));
  console.log(`Example A (dps 1000): depth 100 ${rate(100, 1000).toFixed(0)} ore/s, stop 75 ${rate(75, 1000).toFixed(0)}, stop 50 ${rate(50, 1000).toFixed(0)} (note: 333 / 474 / 302)`);
  console.log(`Example B (dps 10000): depth 100 ${rate(100, 10000).toFixed(0)} ore/s, stop 75 ${rate(75, 10000).toFixed(0)} (note: 7440 / 4740)`);
}
console.log(`\nTalents after the last run: ${JSON.stringify(A.talents)}`);
