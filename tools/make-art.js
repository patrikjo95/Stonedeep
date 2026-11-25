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
