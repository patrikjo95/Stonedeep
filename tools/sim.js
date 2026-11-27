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

"use strict";

// ---- copied from Stonedeep.lua -------------------------------------------------------------
const T = {
  hpBase: 8, hpGrowth: 1.10, oreBase: 1, oreGrowth: 1.12, tierSize: 25,
  oozeEvery: 10, oozeHP: 5, oozeOre: 10, rareChance: 0.08, rareHP: 1.5, rareOre: 6,
  gemChance: 0.03, gemOre: 15, critMult: 3, shardBonus: 0.10, resurfaceDepth: 50,
  offlineEff: 0.5, fullRun: 2100, shardDepth: 1,
  xpBase: 10, xpDepthScale: 25, xpOoze: 3, xpRare: 2, xpGem: 3, xpGuardian: 10,
  levelBonus: 0.02, lvlBase: 20, lvlStep: 25,
  tpFirst: [0, 0, 1, 1, 1, 1, 2, 2], tpFirstEndless: 1, trophyFrom: 3, trophyCap: 3, trophyPerTP: 4, momentum: 0.10, momentumCap: 15,
  gRubble: 0.10, gRubbleCap: 5, gOreBlocks: 30, gDpsWindow: 5, gStuckTime: 45, gLosingTime: 15,
  gDrillFrac: 0.10, gClickMult: 2.0, // vs Guardians: drill and Sheep do 10%, your own clicks (and their Dynamite) x2
  endlessGrowth: 1e5, endlessRegen: 0.02,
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
};
// Experiments: T_x=value overrides a constant, e.g.  T_grenadeDmg=0.05 node tools/sim.js
for (const [k, v] of Object.entries(process.env)) if (k.startsWith("T_")) T[k.slice(2)] = Number(v);
if (process.env.PUSH) T.gPush = Number(process.env.PUSH); // PUSH=20: summon 20 depths past a Guardian's depth
const GUARDIANS = [
  { name: "Timber Wolf",                hpBlocks: 8,     regen: 0.00 },
  { name: "Kobold Tunneler",            hpBlocks: 40,    regen: 0.01 },
  { name: "Hogger",                     hpBlocks: 3.0e6,   regen: 0.02 },
  { name: "Stonesplinter Skullthumper", hpBlocks: 2.0e8,   regen: 0.02 },
  { name: "Greater Rock Elemental",     hpBlocks: 1.0e10,  regen: 0.02 },
  { name: "Dark Iron Taskmaster",       hpBlocks: 1.5e11,  regen: 0.02 },
  { name: "Core Hound",                 hpBlocks: 1.0e12,  regen: 0.02 },
  { name: "Firelord",                   hpBlocks: 7.0e12,  regen: 0.02 },
];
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
const RUNS = Number(process.argv[2]) || 10;
const CPS = Number(process.argv[3]) || 5;
const DT = 1 / CPS;          // one click per step
const MAX_RUN = 4 * 3600;    // give up on a run after 4 h of play

// ---- account state (survives Resurface) ----
// gyros / gyrosEarned: Gyrochronatoms banked / ever earned; gadgetLv: permanent gadget levels.
const A = { shards: 0, tp: 0, tpTotal: 0, talents: {}, guardians: {}, gemsFound: new Set(), gyros: 0, gyrosEarned: 0, gadgetLv: {} };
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
const blockHP = (d) => T.hpBase * Math.pow(T.hpGrowth, d - 1);
const slainCount = () => Object.values(A.guardians).filter((k) => k > 0).length;
const shardMult = () => 1 + T.shardBonus * A.shards;
const levelMult = () => 1 + T.levelBonus * (levelFor(S.xp) - 1); // same as the addon
const loreMult = () => 1 + T.loreBonus * tr("lore");
const trophyMult = () => 1 + 0.05 * tr("trophyRoom") * slainCount();
const satchelMult = () => (tr("satchel") > 0 ? 1 + T.satchelBonus * A.gemsFound.size : 1);
const momentumMult = () => Math.pow(1 + T.momentum, Math.min(S.kills.length, T.momentumCap)); // Slayer's Momentum (kills + Tributes, capped)
const critChance = (l = S.lv.crit) => { const k = 0.03 * tr("keenEdge"); return Math.min(0.05 + 0.02 * l + k, 0.55 + k); };
const critMultiplier = () => T.critMult + 0.75 * tr("shatter");
const clickDamage = (l = S.lv.pick) => (1 + l) * 0.5 * Math.pow(2 + 0.15 * tr("masterSmith"), Math.floor(l / 10))
  * shardMult() * levelMult() * (1 + 0.20 * tr("heavySwing")) * loreMult() * trophyMult() * (1 + T.arcanePower * tr("arcanePower"))
  * momentumMult();
function drillDPS(l = S.lv.drill, critL = S.lv.crit) {
  let dps = l * 1.5 * Math.pow(2 + 0.08 * tr("arcaniteGears"), Math.floor(l / 10))
    * shardMult() * levelMult() * (1 + 0.20 * tr("overclock") + 0.25 * tr("overdrive")) * loreMult() * trophyMult()
    * (1 + T.arcanePower * tr("arcanePower")) * momentumMult();
  if (tr("foreman") > 0) dps *= 1 + T.foremanBonus;
  const h = tr("autoHammer");
  if (h > 0) dps *= 1 + Math.min(1, critChance(critL)) * 0.5 * h * (critMultiplier() - 1);
  return dps;
}
const fortuneMult = (l = S.lv.fortune) => 1 + 0.25 * l;
const rareChance = () => T.rareChance + 0.03 * tr("prospect") + T.sieveRare * gl("sieve");
const gemChance = () => T.gemChance + 0.02 * tr("findMinerals") + T.sieveGem * gl("sieve");
const blockXP = (d) => T.xpBase * (1 + d / T.xpDepthScale);
const xpForLevel = (L) => (L - 1) * (T.lvlBase + T.lvlStep * L / 2);
function levelFor(xp) { let L = 1; while (xpForLevel(L + 1) <= xp) L++; return L; }
// Resurface pay (same as the addon): L = share of a full expedition, k = highest Guardian slain.
const runShare = () => Math.min(1, S.t / T.fullRun); // the sim plays online only
const highestSlain = () => S.kills.reduce((a, k) => Math.max(a, k.n), 0);
const shardGain = () => Math.floor((T.shardDepth + Math.pow(highestSlain(), 1.5)) * runShare());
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
    hpBlocks: GUARDIANS[GUARDIANS.length - 1].hpBlocks * Math.pow(T.endlessGrowth, n - GUARDIANS.length),
    regen: T.endlessRegen };
}
// Beaten for good: the next Guardian is the lowest unbeaten one (account-wide).
const nextGuardian = () => { let n = 1; while ((A.guardians[n] || 0) > 0) n++; return n; };
const encounterTime = (n) => T.gTimeBase + T.gTimePer * Math.min(n, GUARDIANS.length) + T.lanternTime * gl("lantern")
  + T.oldFoesTime * tr("oldFoes");
const killOre = (gd) => (T.gOreBlocks + 50 * tr("bounty")) * blockReward(gd, "normal") * (1 + 0.40 * tr("trophyHunter"));
const guardianXP = (gd) => T.xpGuardian * blockXP(gd) * (1 + 0.40 * tr("trophyHunter"));

function oreMult() {
  return fortuneMult() * shardMult() * levelMult() * (1 + 0.30 * tr("richVeins")) * loreMult() * trophyMult() * satchelMult()
    * momentumMult();
}
function blockReward(d, kind) {
  let r = T.oreBase * Math.pow(T.oreGrowth, d - 1) * oreMult();
  if (kind === "ooze") r *= T.oozeOre + 10 * tr("thickOoze");
  else if (kind === "rare") r *= T.rareOre;
  else if (kind === "gem") r *= T.gemOre + 25 * tr("deepPockets");
  return r;
}
// A Guardian is fought as at its own depth 25n.
const fightDepth = () => (S.kind === "guardian" ? S.guardian * T.tierSize : S.depth);
const XP_KIND = { ooze: T.xpOoze, rare: T.xpRare, gem: T.xpGem };

function freshFight() { return { t: 0, best: 1, rubble: 0, stuck: false, losing: 0, still: 0, mark: 1, ratio: 0, dmg: [], heal: [], mined: false }; }

function newBlock() {
  const d = S.depth;
  const layer = layerFor(d);
  let kind = "normal", hp = blockHP(d);
  S.guardian = null; S.gem = null; S.stash = null;
  if (d % T.oozeEvery === 0) { kind = "ooze"; hp *= T.oozeHP; }
  else if (layer.rare && random() < rareChance()) { kind = "rare"; hp *= T.rareHP; }
  else if (random() < gemChance()) { kind = "gem"; S.gem = layer.gems[Math.floor(random() * layer.gems.length)]; }
  S.kind = kind; S.maxHP = hp; S.hp = hp;
  S.fight = freshFight();
  S.grenadeAcc = 0;
}

function addXP(x) { S.xp += x * (1 + TRAVEL * 0.15 * tr("pathfinder")); }

// Summon Guardian n (the next one): the current block waits in the stash.
// HP (S.gHP) and rubble (S.gRubble) are kept per Guardian for the run.
function summon() {
  const n = nextGuardian();
  S.stash = { kind: S.kind, hp: S.hp, maxHP: S.maxHP, gem: S.gem };
  S.kind = "guardian"; S.guardian = n; S.gem = null;
  S.maxHP = blockHP(n * T.tierSize) * guardianInfo(n).hpBlocks;
  const frac = S.gHP[n] === undefined ? 1 : S.gHP[n];
  S.hp = frac * S.maxHP;
  S.fight = freshFight(); S.grenadeAcc = 0;
  S.fight.best = S.fight.mark = S.fight.start = frac;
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
  S.kind = s.kind; S.hp = s.hp; S.maxHP = s.maxHP; S.gem = s.gem;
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
    A.guardians[n] = (A.guardians[n] || 0) + 1;
    if (firstKill) addGyros(n > GUARDIANS.length ? T.gyroFirstEndless : T.gyroFirst[n - 1]);
    S.kills.push({ n, t: S.t, fight: S.fight.t, tries: S.attempts[n] || 1 });
    delete S.gHP[n]; delete S.gRubble[n];
    S.longestFight = Math.max(S.longestFight, S.fight.t);
    restoreStash();
    checkUnlocks();
    return;
  }
  S.ore += blockReward(d, kind) * oreMul;
  addXP(blockXP(d) * (XP_KIND[kind] || 1) * (1 + 0.20 * tr("geologist")));
  if (kind === "gem" && S.gem) A.gemsFound.add(S.gem);
  S.depth = d + 1;
  S.runBest = Math.max(S.runBest, S.depth);
  for (const m of [25, 50, 75]) if (S.depth >= m && S.reach[m] === undefined) S.reach[m] = S.t;
  newBlock();
  checkUnlocks();
  if (d % T.tierSize === 0) tribute(d / T.tierSize);
  if (how !== "seaforium" && S.kind !== "guardian" && random() < T.seaforiumPerLvl * gl("seaforium")) breakBlock(1, "seaforium");
}

function guardianMult(fromDrill) {
  let m = (1 + 0.25 * tr("huntersMark")) * grenadeMult();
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
  const blocks = Math.min(dmg / blockHP(fd) * T.gRubble, T.gRubbleCap - f.rubble);
  f.rubble += blocks;
  if (f.rubble >= T.gRubbleCap - 1e-9) f.rubble = T.gRubbleCap;
  S.ore += blocks * blockReward(fd, "normal");
}
// gMod scales the hit only against a Guardian (same as the addon)
function dealDamage(amount, source, maxBreaks = 25, gMod = 1) {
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
      breakBlock(); breaks++;
      if (g && source === "blast") amount = 0;
      if (source === "click") amount *= 1 + T.sweepingCarry * tr("sweeping");
    } else {
      S.hp -= dmg;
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
        S.ore += blocks * blockReward(fightDepth(), "normal");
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
  if (S.kind !== "guardian" || S.slamPause > 0 || S.grenadePause > 0) return 0;
  let r = guardianInfo(S.guardian).regen * S.maxHP * (1 - 0.20 * tr("sunder"));
  if (S.deepWounds > 0) r *= 1 - 0.15 * tr("deepWounds");
  return r;
}

// Same stuck ("stalled") test as the addon: fight >= 45 s and losing on the 5 s window for 15 s.
function updateGuardian(dt) {
  const f = S.fight;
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
  if (hps > 0 && f.t >= T.gDpsWindow) {
    const r = dps / hps;
    f.ratio = f.ratio > 0 ? f.ratio + (r - f.ratio) * Math.min(1, dt / 10) : r;
  }
  f.losing = dps < hps ? f.losing + dt : 0;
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
  d = d * CPS * (vsGuardian ? T.gClickMult : 1) + one * dragonFrac(lv.dragonling || 0) * T.dragonRate;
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
    S.ore -= b.cost; S.lv[b.u.key]++;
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
    gHP: {}, gRubble: {}, regroup: null, attempts: {}, wallAt: null, gyrosRun: 0 };
  spendGyros();
  checkUnlocks();
  newBlock();
  let reason = "done";
  while (true) {
    S.stepDmg = 0;
    mineClick();
    const dps = drillDPS();
    if (dps > 0) dealDamage(dps * travelMult() * DT, "drill", 25, T.gDrillFrac);
    updateGadgets(DT);
    if (S.kind === "guardian") updateGuardian(DT);
    if (S.slamPause > 0) S.slamPause -= DT;
    if (S.deepWounds > 0) S.deepWounds -= DT;
    if (S.regroup && (S.regroup.t -= DT) <= 0) S.regroup = null;
    S.t += DT;

    const stuck = S.kind === "guardian" && S.fight.stuck && S.fight.rubble >= T.gRubbleCap;
    shop(stuck); // once stuck with the rubble gone, buy anything that helps
    if (S.kind === "guardian") {
      if (S.fight.t >= encounterTime(S.guardian)) {
        const n = S.guardian, ratio = S.fight.ratio;
        const chip = endEncounter(true);
        if (S.wallAt === null) S.wallAt = S.t;
        if (chip < T.gMinChip) {
          S.fails++; S.extra[n] = (S.extra[n] || 0) + T.gRetryPush;
          S.lastFail = { n, best: S.gHP[n], ratio };
        }
      }
    } else {
      const n = nextGuardian();
      // a player who's been at it this long Resurfaces for the shards instead
      if (S.t >= T.gGiveUp && S.fails < T.gMaxFails && !S.newKill) { S.fails = T.gMaxFails; S.lastFail = S.lastFail || { n, best: S.gHP[n] === undefined ? 1 : S.gHP[n] }; }
      if (S.fails < T.gMaxFails && !S.regroup && S.depth >= n * T.tierSize + T.gPush + (S.extra[n] || 0)) summon();
    }
    if (stopAt) { // tuner: stop as soon as Guardian stopAt dies, or the policy gives up
      if (S.kills.some((k) => k.n === stopAt && !k.tribute)) return { passed: true };
      if (S.fails >= T.gMaxFails || S.t >= MAX_RUN) return { passed: false };
    }
    if (S.kind !== "guardian" && canResurface() && S.t >= T.fullRun && (S.newKill || S.fails >= T.gMaxFails)) break;
    if (S.t >= MAX_RUN) { reason = "time limit"; break; }
  }
  const trophies = trophyGain();
  const tp = S.tpPending + Math.floor((A.trophies + trophies) / T.trophyPerTP);
  const result = {
    depth: S.runBest, time: S.t, k: highestSlain(), tp, tpFirst: S.tpPending, trophies, shards: shardGain(),
    reason, reach: S.reach, firstStuck: S.firstStuck, longest: S.longestFight, level: levelFor(S.xp), lastFail: S.lastFail,
    gadgets: UPGRADES.filter((u) => u.guardian && S.lv[u.key] > 0).map((u) => `${u.key}${S.lv[u.key]}`).join(" "),
    tributes: S.kills.filter((k) => k.tribute).length,
    kills: S.kills.filter((k) => !k.tribute).map((k) => `${guardianInfo(k.n).name.split(" ")[0]} ${(k.t / 60).toFixed(0)}m/${k.tries}x`),
    newKills: S.firstKills, wall: nextGuardian(), wallHP: S.gHP[nextGuardian()], wallTries: S.attempts[nextGuardian()] || 0,
    wallAt: S.wallAt, lantern: S.lv.lantern, gyrosRun: S.gyrosRun,
  };
  A.trophies = (A.trophies + trophies) % T.trophyPerTP;
  A.tp += tp; A.tpTotal += tp;
  A.shards += result.shards;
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
    gadgetLv: { ...A.gadgetLv } } };
}
function restore(snap) {
  seed = snap.seed;
  Object.assign(A, snap.A, { talents: { ...snap.A.talents }, guardians: { ...snap.A.guardians },
    gemsFound: new Set(snap.A.gemsFound), gadgetLv: { ...snap.A.gadgetLv } });
}
function setHpBlocks(n, v) {
  if (n <= GUARDIANS.length) GUARDIANS[n - 1].hpBlocks = v;
  else T.endlessGrowth = Math.pow(v / GUARDIANS[GUARDIANS.length - 1].hpBlocks, 1 / (n - GUARDIANS.length));
}
if (TUNE) {
  A.trophies = 0;
  const WALL = 1e30;
  for (let n = 3; n <= GUARDIANS.length; n++) GUARDIANS[n - 1].hpBlocks = WALL;
  const firstRun = (n) => (n === 3 ? 1 : 2 * n - 5);
  const LAST = GUARDIANS.length + 1; // the first endless one sets endlessGrowth
  T.endlessGrowth = 1e30; // a wall until the first endless one is tuned
  let n = 3;
  for (let r = 1; n <= LAST; r++) {
    if (firstRun(n) === r) {
      const snap = snapshot();
      let lo = 1, hi = 1e25; // kill at lo, fail at hi
      for (let i = 0; i < 60 && hi / lo > 1.02; i++) {
        const mid = Math.sqrt(lo * hi);
        setHpBlocks(n, mid);
        restore(snap);
        if (playRun(n).passed) lo = mid; else hi = mid;
      }
      setHpBlocks(n, lo * TUNE_MARGIN);
      restore(snap);
      console.log(`run ${r}: ${guardianInfo(n).name} killable up to ${lo.toPrecision(3)} blocks -> ${(lo * TUNE_MARGIN).toPrecision(3)}`);
      n++;
    }
    const x = playRun();
    console.log(`   run ${r}: ${(x.time / 60).toFixed(0)} min, depth ${x.depth}, k ${x.k}, +${x.tp} TP, +${x.shards} shards`);
  }
  console.log("hpBlocks:", GUARDIANS.map((g) => Number(g.hpBlocks.toPrecision(2))).join(", "), " endlessGrowth:", T.endlessGrowth.toFixed(3));
  process.exit(0);
}
const CLASS_RANKS = TALENTS.filter((t) => t.cls === CLASS).reduce((a, t) => a + t.ranks, 0);
const ALL_RANKS = TALENTS.reduce((a, t) => a + t.ranks, 0);

console.log(`Stonedeep economy sim: ${RUNS} runs, ${CPS} clicks/s, class ${CLASS}${process.env.ALLCLASS ? " (all talents active)" : ""},`
  + ` PUSH=${T.gPush}, gadgets left out: ${[...NO].join(",") || "none"}, drill always on, standing still (no travel bonus)\n`);
console.log(pad("Run", 4) + pad("Hours", 7) + pad("Shards", 7) + pad("Depth", 6) + pad("Time", 7) + pad("k", 3) + pad("+TP", 5)
  + pad("Troph", 6) + pad("+Sh", 5) + pad("Trib", 5) + pad("New", 4) + pad("Spent", 6) + "Kills (run min / tries)  | wall at Resurface");
let hours = 0, classAt = null, allAt = null, loreAt = null, maxFight = 0, totalShards = 0, totalNew = 0;
const runMins = [], firstKillRun = {};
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
  console.log(`      depth 25/50/75 at ${mm(x.reach[25])}/${mm(x.reach[50])}/${mm(x.reach[75])}, first timeout at ${mm(x.wallAt)}, gyros +${x.gyrosRun} (bank ${A.gyros}, earned ${A.gyrosEarned}), gadgets: ${x.gadgets || "none"}`
    + (x.firstStuck ? `, first stalled at ${guardianInfo(x.firstStuck.n).name.split(" ")[0]} ${mm(x.firstStuck.t)}` : ", never stalled"));
}
const avg = runMins.reduce((a, b) => a + b, 0) / runMins.length;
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
console.log(`\nTalents after the last run: ${JSON.stringify(A.talents)}`);
