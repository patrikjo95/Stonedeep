// Simulates Stonedeep's economy run by run, with the real formulas and constants,
// to check Guardian pacing. Node, no dependencies.
//   node tools/sim.js [runs] [clicksPerSecond]       e.g.  node tools/sim.js 10 5
//
// The tables below are COPIES of the ones in Stonedeep.lua (T, GUARDIANS, UPGRADES, LAYERS)
// and Talents.lua (TALENTS). Keep them in sync when you change balance numbers.
//
// The simulated player: clicks at a steady rate (one click per step), always has the drill
// running, never travels (so no travel bonus), buys the upgrade with the best damage-or-ore
// gain per ore (and saves up for it), spends talent points as soon as it gets them using the
// PRIORITY list, turns the Foreman off (it buys better itself), and Resurfaces once a Guardian
// has it stuck, rubble is used up and another 30 s of trying didn't help.

"use strict";

// ---- copied from Stonedeep.lua -------------------------------------------------------------
const T = {
  hpBase: 8, hpGrowth: 1.10, oreBase: 1, oreGrowth: 1.12, tierSize: 25,
  oozeEvery: 10, oozeHP: 5, oozeOre: 10, rareChance: 0.08, rareHP: 1.5, rareOre: 6,
  gemChance: 0.03, gemOre: 15, critMult: 3, shardBonus: 0.10, resurfaceDepth: 50,
  xpBase: 10, xpDepthScale: 25, xpOoze: 3, xpRare: 2, xpGem: 3, xpGuardian: 10,
  lvlBase: 20, lvlStep: 25, tpFreeLevels: 5, tpFirstKill: 2,
  gRubble: 0.10, gRubbleCap: 5, gOreBlocks: 30, gDpsWindow: 5, gStuckTime: 45, gLosingTime: 15,
  endlessGrowth: 1.6, endlessRegen: 0.02,
  loreReq: 40, loreBonus: 0.03, slamEvery: 20, slamMult: 15, slamPause: 0.75, gHealFloor: 0.8,
  rhythmWindow: 1.0, rhythmMax: 10, executeAt: 0.20, deepWoundsTime: 3,
  foremanBonus: 0.20, satchelBonus: 0.04,
};
const GUARDIANS = [
  { name: "Timber Wolf",                hpBlocks: 8,     regen: 0.00 },
  { name: "Kobold Tunneler",            hpBlocks: 40,    regen: 0.01 },
  { name: "Hogger",                     hpBlocks: 1600,    regen: 0.02 },
  { name: "Stonesplinter Skullthumper", hpBlocks: 2900,    regen: 0.02 },
  { name: "Greater Rock Elemental",     hpBlocks: 11000,   regen: 0.02 },
  { name: "Dark Iron Taskmaster",       hpBlocks: 42000,   regen: 0.02 },
  { name: "Core Hound",                 hpBlocks: 190000,  regen: 0.02 },
  { name: "Firelord",                   hpBlocks: 660000,  regen: 0.02 },
];
const ENDLESS_NAMES = ["Molten Giant", "Lava Surger", "Ancient Core Hound", "Lava Annihilator"];
const UPGRADES = [
  { key: "pick", base: 10, growth: 1.12 },
  { key: "drill", base: 25, growth: 1.14 },
  { key: "crit", base: 100, growth: 1.6, max: 25 },
  { key: "fortune", base: 50, growth: 1.25 },
];
const COST_TALENT = { pick: ["journeymanSmith", 0.05], drill: ["cheapParts", 0.05], fortune: ["smelting", 0.06] };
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
// ---- copied from Talents.lua: [branch, tier, key, ranks] -----------------------------------
const TALENTS = [
  ["mining", 1, "heavySwing", 5], ["mining", 1, "keenEdge", 5], ["mining", 2, "shatter", 3],
  ["mining", 2, "journeymanSmith", 3], ["mining", 3, "rhythm", 3], ["mining", 3, "overpower", 2],
  ["mining", 4, "masterSmith", 2], ["mining", 5, "seismicSlam", 1],
  ["engineering", 1, "overclock", 5], ["engineering", 1, "cheapParts", 3], ["engineering", 2, "reinforcedBit", 3],
  ["engineering", 2, "autoHammer", 2], ["engineering", 3, "siegeEngine", 3], ["engineering", 3, "overdrive", 3],
  ["engineering", 4, "arcaniteGears", 2], ["engineering", 5, "foreman", 1],
  ["prospecting", 1, "richVeins", 5], ["prospecting", 1, "findMinerals", 3], ["prospecting", 2, "prospect", 3],
  ["prospecting", 2, "thickOoze", 2], ["prospecting", 3, "smelting", 3], ["prospecting", 3, "deepPockets", 2],
  ["prospecting", 4, "geologist", 2], ["prospecting", 5, "satchel", 1],
  ["travel", 1, "wanderlust", 5], ["travel", 1, "pathfinder", 3], ["travel", 2, "flightMaster", 3],
  ["travel", 2, "riding", 2], ["travel", 3, "bedroll", 3], ["travel", 3, "longHaul", 2],
  ["travel", 4, "travelJournal", 2], ["travel", 5, "cartographer", 1],
  ["slaying", 1, "huntersMark", 5], ["slaying", 1, "trophyHunter", 3], ["slaying", 2, "sunder", 3],
  ["slaying", 2, "execute", 2], ["slaying", 3, "deepWounds", 3], ["slaying", 3, "bounty", 2],
  ["slaying", 4, "trophyRoom", 2], ["slaying", 5, "oldFoes", 1],
].map(([branch, tier, key, ranks]) => ({ branch, tier, key, ranks }));
const TALENT_BY_KEY = Object.fromEntries(TALENTS.map((t) => [t.key, t]));
// --------------------------------------------------------------------------------------------

// The simulated player's talent order (sensible, not proven optimal). Travel does nothing
// for a player who never travels, so it's left out; Lore soaks up everything after.
const PRIORITY = [
  ["huntersMark", 5], ["heavySwing", 5], ["sunder", 3], ["keenEdge", 5], ["execute", 2],
  ["rhythm", 3], ["overpower", 2], ["shatter", 3], ["masterSmith", 2], ["seismicSlam", 1],
  ["deepWounds", 3], ["bounty", 2], ["trophyRoom", 2], ["trophyHunter", 3], ["oldFoes", 1],
  ["journeymanSmith", 3],
  ["richVeins", 5], ["prospect", 3], ["findMinerals", 3], ["smelting", 3], ["deepPockets", 2],
  ["thickOoze", 2], ["geologist", 2], ["satchel", 1],
  ["overclock", 5], ["cheapParts", 3], ["autoHammer", 2], ["reinforcedBit", 3], ["siegeEngine", 3],
  ["overdrive", 3], ["arcaniteGears", 2], ["foreman", 1],
];

// Small seeded RNG so results are repeatable.
let seed = Number(process.env.SEED) || 12345; // SEED=7 node tools/sim.js to try another random path
function random() { seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648; }

const TUNE = process.argv[2] === "tune";
if (process.env.EG) T.endlessGrowth = Number(process.env.EG); // experiment: EG=2.5 node tools/sim.js
const RUNS = TUNE ? 0 : Number(process.argv[2]) || 10;
const CPS = Number(process.argv[3]) || 5;
const DT = 1 / CPS;          // one click per step
const MAX_RUN = 4 * 3600;    // give up on a run after 4 h of play

// ---- account state (survives Resurface) ----
const A = { shards: 0, tp: 0, tpTotal: 0, talents: {}, guardians: {}, gemsFound: new Set() };
// ---- run state ----
let S;

const tr = (k) => A.talents[k] || 0;
const blockHP = (d) => T.hpBase * Math.pow(T.hpGrowth, d - 1);
const slainCount = () => Object.values(A.guardians).filter((k) => k > 0).length;
const shardMult = () => 1 + T.shardBonus * A.shards;
const loreMult = () => 1 + T.loreBonus * tr("lore");
const trophyMult = () => 1 + 0.02 * tr("trophyRoom") * slainCount();
const satchelMult = () => (tr("satchel") > 0 ? 1 + T.satchelBonus * A.gemsFound.size : 1);
const critChance = (l = S.lv.crit) => { const k = 0.01 * tr("keenEdge"); return Math.min(0.05 + 0.02 * l + k, 0.55 + k); };
const critMultiplier = () => T.critMult + 0.5 * tr("shatter");
const clickDamage = (l = S.lv.pick) => (1 + l) * Math.pow(2 + 0.05 * tr("masterSmith"), Math.floor(l / 10))
  * shardMult() * (1 + 0.08 * tr("heavySwing")) * loreMult() * trophyMult();
function drillDPS(l = S.lv.drill, critL = S.lv.crit) {
  let dps = l * 0.5 * Math.pow(2 + 0.05 * tr("arcaniteGears"), Math.floor(l / 10))
    * shardMult() * (1 + 0.08 * tr("overclock") + 0.10 * tr("overdrive")) * loreMult() * trophyMult();
  if (tr("foreman") > 0) dps *= 1 + T.foremanBonus;
  const h = tr("autoHammer");
  if (h > 0) dps *= 1 + Math.min(1, critChance(critL)) * 0.5 * h * (critMultiplier() - 1);
  return dps;
}
const fortuneMult = (l = S.lv.fortune) => 1 + 0.25 * l;
const rareChance = () => T.rareChance + 0.02 * tr("prospect");
const gemChance = () => T.gemChance + 0.01 * tr("findMinerals");
const blockXP = (d) => T.xpBase * (1 + d / T.xpDepthScale);
const xpForLevel = (L) => (L - 1) * (T.lvlBase + T.lvlStep * L / 2);
function levelFor(xp) { let L = 1; while (xpForLevel(L + 1) <= xp) L++; return L; }
const talentGain = () => Math.max(0, levelFor(S.xp) - T.tpFreeLevels);
const shardGain = () => Math.floor(Math.pow(S.runBest / 25, 1.5));
const canResurface = () => S.runBest >= T.resurfaceDepth && shardGain() >= 1;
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
const oldFoes = (n) => tr("oldFoes") > 0 && (A.guardians[n] || 0) > 0;

function oreMult() {
  return fortuneMult() * shardMult() * (1 + 0.10 * tr("richVeins")) * loreMult() * trophyMult() * satchelMult();
}
function blockReward(d, kind) {
  let r = T.oreBase * Math.pow(T.oreGrowth, d - 1) * oreMult();
  if (kind === "ooze") r *= T.oozeOre + 5 * tr("thickOoze");
  else if (kind === "rare") r *= T.rareOre;
  else if (kind === "gem") r *= T.gemOre + 10 * tr("deepPockets");
  return r;
}
const XP_KIND = { ooze: T.xpOoze, rare: T.xpRare, gem: T.xpGem };

function freshFight() { return { t: 0, best: 1, rubble: 0, stuck: false, losing: 0, still: 0, mark: 1, ratio: 0, dmg: [], heal: [] }; }

function newBlock() {
  const d = S.depth;
  const layer = layerFor(d);
  let kind = "normal", hp = blockHP(d);
  S.guardian = null; S.gem = null;
  if (d % T.tierSize === 0) {
    const n = d / T.tierSize;
    kind = "guardian"; S.guardian = n;
    hp = blockHP(d) * guardianInfo(n).hpBlocks * (oldFoes(n) ? 0.25 : 1);
  } else if (d % T.oozeEvery === 0) { kind = "ooze"; hp *= T.oozeHP; }
  else if (layer.rare && random() < rareChance()) { kind = "rare"; hp *= T.rareHP; }
  else if (random() < gemChance()) { kind = "gem"; S.gem = layer.gems[Math.floor(random() * layer.gems.length)]; }
  S.kind = kind; S.maxHP = hp; S.hp = hp;
  S.fight = freshFight();
}

function addXP(x) { S.xp += x; }

function breakBlock() {
  const d = S.depth, kind = S.kind;
  if (kind === "guardian") {
    const n = S.guardian;
    S.ore += (T.gOreBlocks + 15 * tr("bounty")) * blockReward(d, "normal");
    addXP(T.xpGuardian * blockXP(d) * (1 + 0.20 * tr("trophyHunter")));
    if (!A.guardians[n]) { A.tp += T.tpFirstKill; A.tpTotal += T.tpFirstKill; S.firstKills++; }
    A.guardians[n] = (A.guardians[n] || 0) + 1;
    S.kills.push({ n, t: S.t, fight: S.fight.t });
  } else {
    S.ore += blockReward(d, kind);
    addXP(blockXP(d) * (XP_KIND[kind] || 1) * (1 + 0.10 * tr("geologist")));
    if (kind === "gem" && S.gem) A.gemsFound.add(S.gem);
  }
  S.depth = d + 1;
  S.runBest = Math.max(S.runBest, S.depth);
  newBlock();
}

function guardianMult(fromDrill) {
  let m = 1 + 0.10 * tr("huntersMark");
  if (S.hp / S.maxHP < T.executeAt) m *= 1 + 0.25 * tr("execute");
  if (fromDrill) m *= 1 + 0.25 * tr("siegeEngine");
  return m;
}
function guardianHit(dmg) {
  S.stepDmg += dmg;
  const f = S.fight;
  if (f.rubble >= T.gRubbleCap) return;
  const blocks = Math.min(dmg / blockHP(S.depth) * T.gRubble, T.gRubbleCap - f.rubble);
  f.rubble += blocks;
  if (f.rubble >= T.gRubbleCap - 1e-9) f.rubble = T.gRubbleCap;
  S.ore += blocks * blockReward(S.depth, "normal");
}
function dealDamage(amount, fromDrill) {
  let breaks = 0;
  while (amount > 0 && breaks < 25) {
    const g = S.kind === "guardian";
    let mult = 1;
    if (g) mult = guardianMult(fromDrill);
    else if (fromDrill && (S.kind === "ooze" || S.kind === "rare")) mult = 1 + 0.20 * tr("reinforcedBit");
    const dmg = amount * mult;
    if (dmg >= S.hp) {
      amount -= S.hp / mult;
      if (g) guardianHit(S.hp);
      breakBlock(); breaks++;
    } else {
      S.hp -= dmg;
      if (g) guardianHit(dmg);
      amount = 0;
    }
  }
}

function mineClick() {
  if (tr("rhythm") > 0) {
    if (S.t - S.lastClick <= T.rhythmWindow) S.rhythm = Math.min(T.rhythmMax, S.rhythm + 1); else S.rhythm = 0;
  }
  S.lastClick = S.t;
  let dmg = clickDamage() * (1 + 0.01 * tr("rhythm") * S.rhythm);
  if (random() < critChance()) {
    dmg *= critMultiplier();
    if (random() < 0.10 * tr("overpower")) dmg *= 2;
    if (S.kind === "guardian" && tr("deepWounds") > 0) S.deepWounds = T.deepWoundsTime;
  }
  if (tr("seismicSlam") > 0) {
    S.slam++;
    if (S.slam >= T.slamEvery) { S.slam = 0; dmg *= T.slamMult; S.slamPause = T.slamPause; }
  }
  dealDamage(dmg, false);
}

function guardianRegen() {
  if (S.kind !== "guardian" || oldFoes(S.guardian) || S.slamPause > 0) return 0;
  let r = guardianInfo(S.guardian).regen * S.maxHP * (1 - 0.10 * tr("sunder"));
  if (S.deepWounds > 0) r *= 1 - 0.05 * tr("deepWounds");
  return r;
}

// Same stuck test as the addon: fight >= 45 s and losing on the 5 s window for 15 s.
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
  const heals = guardianInfo(S.guardian).regen > 0 && !oldFoes(S.guardian);
  f.stuck = heals && f.t >= T.gStuckTime && (f.losing >= T.gLosingTime || f.still >= T.gLosingTime);
}

// ---- the player's choices ----
function avgClickDPS(pickL, critL) {
  const cc = critChance(critL), cm = critMultiplier(), op = 0.10 * tr("overpower");
  let d = clickDamage(pickL) * (1 + 0.01 * tr("rhythm") * T.rhythmMax) * (1 + cc * (cm * (1 + op) - 1));
  if (tr("seismicSlam") > 0) d *= 1 + (T.slamMult - 1) / T.slamEvery;
  return d * CPS;
}
function totalDPS(lv) { return avgClickDPS(lv.pick, lv.crit) + drillDPS(lv.drill, lv.crit); }
// Best gain per ore: damage gain for pick/drill/crit, ore gain for Prospector's Eye.
function bestUpgrade(cheapest) {
  const base = totalDPS(S.lv);
  let best = null;
  for (const u of UPGRADES) {
    if (u.max && S.lv[u.key] >= u.max) continue;
    const cost = upgradeCost(u);
    let gain;
    if (u.key === "fortune") gain = 0.25 / fortuneMult();
    else { const lv = { ...S.lv, [u.key]: S.lv[u.key] + 1 }; gain = totalDPS(lv) / base - 1; }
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

const spentIn = (branch) => TALENTS.filter((t) => t.branch === branch).reduce((a, t) => a + tr(t.key), 0);
const spentTotal = () => TALENTS.reduce((a, t) => a + tr(t.key), 0);
function spendTalents() {
  while (A.tp > 0) {
    let learned = false;
    for (const [key, target] of PRIORITY) {
      const t = TALENT_BY_KEY[key];
      if (tr(key) < Math.min(target, t.ranks) && spentIn(t.branch) >= 5 * (t.tier - 1)) {
        A.talents[key] = tr(key) + 1; A.tp--; learned = true; break;
      }
    }
    if (!learned) {
      if (spentTotal() >= T.loreReq) { A.talents.lore = tr("lore") + 1; A.tp--; } else break;
    }
  }
}

// stopAt: end the run as soon as Guardian n is slain (used by the tuner).
function playRun(stopAt) {
  S = { depth: 1, runBest: 1, ore: 0, xp: 0, lv: { pick: 0, drill: 0, crit: 0, fortune: 0 }, t: 0,
    lastClick: -100, rhythm: 0, slam: 0, slamPause: 0, deepWounds: 0, stepDmg: 0, kills: [], firstKills: 0 };
  newBlock();
  let stuckFor = 0, reason = "stuck";
  while (true) {
    spendTalents();
    S.stepDmg = 0;
    mineClick();
    const dps = drillDPS();
    if (dps > 0) dealDamage(dps * DT, true);
    if (S.kind === "guardian") updateGuardian(DT);
    if (S.slamPause > 0) S.slamPause -= DT;
    if (S.deepWounds > 0) S.deepWounds -= DT;
    S.t += DT;

    const stuck = S.kind === "guardian" && S.fight.stuck && S.fight.rubble >= T.gRubbleCap;
    shop(stuck); // once stuck with the rubble gone, buy anything that helps
    if (stuck && canResurface()) { stuckFor += DT; if (stuckFor >= 30) break; } else stuckFor = 0;
    if (S.t >= MAX_RUN) { reason = "time limit"; break; }
    if (stopAt && S.kills.some((k) => k.n === stopAt)) return { passed: true };
  }
  const level = levelFor(S.xp);
  const g = S.kind === "guardian" ? guardianInfo(S.guardian) : null;
  const result = {
    depth: S.runBest, stuckAt: g ? g.name : "-", ratio: S.fight.ratio, hpLeft: S.fight.best, time: S.t, level,
    tpLevel: talentGain(), tpFirst: S.firstKills * T.tpFirstKill, shards: shardGain(), reason,
    kills: S.kills.map((k) => `${guardianInfo(k.n).name.split(" ")[0]} ${(k.t / 60).toFixed(1)}m`),
  };
  A.tp += result.tpLevel; A.tpTotal += result.tpLevel;
  A.shards += result.shards;
  return result;
}

const pad = (s, n) => String(s).padEnd(n);

// ---- tuner: node tools/sim.js tune [cps] [lastGuardian] ----
// For run k, finds the HP of Guardian k+2 at which this player just gets stuck, then sets it so
// the player is stuck at TARGET of its healing. Earlier values stay as tuned, so it builds run by
// run. Guardians past the table tune T.endlessGrowth instead.
const TARGET = 0.86; // damage vs heal at the wall; with gHealFloor 0.8 that settles at about 70% HP left
function snapshot() {
  return { seed, A: { ...A, talents: { ...A.talents }, guardians: { ...A.guardians }, gemsFound: new Set(A.gemsFound) } };
}
function restore(snap) {
  seed = snap.seed;
  Object.assign(A, snap.A, { talents: { ...snap.A.talents }, guardians: { ...snap.A.guardians },
    gemsFound: new Set(snap.A.gemsFound) });
}
function setHpBlocks(n, v) {
  if (n <= GUARDIANS.length) GUARDIANS[n - 1].hpBlocks = v;
  else T.endlessGrowth = Math.pow(v / GUARDIANS[GUARDIANS.length - 1].hpBlocks, 1 / (n - GUARDIANS.length));
}
// Where each run should get stuck: the design's pacing table (run 3 clears two Guardians,
// run 6 kills the Firelord and meets the first endless one).
const STUCK_AT = [3, 4, 6, 7, 8, 9];
if (TUNE) {
  let prev = 2;
  STUCK_AT.forEach((n, k) => {
    const snap = snapshot();
    const base = GUARDIANS[prev - 1].hpBlocks;
    const setWall = (v) => {
      setHpBlocks(n, v);
      // Guardians this run should clear on the way: geometric steps from the last wall
      for (let i = prev + 1; i < n; i++) setHpBlocks(i, base * Math.pow(v / base, (i - prev) / (n - prev)));
    };
    let lo = 1, hi = 1e9; // passes at lo, stuck at hi
    for (let i = 0; i < 60 && hi / lo > 1.01; i++) {
      const mid = Math.sqrt(lo * hi);
      setWall(mid);
      restore(snap);
      if (playRun(n).passed) lo = mid; else hi = mid;
    }
    setWall(lo / TARGET);
    restore(snap);
    const x = playRun();
    console.log(`run ${k + 1}: ${guardianInfo(n).name} beatable up to ${Math.round(lo)} blocks -> ${Math.round(lo / TARGET)}`
      + `  (reached ${x.depth}, stuck at ${x.stuckAt} ${Math.round(x.ratio * 100)}%, ${(x.time / 60).toFixed(1)} min,`
      + ` +${x.tpLevel}+${x.tpFirst} TP, +${x.shards} shards)`);
    prev = n;
  });
  console.log("hpBlocks:", GUARDIANS.map((g) => Math.round(g.hpBlocks)).join(", "), " endlessGrowth:", T.endlessGrowth.toFixed(3));
}

if (!TUNE) console.log(`Stonedeep economy sim: ${RUNS} runs, ${CPS} clicks/s, drill always on, standing still (no travel bonus)\n`);
if (!TUNE) console.log(pad("Run", 4) + pad("Start TP", 9) + pad("Shards", 7) + pad("Depth", 6) + pad("Stuck at", 28) + pad("DPS/heal", 9)
  + pad("HP left", 8) + pad("Time", 8) + pad("Lvl", 4) + pad("+TP", 9) + pad("+Sh", 5) + "Kills (run time)");
for (let r = 1; r <= RUNS; r++) {
  const startTP = A.tpTotal, startSh = A.shards;
  const x = playRun();
  console.log(pad(r, 4) + pad(startTP, 9) + pad(startSh, 7) + pad(x.depth, 6)
    + pad(x.stuckAt + (x.reason !== "stuck" ? " (" + x.reason + ")" : ""), 28)
    + pad(Math.round(x.ratio * 100) + "%", 9) + pad(Math.round(x.hpLeft * 100) + "%", 8)
    + pad((x.time / 60).toFixed(1) + "m", 8) + pad(x.level, 4) + pad(`${x.tpLevel}+${x.tpFirst}`, 9) + pad(x.shards, 5)
    + x.kills.join(", "));
}
if (!TUNE) console.log(`\nTalents after the last run: ${JSON.stringify(A.talents)}`);
if (!TUNE) console.log(`"DPS/heal" = best 5-second damage vs healing in the last fight; "+TP" = level points + first-kill points.`);
