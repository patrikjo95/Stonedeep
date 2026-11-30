// Generates Stonedeep's pixel-art textures as .tga files in ../media.
// Run with:  node tools/make-art.js   (from the Stonedeep folder)
// Everything is drawn small and scaled up 4x so it stays crisp in game.
// Grayscale parts are tinted in game (ore color, pick/drill material, etc.).

const fs = require("fs");
const path = require("path");
const OUT = path.join(__dirname, "..", "media");
fs.mkdirSync(OUT, { recursive: true });

// ---------- tiny image library ----------
let seed = 1;
const setSeed = (s) => { seed = s >>> 0; };
const rnd = () => { seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0; return seed / 4294967296; };
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

class Img {
  constructor(w, h) { this.w = w; this.h = h; this.d = new Uint8ClampedArray(w * h * 4); }
  set(x, y, r, g, b, a = 255) {
    x = Math.floor(x); y = Math.floor(y);
    if (x < 0 || y < 0 || x >= this.w || y >= this.h) return;
    const i = (y * this.w + x) * 4;
    this.d[i] = r; this.d[i + 1] = g; this.d[i + 2] = b; this.d[i + 3] = a;
  }
  gray(x, y, v, a = 255) { this.set(x, y, v, v, v, a); }
  a(x, y) {
    if (x < 0 || y < 0 || x >= this.w || y >= this.h) return 0;
    return this.d[(y * this.w + x) * 4 + 3];
  }
  scaled(n) {
    const o = new Img(this.w * n, this.h * n);
    for (let y = 0; y < o.h; y++) for (let x = 0; x < o.w; x++) {
      const si = (Math.floor(y / n) * this.w + Math.floor(x / n)) * 4, di = (y * o.w + x) * 4;
      for (let k = 0; k < 4; k++) o.d[di + k] = this.d[si + k];
    }
    return o;
  }
  // Adds a 1px outline around everything opaque.
  outline(r, g, b, a = 255) {
    const pts = [];
    for (let y = 0; y < this.h; y++) for (let x = 0; x < this.w; x++) {
      if (this.a(x, y) > 0) continue;
      if (this.a(x - 1, y) || this.a(x + 1, y) || this.a(x, y - 1) || this.a(x, y + 1)) pts.push([x, y]);
    }
    for (const [x, y] of pts) this.set(x, y, r, g, b, a);
  }
}

function save(img, name, scale = 4) {
  const im = scale > 1 ? img.scaled(scale) : img;
  const head = Buffer.alloc(18);
  head[2] = 2;                         // uncompressed true-color
  head.writeUInt16LE(im.w, 12);
  head.writeUInt16LE(im.h, 14);
  head[16] = 32;                       // 32 bits per pixel
  head[17] = 0x28;                     // top-left origin, 8 alpha bits
  const px = Buffer.alloc(im.w * im.h * 4);
  for (let i = 0; i < im.w * im.h; i++) {
    px[i * 4] = im.d[i * 4 + 2];       // TGA is BGRA
    px[i * 4 + 1] = im.d[i * 4 + 1];
    px[i * 4 + 2] = im.d[i * 4];
    px[i * 4 + 3] = im.d[i * 4 + 3];
  }
  fs.writeFileSync(path.join(OUT, name + ".tga"), Buffer.concat([head, px]));
  console.log("wrote media/" + name + ".tga", im.w + "x" + im.h);
}

// ---------- the vein (rock boulder) shape, shared by all vein layers ----------
const CX = 16, CY = 17;
setSeed(7);
const radial = [];
for (let k = 0; k < 16; k++) radial.push(12 + rnd() * 2.5);
function veinRadius(ang) {
  const t = (((ang / (2 * Math.PI)) % 1) + 1) % 1 * 16;
  const i = Math.floor(t), f = t - i, s = f * f * (3 - 2 * f);
  return radial[i % 16] + (radial[(i + 1) % 16] - radial[i % 16]) * s;
}
function inVein(x, y) {
  if (y > 29 || y < 0 || x < 0 || x > 31) return false;
  const dx = x + 0.5 - CX, dy = (y + 0.5 - CY) * 1.12;
  return Math.hypot(dx, dy) <= veinRadius(Math.atan2(dy, dx));
}
const isEdge = (x, y) => !inVein(x - 1, y) || !inVein(x + 1, y) || !inVein(x, y - 1) || !inVein(x, y + 1);
const deepInside = (x, y, d) => inVein(x - d, y) && inVein(x + d, y) && inVein(x, y - d) && inVein(x, y + d);

function makeRock() {
  setSeed(11);
  const img = new Img(32, 32);
  for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
    if (!inVein(x, y)) continue;
    const dx = (x + 0.5 - CX) / 14, dy = (y + 0.5 - CY) / 14;
    const nz = Math.sqrt(Math.max(0, 1 - dx * dx - dy * dy));
    const light = Math.max(0, -0.55 * dx - 0.6 * dy + 0.58 * nz);
    let v = 70 + 140 * light + (rnd() - 0.5) * 26;
    v = clamp(Math.round(v / 18) * 18, 40, 225);
    if (isEdge(x, y)) v = 42;
    img.gray(x, y, v);
  }
  // facet lines so it reads as chiselled stone
  for (let n = 0; n < 6; n++) {
    let x = 6 + rnd() * 20, y = 6 + rnd() * 20;
    const ang = rnd() * Math.PI, len = 3 + rnd() * 3;
    for (let s = 0; s < len; s++) {
      const px = Math.round(x), py = Math.round(y);
      if (deepInside(px, py, 1)) img.gray(px, py, 58);
      x += Math.cos(ang); y += Math.sin(ang);
    }
  }
  save(img, "vein_rock");
}

function makeOre() {
  setSeed(23);
  const img = new Img(32, 32);
  const clusters = [];
  for (let tries = 0; clusters.length < 10 && tries < 2000; tries++) {
    const x = 4 + Math.floor(rnd() * 24), y = 4 + Math.floor(rnd() * 24);
    if (!deepInside(x, y, 3)) continue;
    if (clusters.some(([cx, cy]) => Math.abs(cx - x) + Math.abs(cy - y) < 6)) continue;
    clusters.push([x, y]);
  }
  for (const [x, y] of clusters) {
    const size = 1 + Math.floor(rnd() * 2) + (rnd() < 0.3 ? 1 : 0);
    for (let dy = -size; dy <= size; dy++) for (let dx = -size; dx <= size; dx++) {
      if (Math.abs(dx) + Math.abs(dy) > size + (rnd() < 0.3 ? 1 : 0)) continue;
      if (!deepInside(x + dx, y + dy, 1)) continue;
      let v = 205;
      if (dx + dy <= -size + 0.5) v = 255;
      else if (dx + dy >= size - 0.5) v = 145;
      img.gray(x + dx, y + dy, v);
    }
  }
  save(img, "vein_ore");
}

function makeGem() {
  const img = new Img(32, 32);
  // [centerX, bottomY, halfWidth, height]
  const shards = [[11, 23, 2, 7], [21, 23, 2, 6], [16, 24, 3, 12]];
  for (const [bx, by, hw, h] of shards) {
    for (let t = 0; t <= h; t++) {
      const y = by - t;
      const w = t > h - hw ? h - t : hw; // pointed top
      for (let x = bx - w; x <= bx + w; x++) {
        let v = x < bx ? 235 : x === bx ? 255 : 165;
        if (x === bx - w || x === bx + w || t === h) v = 95;
        img.gray(x, y, v);
      }
    }
  }
  save(img, "vein_gem");
}

function makeCracks() {
  setSeed(99);
  const paths = [];
  for (let c = 0; c < 8; c++) {
    let x = CX - 6 + rnd() * 6, y = CY - 3 + rnd() * 6, ang = rnd() * Math.PI * 2;
    const pts = [];
    for (let s = 0; s < 12; s++) {
      pts.push([Math.round(x), Math.round(y)]);
      ang += (rnd() - 0.5) * 0.9;
      x += Math.cos(ang); y += Math.sin(ang);
    }
    paths.push(pts);
  }
  const stages = [[2, 5], [4, 8], [8, 12]]; // [how many cracks, how long]
  stages.forEach(([count, len], i) => {
    const img = new Img(32, 32);
    for (let c = 0; c < count; c++) for (let s = 0; s < len; s++) {
      const [x, y] = paths[c][s];
      if (inVein(x, y) && !isEdge(x, y)) {
        img.set(x, y, 28, 22, 18, 240);
        if (inVein(x + 1, y + 1) && img.a(x + 1, y + 1) === 0) img.set(x + 1, y + 1, 200, 200, 200, 70);
      }
    }
    save(img, "vein_cracks" + (i + 1));
  });
}

function makeOoze() {
  setSeed(5);
  const img = new Img(32, 32);
  for (let x = 0; x < 32; x++) {
    let top = -1;
    for (let y = 0; y < 32; y++) if (inVein(x, y)) { top = y; break; }
    if (top < 0) continue;
    const drip = 2 + Math.floor(rnd() * 2) + (rnd() < 0.3 ? 3 + Math.floor(rnd() * 5) : 0);
    for (let y = top; y <= top + drip; y++) {
      if (!inVein(x, y)) break;
      let c = [90, 200, 60];
      if (y === top) c = [170, 255, 120];
      else if (y === top + drip) c = [40, 120, 30];
      img.set(x, y, c[0], c[1], c[2], 235);
    }
  }
  save(img, "vein_ooze");
}

// ---------- cave wall (tileable stone, tinted per layer in game) ----------
function makeWall() {
  setSeed(3);
  const W = 64, H = 32;
  const grid = (gw, gh) => { const g = []; for (let i = 0; i < gw * gh; i++) g.push(rnd()); return { gw, gh, g }; };
  const sample = ({ gw, gh, g }, x, y) => {
    const fx = x / W * gw, fy = y / H * gh;
    const x0 = Math.floor(fx), y0 = Math.floor(fy), tx = fx - x0, ty = fy - y0;
    const at = (i, j) => g[((j % gh + gh) % gh) * gw + ((i % gw + gw) % gw)];
    const sx = tx * tx * (3 - 2 * tx), sy = ty * ty * (3 - 2 * ty);
    const a = at(x0, y0) + (at(x0 + 1, y0) - at(x0, y0)) * sx;
    const b = at(x0, y0 + 1) + (at(x0 + 1, y0 + 1) - at(x0, y0 + 1)) * sx;
    return a + (b - a) * sy;
  };
  const n1 = grid(8, 4), n2 = grid(16, 8);
  const img = new Img(W, H);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    let v = 55 + 55 * sample(n1, x, y) + 28 * sample(n2, x, y) + (rnd() - 0.5) * 10;
    const strata = (y + Math.floor(3 * Math.sin(x / W * Math.PI * 4))) % 11;
    if (strata === 0) v -= 22; else if (strata === 1) v += 10;
    img.gray(x, y, clamp(Math.round(v / 10) * 10, 30, 150));
  }
  save(img, "wall");
}

// ---------- pickaxe (handle in color, head grayscale to be tinted) ----------
const HB = [3, 29], HT = [18, 8];
function makePick() {
  const ux = HT[0] - HB[0], uy = HT[1] - HB[1], ul = Math.hypot(ux, uy);
  const u = [ux / ul, uy / ul], p = [-u[1], u[0]]; // p points right/down

  const handle = new Img(32, 32);
  for (let t = 0; t <= 1.0001; t += 0.01) {
    const x = HB[0] + ux * t, y = HB[1] + uy * t;
    const grip = t < 0.3 && Math.floor(t * 40) % 2 === 0;
    handle.set(x, y, ...(grip ? [95, 58, 35] : [165, 115, 65]));
    handle.set(x + p[0], y + p[1], ...(grip ? [80, 48, 28] : [112, 74, 42]));
  }
  handle.outline(55, 35, 20);
  save(handle, "pick_handle");

  const head = new Img(32, 32);
  const C = HT, tip1 = [C[0] + 12 * p[0], C[1] + 12 * p[1]], tip2 = [C[0] - 8 * p[0], C[1] - 8 * p[1]];
  const ctrl = [C[0] + 3.5 * u[0], C[1] + 3.5 * u[1]];
  const mask = new Img(32, 32);
  for (let t = 0; t <= 1.0001; t += 0.01) {
    const a = (1 - t) * (1 - t), b = 2 * (1 - t) * t, c = t * t;
    const x = a * tip2[0] + b * ctrl[0] + c * tip1[0];
    const y = a * tip2[1] + b * ctrl[1] + c * tip1[1];
    const r = 0.4 + 1.3 * Math.sin(Math.PI * Math.min(1, t * 1.15));
    for (let dy = -2; dy <= 2; dy++) for (let dx = -2; dx <= 2; dx++)
      if (Math.hypot(dx, dy) <= r) mask.set(x + dx, y + dy, 255, 255, 255);
  }
  for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
    if (!mask.a(x, y)) continue;
    let v = 200;
    if (!mask.a(x, y - 1)) v = 250; else if (!mask.a(x, y + 1)) v = 140;
    head.gray(x, y, v);
  }
  // collar where head meets handle
  for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) head.gray(C[0] + dx, C[1] + dy, 120);
  head.outline(55, 55, 55);
  save(head, "pick_head");
}

// ---------- drill: body (color), material plate + bit (grayscale, tinted) ----------
function makeDrill() {
  const body = new Img(32, 32);
  const box = (x0, y0, x1, y1, c) => { for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) body.set(x, y, ...c); };
  box(6, 10, 29, 24, [95, 98, 110]);
  box(6, 10, 29, 10, [145, 150, 165]);
  box(6, 24, 29, 24, [60, 62, 72]);
  box(10, 10, 11, 24, [200, 160, 70]); box(11, 10, 11, 24, [150, 115, 45]);
  box(25, 10, 26, 24, [200, 160, 70]); box(26, 10, 26, 24, [150, 115, 45]);
  box(2, 13, 5, 21, [130, 130, 142]);
  for (let y = 13; y <= 21; y += 2) body.set(3, y, 80, 80, 90);
  for (const [x, y] of [[8, 12], [8, 22], [28, 12], [28, 22]]) body.set(x, y, 190, 190, 200);
  box(26, 3, 28, 9, [92, 92, 98]); box(26, 3, 28, 3, [40, 40, 44]);           // exhaust pipe
  for (let x = 13; x <= 22; x++) { body.set(x, x < 15 || x > 20 ? 7 : 5, 70, 70, 80); } // handle
  box(13, 6, 13, 9, [70, 70, 80]); box(22, 6, 22, 9, [70, 70, 80]);
  box(14, 5, 21, 5, [70, 70, 80]);
  box(16, 12, 19, 15, [225, 225, 215]); body.set(18, 13, 200, 40, 40); body.set(17, 14, 200, 40, 40); // gauge
  body.outline(32, 32, 38);
  save(body, "drill_body");

  const plate = new Img(32, 32);
  for (let y = 17; y <= 22; y++) for (let x = 13; x <= 22; x++) {
    let v = 205;
    if (y === 17) v = 250; else if (y === 22) v = 150;
    if ((x === 15 || x === 20) && (y === 19 || y === 20)) v = 140;
    plate.gray(x, y, v);
  }
  save(plate, "drill_plate");

  // 4 animation frames side by side; stripes shift each frame so the bit looks like it spins
  const bit = new Img(128, 32);
  for (let f = 0; f < 4; f++) {
    const shape = new Img(32, 32);
    for (let x = 2; x <= 31; x++) {
      const h = 1 + (x - 2) / 29 * 7.5;
      for (let y = 0; y < 32; y++) {
        const dy = y + 0.5 - 16;
        if (Math.abs(dy) > h) continue;
        const stripe = (((x + dy * 1.2 + f * 1.25) % 5) + 5) % 5 < 2.5;
        let v = stripe ? 235 : 160;
        v *= 0.72 + 0.28 * (1 - (dy / h + 1) / 2);
        if (x <= 3) v = 250;
        shape.gray(x, y, Math.round(v));
      }
    }
    shape.outline(60, 60, 60);
    for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
      const i = (y * 32 + x) * 4;
      if (shape.d[i + 3]) bit.set(f * 32 + x, y, shape.d[i], shape.d[i + 1], shape.d[i + 2], shape.d[i + 3]);
    }
  }
  save(bit, "drill_bit");
}

// ---------- particles ----------
function makeParticles() {
  const chip = new Img(8, 8);
  const rows = ["........", "..XX....", ".XHXX...", ".XXXXD..", "..XXDD..", "...DD...", "........", "........"];
  rows.forEach((row, y) => [...row].forEach((ch, x) => {
    if (ch === "H") chip.gray(x, y, 255); else if (ch === "X") chip.gray(x, y, 200); else if (ch === "D") chip.gray(x, y, 140);
  }));
  save(chip, "chip");

  const spark = new Img(16, 16);
  for (let y = 0; y < 16; y++) for (let x = 0; x < 16; x++) {
    const dx = Math.abs(x + 0.5 - 8), dy = Math.abs(y + 0.5 - 8);
    const v = Math.max(0, 1 - Math.min(dx, dy) * 0.55 - Math.max(dx, dy) / 8) + Math.max(0, 1 - Math.hypot(dx, dy) / 3.5);
    if (v > 0.05) spark.set(x, y, 255, 255, 255, Math.round(clamp(v, 0, 1) * 255));
  }
  save(spark, "spark", 2);

  const smoke = new Img(16, 16);
  for (let y = 0; y < 16; y++) for (let x = 0; x < 16; x++) {
    const r = Math.hypot(x + 0.5 - 8, y + 0.5 - 8) / 8;
    if (r < 1) smoke.set(x, y, 210, 210, 210, Math.round(Math.pow(1 - r, 1.5) * 200));
  }
  save(smoke, "smoke", 2);
}

makeRock(); makeOre(); makeGem(); makeCracks(); makeOoze();
makeWall(); makePick(); makeDrill(); makeParticles();

// ---------- Guardians: 2-frame sheets (64x32 = frame A | frame B), full colour, facing left ----------
// Each creature is a 32x32 character map (one char per pixel, "." = empty) plus a palette.
// The map is drawn with shape helpers (disc, limb, poly) and touched up pixel by pixel (put, pix).
// Palette entries are either a fixed [r,g,b] or ramp(c): a material that is shaded automatically,
// lit from the top-left (lighter where open to the top, darker where open below or to the right).
// seg(c) is the same but shades every chunk on its own (rock plates, boulders).
// Frame B is a copy of frame A with a small change made by the creature's `b` function.
// makeGuardian stands the feet on row 29 and keeps a 1px margin for the outline where it can.
// No random numbers are used here, so the older textures above keep their exact RNG sequence.
const seg = (c, hi, lo) => Object.assign(ramp(c, hi, lo), { seg: true });
const ramp = (c, hi = 1.25, lo = 0.62) => ({ ramp: [c.map((v) => clamp(Math.round(v * hi + 16), 0, 255)), c, c.map((v) => Math.round(v * lo))] });
const art = (top, text) => {
  const g = [];
  for (let y = 0; y < 32; y++) g.push(new Array(32).fill("."));
  text.split("\n").filter((l, i, a) => !(i === 0 && l.trim() === "") && !(i === a.length - 1 && l.trim() === ""))
    .forEach((line, i) => { [...line.replace(/\s+$/, "")].forEach((ch, x) => { if (x < 32 && top + i < 32) g[top + i][x] = ch; }); });
  return g;
};
const cloneGrid = (g) => g.map((r) => r.slice());
const put = (g, x, y, ch) => { x = Math.round(x); y = Math.round(y); if (x >= 0 && y >= 0 && x < 32 && y < 32) g[y][x] = ch; };
const line = (g, x0, y0, x1, y1, ch, w = 0) => {
  const n = Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0), 1);
  for (let s = 0; s <= n; s++) {
    const x = x0 + (x1 - x0) * s / n, y = y0 + (y1 - y0) * s / n;
    for (let d = 0; d <= w; d++) put(g, x + d, y, ch);
  }
};
const disc = (g, cx, cy, r, ch, sy = 1) => {
  for (let y = Math.floor(cy - r * sy) - 1; y <= cy + r * sy + 1; y++) for (let x = Math.floor(cx - r) - 1; x <= cx + r + 1; x++)
    if (Math.hypot(x + 0.5 - cx, (y + 0.5 - cy) / sy) <= r) put(g, x, y, ch);
};
// move every non-empty pixel inside the box by (dx, dy)
const shift = (g, x0, y0, x1, y1, dx, dy) => {
  const src = cloneGrid(g);
  for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) g[y][x] = ".";
  for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) if (src[y][x] !== ".") put(g, x + dx, y + dy, src[y][x]);
};

function renderGuardianFrame(g, pal, outlineColor) {
  const img = new Img(32, 32);
  const solid = (x, y) => x >= 0 && y >= 0 && x < 32 && y < 32 && g[y][x] !== ".";
  for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
    const ch = g[y][x];
    if (ch === ".") continue;
    const p = pal[ch];
    if (!p) throw new Error("no palette entry for '" + ch + "'");
    let c = p;
    if (p.ramp) {
      const same = (xx, yy) => solid(xx, yy) && pal[g[yy][xx]] === p;
      if (p.seg) { // separate chunks (rocks): every chunk gets its own lit top and shaded bottom
        if (!same(x, y - 1) || !same(x - 1, y) && !same(x, y - 2)) c = p.ramp[0];
        else if (!same(x, y + 1) || !same(x + 1, y)) c = p.ramp[2];
        else c = p.ramp[1];
      } else if (!solid(x, y - 1) || (!same(x, y - 1) && !solid(x - 1, y))) c = p.ramp[0];
      else if (!solid(x, y + 1) || !solid(x + 1, y)) c = p.ramp[2];
      else c = p.ramp[1];
    }
    img.set(x, y, c[0], c[1], c[2], c[3] === undefined ? 255 : c[3]);
  }
  img.outline(...outlineColor);
  return img;
}

function makeGuardian(name, def) {
  const a = def.grid();
  if (def.draw) def.draw(a);
  const b = cloneGrid(a);
  def.b(b);
  // stand the feet on row 29 (the cave floor), keep a 1px margin for the outline
  let bottom = 0, left = 31, right = 0, top = 31;
  a.forEach((r, y) => r.forEach((ch, x) => { if (ch !== ".") { bottom = Math.max(bottom, y); top = Math.min(top, y); left = Math.min(left, x); right = Math.max(right, x); } }));
  const dx = left < 1 && right < 30 ? 1 : right > 30 && left > 1 ? -1 : 0;
  if (bottom !== 29 || dx) for (const g of [a, b]) shift(g, 0, 0, 31, 31, dx, 29 - bottom);
  left += dx; right += dx;
  if (left < 1 || right > 30 || top + 29 - bottom < 1) console.log("  note: " + name + " touches the sheet edge (x " + left + "-" + right + ", top " + (top + 29 - bottom) + ")");
  const sheet = new Img(64, 32);
  [a, b].forEach((g, f) => {
    const img = renderGuardianFrame(g, def.pal, def.outline || [22, 16, 14]);
    for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
      const i = (y * 32 + x) * 4;
      if (img.d[i + 3]) sheet.set(f * 32 + x, y, img.d[i], img.d[i + 1], img.d[i + 2], img.d[i + 3]);
    }
  });
  save(sheet, name);
}

// thick line with round ends (limbs, tails, handles)
const limb = (g, x0, y0, x1, y1, r, ch) => {
  const n = Math.ceil(Math.hypot(x1 - x0, y1 - y0) * 2) + 1;
  for (let s = 0; s <= n; s++) disc(g, x0 + (x1 - x0) * s / n, y0 + (y1 - y0) * s / n, r, ch);
};
// filled polygon, points in pixel coordinates
const poly = (g, pts, ch) => {
  for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
    const px = x + 0.5, py = y + 0.5;
    let inside = false;
    for (let i = 0, j = pts.length - 1; i < pts.length; j = i++) {
      const [xi, yi] = pts[i], [xj, yj] = pts[j];
      if ((yi > py) !== (yj > py) && px < (xj - xi) * (py - yi) / (yj - yi) + xi) inside = !inside;
    }
    if (inside) g[y][x] = ch;
  }
};
// replace chars for which fn(x, y, ch) returns a new char
const recolor = (g, fn) => g.forEach((r, y) => r.forEach((ch, x) => { const n = fn(x, y, ch); if (n) r[x] = n; }));
const blank = () => art(0, "");
const pix = (g, top, text) => art(top, text).forEach((r, y) => r.forEach((ch, x) => { if (ch !== "." && ch !== " ") g[y][x] = ch === "_" ? "." : ch; }));

const GUARDIANS = {};
// distance (in pixels, 4-neighbour) from each pixel to the nearest empty pixel
const depth = (g) => {
  const d = g.map((r) => r.map((ch) => (ch === "." ? 0 : 99)));
  for (let it = 0; it < 32; it++) {
    let changed = false;
    for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
      if (!d[y][x]) continue;
      const n = Math.min(y > 0 ? d[y - 1][x] : 0, y < 31 ? d[y + 1][x] : 0, x > 0 ? d[y][x - 1] : 0, x < 31 ? d[y][x + 1] : 0) + 1;
      if (n < d[y][x]) { d[y][x] = n; changed = true; }
    }
    if (!changed) break;
  }
  return d;
};
// colour fire and lava by depth: edge, middle, core, hot centre
const fireShade = (g, ch, chars, steps) => {
  const d = depth(g);
  recolor(g, (x, y, c) => {
    if (c !== ch) return null;
    const v = d[y][x];
    return v <= steps[0] ? chars[0] : v <= steps[1] ? chars[1] : v <= steps[2] ? chars[2] : chars[3];
  });
};
// a seam pixel wherever one chunk (any char in `chunks`) touches a different chunk below or to the right
const seams = (g, chunks, seamCh) => {
  const src = cloneGrid(g), isC = (x, y) => x < 32 && y < 32 && chunks.includes(src[y][x]);
  recolor(g, (x, y, ch) => {
    if (!chunks.includes(ch)) return null;
    if ((isC(x + 1, y) && src[y][x + 1] !== ch) || (isC(x, y + 1) && src[y + 1][x] !== ch)) return seamCh;
    return null;
  });
};
// breathe in: everything above row `y` rises 1px while row `y` stays put (no gap opens up)
const heave = (g, y) => { for (let r = 0; r < y; r++) g[r] = g[r + 1].slice(); };
const hotter = (g) => recolor(g, (x, y, ch) => (ch === "O" ? "Y" : ch === "Y" ? "V" : null));

// Timber Wolf: prowling, pointed ears, bushy tail up. B: tail flicks.
GUARDIANS.g_wolf = {
  pal: { F: ramp([128, 112, 94]), D: ramp([86, 74, 64]), C: ramp([214, 198, 162]), E: [255, 214, 50], K: [26, 20, 18], W: [240, 236, 222], N: [60, 50, 44] },
  grid: () => {
    const g = art(2, `
...........................DD
..........................DFFD
.........................DFFFFD
.........................FFFFFD
..........................FFFFD
...........................FFCD
...........................FCCD
..........................FFCCD
...........DDDDD.........FFFCD
..D...D...DDDDDDDDDDDDDDFFFCD
..DD..DD.DDDDDDDDDDDDDDDDFFD
..DFD.DFDDDDDDDDDDDDDDDDDDD
..DFFDDFFFFFFFFFFFFFFFFFFFFF
..FFFFFFFFFFFFFFFFFFFFFFFFFFF
..FFKEFFFFFFFFFFFFFFFFFFFFFFFF
FFFFFFFFFFFFFFFFFFFFFFFFFFFFFF
NFFFFFFFFFFFFFFFFFFFFFFFFFFFFF
.KKKCFFFFFFCFFFFFFFFFFFFFFFFFF
..WCCCCCCCCCCFFFFFFFFFFFFFFFFF
...CC....CCCCCCCCCCCCCCDFFFFF
.........CCCCFF........DFFFFF
.........DDCFFF........DDFFFF
.........DD.FFF........DD.FFF
.........DD.FFF........DD..FFF
.........DD.FFF........DD..FFF
.........DD.FFF........DD..FFF
........DDD.FFFF......DDD.FFFF
........KKK.KKKK......KKK.KKKK
`);
    shift(g, 0, 0, 31, 31, 1, 0); shift(g, 25, 0, 31, 11, -1, 0);
    return g;
  },
  b: (g) => { shift(g, 24, 0, 31, 9, -1, 1); put(g, 27, 11, "F"); },
};

// Kobold Tunneler: hunched rat-dog with a pick over its shoulder and a candle on its head. B: flame flickers.
GUARDIANS.g_kobold = {
  pal: {
    B: ramp([142, 96, 58]), D: ramp([100, 66, 40]), T: ramp([212, 178, 122]), L: ramp([104, 98, 80]), H: ramp([124, 84, 46]),
    I: ramp([150, 152, 162]), W: ramp([236, 226, 192]), P: [196, 120, 120], K: [26, 20, 18], E: [255, 200, 60],
    Y: [255, 240, 140], O: [255, 160, 40], R: [230, 80, 30],
  },
  grid: () => {
    const g = blank();
    limb(g, 20, 25, 25, 27.5, 0.6, "D");                                     // thin tail
    limb(g, 16, 24, 16.5, 28.5, 1.3, "D");                                   // far leg
    disc(g, 14.5, 20.5, 4.8, "B");                                           // body
    poly(g, [[9.5, 21.5], [19.5, 21.5], [19.5, 26], [17.5, 25], [15.5, 26.5], [13.5, 25], [11.5, 26.5], [9.5, 25]], "L"); // ragged loincloth
    disc(g, 12, 13.5, 6, "B", 0.9);                                          // big head
    poly(g, [[8, 11], [0.5, 13.5], [1, 16], [8.5, 17.5]], "T");              // snout
    disc(g, 18.5, 10.5, 3.2, "B"); disc(g, 19, 11, 1.7, "P");                // round ear
    for (let y = 5; y <= 8; y++) for (let x = 11; x <= 13; x++) put(g, x, y, "W"); // candle
    put(g, 10, 9, "W"); put(g, 14, 9, "W"); put(g, 14, 10, "W"); put(g, 12, 4, "K");
    pix(g, 1, "............Y\n...........YOY\n...........ROR");
    limb(g, 13, 24, 23, 8, 0.55, "H");                                       // pick over the shoulder
    limb(g, 16, 5, 19, 5.5, 0.6, "I"); limb(g, 19, 5.5, 23, 7.5, 0.9, "I"); limb(g, 23, 7.5, 26.5, 11, 0.8, "I"); limb(g, 26.5, 11, 28, 14.5, 0.5, "I");
    limb(g, 11, 19.5, 15, 18.5, 1.3, "B"); disc(g, 15.8, 18.5, 1.5, "B");    // arm and fist on the handle
    limb(g, 11.5, 24.5, 10.5, 28.5, 1.4, "B");                               // near leg
    put(g, 8, 12, "E"); put(g, 7, 11, "K"); put(g, 8, 11, "K"); put(g, 1, 13, "K"); put(g, 0, 14, "K"); put(g, 1, 14, "K");
    line(g, 2, 16, 6, 16, "K"); put(g, 3, 17, "W");
    pix(g, 29, "........DDDD..DDDD");
    return g;
  },
  b: (g) => { pix(g, 1, "..........._Y_\n...........OYO\n...........RYR"); put(g, 11, 1, "Y"); put(g, 12, 1, "."); },
};

// Hogger: big hunched gnoll, hyena snout, dark mane, iron shoulder plate, spiked club. B: chest heaves.
GUARDIANS.g_hogger = {
  pal: {
    F: ramp([156, 78, 46]), D: ramp([112, 54, 34]), M: ramp([66, 36, 28]), T: ramp([200, 138, 90]), I: ramp([138, 140, 150]),
    L: ramp([98, 72, 46]), H: ramp([112, 78, 42]), S: [214, 214, 222], K: [26, 18, 14], E: [255, 210, 60], W: [236, 230, 210],
  },
  grid: () => {
    const g = blank();
    limb(g, 20, 19, 23, 24, 2.5, "D"); limb(g, 23, 24, 21.5, 28.5, 1.3, "D"); // far leg
    disc(g, 18.5, 11.5, 8.5, "F", 0.95); disc(g, 15.5, 17.5, 6, "F");           // hunched body
    poly(g, [[11, 4], [13, 1.5], [15, 3.5], [17, 1], [19, 3.5], [22, 2], [23, 5], [26, 4.5], [26, 8], [28, 9], [27, 13], [12, 8]], "M"); // mane
    disc(g, 8, 8.5, 4.6, "F");                                                   // head
    limb(g, 5, 10, 1.5, 10.5, 2.3, "F");                                         // hyena muzzle
    disc(g, 8.5, 3.5, 1.9, "F"); disc(g, 11.5, 4, 1.7, "M");                     // ears
    disc(g, 17, 8.5, 4.6, "I", 0.75);                                            // shoulder plate
    for (const [x, y] of [[14, 5], [17, 4], [20, 5]]) { put(g, x, y, "S"); put(g, x, y - 1, "S"); }
    limb(g, 15, 11, 10.5, 16, 2.5, "F"); limb(g, 10.5, 16, 7.5, 19, 2, "F"); disc(g, 7, 19.5, 2.1, "F"); // arm
    recolor(g, (x, y, ch) => ch === "F" && y >= 13 && y <= 21 && x >= 11 && x <= 20 && Math.hypot(x - 15, y - 17.5) < 4.2 ? "T" : null);
    for (let x = 9; x <= 22; x++) for (let y = 21; y <= 23; y++) if (g[y][x] !== ".") g[y][x] = "L";
    limb(g, 14, 21, 17, 24.5, 2.8, "F"); limb(g, 17, 24.5, 15, 28.5, 1.5, "F");  // near leg
    limb(g, 6.5, 21, 4.5, 23.5, 0.8, "H"); limb(g, 4.5, 24, 3.5, 27.5, 2.4, "H"); // spiked club
    for (const [x, y] of [[0, 24], [0, 27], [6, 23], [7, 26], [3, 21], [5, 29]]) put(g, x, y, "S");
    put(g, 7, 7, "E"); put(g, 6, 6, "K"); put(g, 7, 6, "K"); put(g, 0, 9, "K"); put(g, 0, 10, "K");
    line(g, 0, 12, 5, 12, "K"); put(g, 1, 11, "W"); put(g, 3, 11, "W"); put(g, 2, 13, "W");
    pix(g, 29, "..........KKKKKK....KKKK");
    return g;
  },
  b: (g) => heave(g, 20),
};

// Stonesplinter Skullthumper: squat trogg, huge fists to the floor, tiny head, crystals on the back, skull club. B: hunches lower.
GUARDIANS.g_trogg = {
  pal: {
    S: ramp([112, 126, 144]), A: seg([118, 132, 150]), D: ramp([78, 88, 104]), N: [64, 72, 88], C: ramp([196, 228, 240], 1.1), B: ramp([226, 214, 186]), H: ramp([104, 72, 42]),
    K: [24, 22, 28], E: [255, 110, 50], L: ramp([96, 74, 52]),
  },
  grid: () => {
    const g = blank();
    limb(g, 21, 10, 25, 18, 3, "D"); disc(g, 25.5, 21.5, 3.2, "D");         // far arm and fist
    limb(g, 26, 21, 28, 10, 0.7, "H"); disc(g, 27.8, 7.5, 2.3, "B");          // skull club
    limb(g, 21, 21, 21.5, 27, 2.4, "D");                                    // far leg
    for (const pts of [[[11, 8], [11, 1.5], [14.5, 6]], [[15, 6], [17.5, 1], [19, 7]], [[19, 8], [23, 3.5], [23, 10.5]], [[22, 11], [26.5, 8], [25, 14]]]) poly(g, pts, "C");
    disc(g, 16, 13.5, 7.8, "S", 0.9); disc(g, 15, 19, 5.5, "S");             // hunched torso
    limb(g, 15, 22, 15, 27, 2.6, "S");                                      // near leg
    for (let x = 10; x <= 21; x++) for (let y = 21; y <= 23; y++) if (g[y][x] === "S") g[y][x] = "L";
    disc(g, 6.5, 12.5, 3.3, "S");                                           // tiny head
    disc(g, 10.5, 12, 3.8, "A");                                            // shoulder
    limb(g, 10, 13, 6, 20, 3, "A"); disc(g, 5.6, 25, 4.5, "A");              // arm and huge fist
    seams(g, "SAL", "N");
    put(g, 4, 12, "E"); put(g, 5, 12, "E"); line(g, 3, 11, 6, 11, "K"); line(g, 3, 14.5, 6, 14.5, "K");
    for (const y of [23, 25, 27]) line(g, 2, y, 4, y, "N");                // knuckles
    line(g, 5, 21, 8, 21, "N");                                             // wrist
    put(g, 27, 7, "K"); put(g, 29, 7, "K"); put(g, 28, 9, "K");
    return g;
  },
  b: (g) => { shift(g, 11, 0, 31, 20, 0, 1); },
};

// Greater Rock Elemental: boulder chunks, fists floating apart from the body, glowing eye slits. B: fists bob.
GUARDIANS.g_rockele = {
  pal: {
    a: seg([150, 138, 120]), b: seg([140, 128, 112]), c: seg([150, 138, 120]), d: seg([176, 162, 140]), e: seg([156, 144, 124]),
    f: seg([156, 144, 124]), g: seg([156, 144, 124]), x: seg([104, 94, 84]), y: seg([104, 94, 84]), z: seg([104, 94, 84]),
    N: [58, 48, 42], Y: [255, 220, 80], O: [255, 140, 30], K: [24, 20, 18],
  },
  grid: () => {
    const g = blank();
    disc(g, 23.5, 8.5, 3.8, "x");                                           // far shoulder
    disc(g, 26.6, 19.5, 3.4, "y");                                          // far fist, floating
    limb(g, 20, 23, 20.5, 28.5, 2.6, "z");                                  // far leg
    disc(g, 16, 20.5, 5.6, "b", 0.8);                                       // lower torso
    disc(g, 16, 12.5, 7.4, "a", 0.88);                                      // boulder chest
    limb(g, 12, 23, 11.5, 28.5, 2.8, "c");                                  // near leg
    disc(g, 12, 5.5, 4, "d", 0.85);                                         // head pushed forward
    disc(g, 8, 10.5, 4, "e");                                               // near shoulder
    disc(g, 5.8, 15.8, 1.2, "f");                                           // pebble in the gap
    disc(g, 4.8, 21, 3.8, "g");                                             // near fist, floating
    seams(g, "abcdefgxyz", "N");
    for (const [x0, y0, x1, y1] of [[14, 11, 17, 13], [17, 13, 17, 16], [20, 9, 21, 11], [4, 20, 6, 21], [26, 18, 27, 20]]) line(g, x0, y0, x1, y1, "N");
    pix(g, 4, "........KKK.KKK\n........YYY.YYO\n.........O...O");
    return g;
  },
  b: (g) => { shift(g, 0, 14, 9, 26, 0, -1); shift(g, 22, 15, 31, 24, 0, -1); },
};

// Dark Iron Taskmaster: stocky dwarf, horned helm, black beard, red eyes, whip curling forward. B: whip end moves.
GUARDIANS.g_taskmaster = {
  pal: {
    A: ramp([88, 90, 106]), M: ramp([60, 60, 72]), T: ramp([196, 112, 48]), S: ramp([140, 136, 140]), B: ramp([34, 28, 28], 2.2),
    O: ramp([214, 204, 174]), H: ramp([140, 90, 50]), E: [255, 60, 40], K: [18, 14, 16],
  },
  grid: () => {
    const g = blank();
    limb(g, 18, 23, 19, 28, 2.3, "M");                                      // far leg
    disc(g, 15, 18, 7.5, "A", 0.95);                                        // armoured body
    for (let x = 7; x <= 23; x++) for (let y = 21; y <= 22; y++) if (g[y][x] === "A") g[y][x] = "T";
    limb(g, 11, 23, 11, 28, 2.4, "A");                                      // near leg
    pix(g, 28, ".........MMMMMM....MMMMM\n........MMMMMMM...MMMMMM");
    disc(g, 21, 13, 3.4, "M");                                              // far pauldron
    disc(g, 12, 9.5, 4.6, "S");                                             // head
    poly(g, [[6, 8], [7, 3.5], [12, 2.5], [17, 3.5], [18.5, 8]], "A");      // helm
    for (let x = 6; x <= 18; x++) put(g, x, 8, "M");
    poly(g, [[7, 6], [3, 4.5], [2, 1], [5, 3.5], [9, 4]], "O");             // horns
    poly(g, [[16, 4], [20, 2.5], [22, 0.5], [21, 4.5], [18, 7]], "O");
    poly(g, [[6, 12], [15, 11], [15.5, 16], [13, 22], [10, 23], [7, 20]], "B"); // beard
    for (const [x, y] of [[9, 14], [9, 15], [12, 15], [12, 16], [12, 17], [10, 19], [10, 20]]) put(g, x, y, "M");
    put(g, 9, 10, "E"); put(g, 10, 10, "E"); put(g, 8, 9, "K"); put(g, 9, 9, "K"); put(g, 10, 9, "K");
    put(g, 7, 11, "S"); put(g, 6, 11, "S");
    disc(g, 17, 14, 3.2, "A");                                              // near pauldron
    put(g, 16, 12, "T"); put(g, 18, 13, "T"); put(g, 15, 22, "O");
    limb(g, 16, 16, 9, 18, 1.6, "A"); disc(g, 7, 18, 1.7, "S");             // arm, fist with whip
    limb(g, 6, 18, 2, 17, 0.5, "H");
    for (const [x, y] of [[1, 18], [0, 19], [0, 20], [0, 21], [1, 22], [1, 23], [2, 24], [3, 25], [4, 25], [5, 25], [6, 24], [6, 23], [5, 22]]) put(g, x, y, "H");
    return g;
  },
  b: (g) => { for (const [x, y] of [[6, 24], [6, 23], [5, 22]]) put(g, x, y, "."); put(g, 6, 25, "H"); put(g, 7, 25, "H"); put(g, 8, 24, "H"); },
};

// Core Hound: wide two-headed hound of black rock with lava cracks. B: cracks pulse brighter.
GUARDIANS.g_corehound = {
  pal: {
    R: ramp([110, 50, 40]), D: ramp([74, 36, 32]), O: [255, 120, 30], Y: [255, 206, 70], V: [255, 248, 190], K: [20, 10, 8], W: [240, 220, 180],
  },
  outline: [16, 8, 6],
  grid: () => {
    const g = blank();
    limb(g, 12, 20, 12, 28.5, 1.8, "D"); limb(g, 23, 20, 24, 28.5, 1.8, "D"); // far legs
    disc(g, 19, 14.5, 9, "R", 0.62);                                          // wide body
    for (const pts of [[[14, 9], [15, 5], [18, 8.5]], [[18, 8.5], [20, 4.5], [22, 8.5]], [[22, 9], [25, 5.5], [26, 10]]]) poly(g, pts, "R");
    limb(g, 27, 12, 29, 9.5, 1.2, "R");                                       // tail
    limb(g, 13, 12, 9, 8, 2.6, "D"); disc(g, 7.5, 7.5, 3.3, "D"); limb(g, 6, 9, 2.5, 9.5, 1.7, "D"); // far (upper) head
    limb(g, 13, 15, 8, 16, 3, "R"); disc(g, 6.5, 16, 3.5, "R"); limb(g, 5, 18, 1, 18.5, 1.9, "R");  // near (lower) head
    poly(g, [[6, 13], [8, 9.5], [9, 13]], "R"); poly(g, [[8, 5], [10, 2], [10.5, 6]], "D");
    limb(g, 14, 20, 14, 28.5, 2, "R"); limb(g, 25, 19, 26, 28.5, 2.1, "R");  // near legs
    for (const [x0, y0, x1, y1] of [[15, 11, 18, 14], [18, 14, 21, 13], [21, 13, 24, 16], [17, 17, 20, 18], [24, 11, 26, 13], [13, 23, 14, 26], [25, 23, 26, 25], [8, 15, 9, 17]]) line(g, x0, y0, x1, y1, "O");
    for (const [x, y] of [[18, 14], [22, 14], [19, 18]]) put(g, x, y, "Y");
    put(g, 4, 16, "Y"); put(g, 5, 7, "Y");                                   // eyes
    line(g, 1, 19.5, 5, 19.5, "O"); put(g, 2, 19, "W"); put(g, 4, 19, "W");  // glowing maws
    line(g, 1, 10.5, 4, 10.5, "O");
    pix(g, 29, "..........KKKK.......KKKKK");
    shift(g, 0, 0, 31, 31, 1, 0);
    return g;
  },
  b: hotter,
};

// Firelord: a flame shaped like a man, arms raised, tapering to a flame base. B: the flame tips swap.
const firelordShape = (g, f) => {
  poly(g, [[6, 29.5], [10, 26], [12, 22], [12, 18], [20, 18], [20, 22], [22, 26], [27, 29.5]], "F");   // flame base on the floor
  poly(g, [[5, 29.5], [6, 25.5 + f], [9, 29.5]], "F"); poly(g, [[24, 29.5], [26.5, 25 - f], [28, 29.5]], "F");
  poly(g, [[8.5, 12], [23.5, 12], [21, 16.5], [20, 20], [12, 20], [11, 16.5]], "F");                  // broad chest, narrow waist
  disc(g, 15, 8, 3.6, "F", 1.1);                                                                      // head
  poly(g, [[11.5, 8], [11 - f, 2 + f], [13.5, 5], [15.5, 0.5 + 2 * f], [17, 5], [19.5 + f, 2 - f], [18.5, 8]], "F"); // flame crown
  limb(g, 10, 13, 6, 10, 1.9, "F"); limb(g, 6, 10, 5, 5, 1.5, "F");                                   // arms raised
  limb(g, 22, 13, 26, 10, 1.9, "F"); limb(g, 26, 10, 27, 5, 1.5, "F");
  poly(g, [[3, 5], [2.5 + f, 0 + f], [5, 2.5], [7 - f, -0.5 + f], [7.5, 5]], "F");                    // flames rising from the hands
  poly(g, [[25, 5], [25 + f, -0.5 + f], [27.5, 2.5], [30 - f, 0 + f], [29.5, 5]], "F");
};
const firelordFrame = (f) => {
  const g = blank(); firelordShape(g, f); fireShade(g, "F", ["r", "o", "y", "w"], [1, 2, 4]);
  pix(g, 8, "............KK.KK"); return g;
};
GUARDIANS.g_firelord = {
  pal: { F: [0, 0, 0], r: [204, 44, 20], o: [252, 124, 30], y: [255, 208, 72], w: [255, 248, 206], K: [80, 16, 6] },
  outline: [60, 10, 4],
  grid: () => firelordFrame(0),
  b: (g) => firelordFrame(1).forEach((r, y) => { g[y] = r; }),
};

// Molten Giant: basalt plates joined by lava, huge craggy shoulders, small hunched head, glowing core. B: the lava glows brighter.
GUARDIANS.g_moltengiant = {
  pal: {
    s: seg([84, 76, 74]), h: seg([108, 98, 94]), c: seg([70, 64, 64]), a: seg([84, 76, 74]), b: seg([78, 70, 70]), f: seg([88, 80, 78]),
    l: seg([72, 66, 66]), x: seg([54, 50, 52]), y: seg([54, 50, 52]), z: seg([58, 54, 56]), m: seg([52, 48, 50]),
    O: [255, 120, 30], Y: [255, 206, 70], V: [255, 248, 190], E: [255, 244, 170], K: [18, 14, 14],
  },
  outline: [14, 10, 10],
  grid: () => {
    const g = blank();
    limb(g, 27, 10, 27.8, 15, 2.6, "x"); limb(g, 27.8, 16.5, 27.8, 19, 2.2, "y"); disc(g, 27.4, 22.5, 2.9, "z"); // far arm
    limb(g, 19.8, 22, 20.5, 26.5, 2.9, "m");                                                          // far leg
    poly(g, [[10, 12], [24, 12], [21.5, 18], [21, 23], [11.5, 23], [11, 18]], "c");                  // chest narrowing to the hips
    limb(g, 12.5, 22, 11.8, 26.5, 3, "l");                                                        // near leg
    poly(g, [[2, 13], [2.5, 7], [5, 4], [7, 1.5], [9.5, 4], [12, 3], [15, 4.5], [18, 3.5], [21, 1.5], [23.5, 4], [27, 5], [30, 8.5], [30, 13], [24, 14], [9, 14]], "s"); // craggy shoulders
    disc(g, 12, 10, 3.2, "h");                                                                    // small head, hunched forward
    limb(g, 5, 10, 4.2, 15, 3, "a"); limb(g, 4.2, 16.5, 4.2, 19, 2.6, "b"); disc(g, 4.6, 22.5, 3.4, "f"); // near arm, fist on the floor
    seams(g, "shcabflxyzm", "O");
    for (const [x0, y0, x1, y1] of [[14, 6, 17, 8], [17, 8, 20, 6], [24, 7, 26, 10], [13, 17, 16, 15], [19, 15, 16, 15], [16, 15, 16, 20], [4, 21, 6, 23], [25, 21, 27, 23]]) line(g, x0, y0, x1, y1, "O");
    disc(g, 16, 15.5, 1.3, "Y"); put(g, 16, 15, "V");                                             // molten core
    pix(g, 9, "..........K..K\n.........EE.E\n..........OOO");
    return g;
  },
  b: hotter,
};

// Lava Surger: a rearing wave of lava with an angry face. B: the crest curls over and drops fall.
const surgerFrame = (curl) => {
  const g = blank();
  const c = curl ? 1 : 0;
  poly(g, [[1, 29.5], [4, 25], [7, 21], [10, 16], [11, 12], [11, 8 + c], [9, 6.5 + c], [6, 7 + c], [5, 9.5 + c], [3.5, 11 + c],
    [2, 9 + c], [1.5, 6], [3, 3], [7, 1], [13, 0.5], [19, 2], [24, 5.5], [27.5, 11], [29, 17], [30, 22], [30.5, 29.5]], "L");
  for (const [x, y, r] of [[3.8, 27, 2.6], [26.5, 26.5, 3], [16, 27.5, 3]]) disc(g, x, y, r, "L");
  disc(g, 2.2, 14 + 2 * c, 0.9, "L"); disc(g, 5, 16 - c, 0.7, "L");                    // falling drops
  fireShade(g, "L", ["r", "o", "y", "w"], [1, 3, 5]);
  for (const [x0, y0, x1, y1] of [[13, 3, 21, 6], [22, 9, 25, 14], [20, 18, 24, 22], [8, 24, 12, 22]]) line(g, x0, y0, x1, y1, "o");
  for (const [x, y] of [[23, 8], [24, 8], [24, 9], [26, 15], [27, 15], [27, 16], [21, 21], [22, 21], [25, 24], [10, 26], [11, 26], [28, 20]]) put(g, x, y, "C");
  pix(g, 9, "...........KK......KK\n.............KK..KK\n............KEEK.KEEK\n.............KK...KK");
  pix(g, 14, "............KKKKK\n...........KKKKKKK\n...........KKwwwKK\n............KKKKK");
  return g;
};
GUARDIANS.g_lavasurger = {
  pal: { L: [0, 0, 0], r: [190, 46, 20], o: [240, 104, 28], y: [255, 168, 50], w: [255, 222, 110], C: ramp([74, 40, 32]), K: [40, 10, 4], E: [255, 252, 220] },
  outline: [50, 12, 4],
  grid: () => surgerFrame(0),
  b: (g) => surgerFrame(1).forEach((r, y) => { g[y] = r; }),
};

for (const [name, def] of Object.entries(GUARDIANS)) makeGuardian(name, def);

// ---------- Gadgets: full colour, not tinted. Drawn at 8x8 / 16x16 and scaled 4x, ----------
// so one art pixel matches the vein and Guardians when shown at their native size.
const charMap = (img, rows, pal) => rows.forEach((row, y) => [...row].forEach((ch, x) => { if (pal[ch]) img.set(x, y, ...pal[ch]); }));

// Goblin land mine, 32x32: dark iron dome with a red light on top, on a little dirt patch.
// Centre at x=16, the dirt patch's bottom edge is the bottom of the texture.
function makeLandmine() {
  const img = new Img(8, 8);
  charMap(img, [
    "....W...",
    "...KRK..",
    "..KhmmK.",
    ".KhmmmdK",
    ".KbBbBbK",
    "..KKKKK.",
    "ssssssss",
    ".ssssss.",
  ], {
    W: [255, 200, 180, 255], R: [225, 40, 30], K: [24, 24, 28], h: [120, 124, 134], m: [74, 76, 86], d: [48, 50, 58],
    b: [150, 128, 70], B: [96, 80, 44], s: [40, 30, 22, 150],
  });
  save(img, "landmine");
}

// Dynamite, 32x32: upright red stick with a paper band and a lit fuse. Fuse spark at top centre,
// base of the stick at the bottom centre.
function makeDynamite() {
  const img = new Img(8, 8);
  charMap(img, [
    "...Yw...",
    "...yf...",
    "..KfKK..",
    "..KhrdK.",
    "..KTtuK.",
    "..KhrdK.",
    "..KhrdK.",
    "..KKKKK.",
  ], {
    Y: [255, 230, 120], w: [255, 255, 230], y: [255, 150, 40], f: [150, 140, 120], K: [40, 16, 14],
    h: [240, 90, 70], r: [196, 36, 30], d: [128, 20, 20], T: [236, 214, 160], t: [200, 176, 120], u: [150, 128, 84],
  });
  save(img, "dynamite");
}

// Explosion, 64x64: spiky burst with a white-hot core, yellow, orange and a dark red rim,
// plus a few loose embers. Meant for ADD blend, so everything fades toward black at the edge.
function makeExplosion() {
  setSeed(9137);
  const img = new Img(16, 16);
  const spikes = [];
  for (let k = 0; k < 8; k++) spikes.push(0.75 + rnd() * 0.25);
  const radius = (ang) => {
    const t = ((ang / (Math.PI * 2)) * 8 + 8) % 8, k = Math.floor(t), f = t - k;
    const tip = 1 - Math.abs(f - 0.5) * 2;                 // 0 between spikes, 1 at a spike
    return 4.3 + tip * tip * 3.2 * spikes[k];
  };
  const bands = [[0.32, [255, 255, 235]], [0.55, [255, 236, 120]], [0.78, [255, 160, 40]], [1.01, [200, 60, 16]]];
  for (let y = 0; y < 16; y++) for (let x = 0; x < 16; x++) {
    const dx = x + 0.5 - 8, dy = y + 0.5 - 8, r = Math.hypot(dx, dy) / radius(Math.atan2(dy, dx) - 0.2);
    if (r > 1) continue;
    const [, c] = bands.find(([lim]) => r - (dx + dy) * 0.012 < lim) || bands[3];  // core sits a bit up-left
    img.set(x, y, ...c, r > 0.78 ? 200 : 255);
  }
  for (const [x, y] of [[1, 3], [14, 2], [15, 11], [2, 13], [11, 15]]) img.set(x, y, 230, 110, 30, 200);
  save(img, "explosion");
}

makeLandmine(); makeDynamite(); makeExplosion();

// Lift cage, 32x32 (128x128 file), full colour (not tinted). Rope runs from the top edge
// (x=15..16) down to the cage; the cage body spans x=6..25, y=6..30 with 1px outline.
function makeLiftCage() {
  const img = new Img(32, 32);
  const W = [[176, 124, 72], [138, 92, 50], [92, 60, 32]];   // wood hi/mid/lo
  const I = [[150, 150, 158], [104, 104, 112], [64, 64, 72]]; // iron hi/mid/lo
  const R = [[214, 186, 130], [168, 138, 88]];               // rope
  const fill = (x0, y0, x1, y1, f) => { for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) img.set(x, y, ...f(x, y)); };
  // rope (twisted) and shackle
  fill(15, 0, 16, 3, (x, y) => R[(x + y) & 1]);
  fill(14, 4, 17, 4, (x) => (x === 14 ? I[0] : I[1])); fill(14, 5, 14, 5, () => I[1]); fill(17, 5, 17, 5, () => I[2]);
  // side chains from shackle down to beam corners
  for (let k = 0; k < 6; k++) { img.set(13 - k, 5 + Math.floor(k / 6), ...I[k & 1 ? 2 : 0]); img.set(18 + k, 5, ...I[k & 1 ? 2 : 1]); }
  // top beam and floor (wood planks, lit top edge)
  fill(6, 6, 25, 8, (x, y) => (y === 6 ? W[0] : y === 8 ? W[2] : (x % 7 === 3 ? W[2] : W[1])));
  fill(6, 27, 25, 30, (x, y) => (y === 27 ? W[0] : y === 30 ? W[2] : (x % 5 === 0 ? W[2] : W[1])));
  // middle rail
  fill(7, 17, 24, 18, (x, y) => (y === 17 ? W[0] : W[2]));
  // iron corner posts (lit on the left side)
  fill(6, 9, 7, 26, (x) => (x === 6 ? I[0] : I[1]));
  fill(24, 9, 25, 26, (x) => (x === 24 ? I[1] : I[2]));
  // thin iron bars
  for (const bx of [11, 15, 16, 20]) fill(bx, 9, bx, 26, (x, y) => (y === 17 || y === 18 ? W[2] : x === 16 ? I[2] : I[1]));
  // rivets on beams
  for (const [x, y] of [[7, 7], [24, 7], [7, 28], [24, 28], [15, 7], [16, 28]]) img.set(x, y, 200, 200, 210);
  img.outline(28, 20, 16);
  save(img, "lift_cage");
}

// Lift icon, 16x16 (64x64 file): small cage on a rope with up/down arrows. Full colour.
function makeLiftIcon() {
  const img = new Img(16, 16);
  charMap(img, [
    ".......r........",
    ".......R........",
    ".......r........",
    "...WWWWWWWWW....",
    "...wiwiwiwiw....",
    "...i.i.i.i.i.Y..",
    "...i.i.i.i.iYYY.",
    "...wwwwwwwww....",
    "...i.i.i.i.i....",
    "...i.i.i.i.iYYY.",
    "...WWWWWWWWW.Y..",
    "...dddddddddd...",
  ].map((r) => r.slice(0, 16)), {
    r: [168, 138, 88], R: [214, 186, 130], W: [176, 124, 72], w: [138, 92, 50], d: [92, 60, 32],
    i: [130, 130, 140], Y: [255, 214, 90],
  });
  img.outline(24, 16, 12);
  save(img, "lift_icon");
}

makeLiftCage(); makeLiftIcon();

// ---------- Guardian Seal barrier (64x16 design -> 256x64 file), grayscale, tinted per Guardian ----------
// A band of fitted rune-stones across the shaft with a round seal keystone in the middle.
// seal_crumble is the same band broken apart (gaps, dropped/tilted blocks, falling chips).
function sealBand(broken) {
  setSeed(broken ? 9071 : 9070);
  const img = new Img(64, 16);
  // block layout: [x0, x1] per row; two courses (rows 3-8 and 9-13)
  const courses = [
    { y0: 3, y1: 8, cuts: [0, 9, 19, 27, 37, 45, 55, 64] },
    { y0: 9, y1: 13, cuts: [0, 5, 14, 23, 41, 50, 59, 64] },
  ];
  const gone = broken ? new Set(["0:2", "1:5", "0:5", "1:1"]) : new Set();
  const drop = broken ? { "0:1": 2, "0:6": 1, "1:6": 1, "0:0": 1, "1:2": 1 } : {};
  courses.forEach((c, ci) => {
    for (let b = 0; b + 1 < c.cuts.length; b++) {
      const key = ci + ":" + b;
      if (gone.has(key)) continue;
      const x0 = c.cuts[b] + (b ? 1 : 0), x1 = c.cuts[b + 1] - 1, dy = drop[key] || 0;
      for (let y = c.y0; y <= c.y1; y++) for (let x = x0; x <= x1; x++) {
        const cornerCut = broken && ((x === x0 || x === x1) && (y === c.y0 || y === c.y1)) && rnd() < 0.7;
        if (cornerCut) continue;
        let v = 168 + Math.floor(rnd() * 14);
        if (y === c.y0 || x === x0) v = 222;          // lit top/left edge
        else if (y === c.y1 || x === x1) v = 112;     // shaded bottom/right
        img.gray(x, y + dy, v);
      }
      // carved rune on some blocks: short dark strokes with a lit lip under them
      if ((b + ci) % 2 === 0 && x1 - x0 > 5) {
        const mx = (x0 + x1) >> 1, my = ((c.y0 + c.y1) >> 1) + dy;
        const shapes = [[[0, -1], [0, 0], [0, 1], [-1, -1], [1, 1]], [[-1, 0], [0, 0], [1, 0], [0, -1], [0, 1]],
          [[-1, -1], [0, 0], [1, 1], [1, -1], [-1, 1]], [[-1, 1], [0, 0], [1, -1], [0, 1]]];
        for (const [px, py] of shapes[(b * 3 + ci) % shapes.length]) {
          img.gray(mx + px, my + py, 70);
          if (img.a(mx + px + 1, my + py + 1) && !shapes[0].includes(0)) img.gray(mx + px + 1, my + py + 1, 205);
        }
      }
      if (broken) { // cracks across the remaining blocks
        let x = x0 + 1 + Math.floor(rnd() * Math.max(1, x1 - x0 - 2)), y = c.y0 + dy;
        while (y <= c.y1 + dy) { img.gray(x, y, 60); x += rnd() < 0.5 ? 1 : -1; y++; }
      }
    }
  });
  // round seal keystone in the middle (x 26..37, y 1..14)
  const cx = 31.5, cy = 7.5;
  const keyOff = broken ? 2 : 0;
  for (let y = 0; y < 16; y++) for (let x = 24; x < 40; x++) {
    const d = Math.hypot(x - cx, (y - cy) * 1.05);
    if (d > 6.9) continue;
    if (broken && x > 31 && x < 34 && y > 1) continue; // split down the middle
    const side = broken ? (x < 32 ? -keyOff : keyOff) : 0;
    const yy = y + (broken && x >= 32 ? 1 : 0);
    let v = 196;
    if (d > 5.9) v = (x - cx) + (y - cy) < 0 ? 236 : 120;        // rim, lit top-left
    else if (d > 4.6) v = 150;                                     // ring groove
    else v = 206 - Math.round((x - cx + y - cy) * 3);
    img.gray(x + side, yy, v);
  }
  // seal sigil: an eye/diamond carved in the keystone (whole only, plus halves when broken)
  const sig = [[0, -3], [-1, -2], [1, -2], [-2, -1], [2, -1], [-3, 0], [3, 0], [-2, 1], [2, 1], [-1, 2], [1, 2], [0, 3], [0, 0], [-1, 0], [1, 0], [0, -1], [0, 1]];
  for (const [px, py] of sig) {
    let x = 32 + px, y = 8 + py;
    if (broken) { if (x >= 32 && x <= 33) continue; x += x < 32 ? -keyOff : keyOff; y += x >= 32 ? 1 : 0; }
    img.gray(x - 0.5, y, 64);
    if (!img.a(x + 0.5, y + 1) || true) img.gray(x + 0.5, y + 1, img.a(x + 0.5, y + 1) ? 214 : 0, img.a(x + 0.5, y + 1));
  }
  if (broken) { // falling chips and dust below/around
    for (let i = 0; i < 16; i++) {
      const x = 2 + Math.floor(rnd() * 60), y = 12 + Math.floor(rnd() * 4);
      if (img.a(x, y)) continue;
      img.gray(x, y, 140 + Math.floor(rnd() * 60));
      if (rnd() < 0.4) img.gray(x + 1, y, 110);
    }
    for (let i = 0; i < 6; i++) img.gray(20 + Math.floor(rnd() * 24), Math.floor(rnd() * 2), 180);
  }
  img.outline(34, 34, 34);
  return img;
}
save(sealBand(false), "seal_barrier");
save(sealBand(true), "seal_crumble");
