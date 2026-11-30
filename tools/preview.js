// Renders a PNG preview of the textures in ../media, tinted roughly as in game,
// so the art can be checked without starting WoW.
// Run with:  node tools/preview.js   -> writes stonedeep-preview.png in the temp folder
//            and stonedeep-guardians.png (both frames of every Guardian sheet)
// Optional:  node tools/preview.js out.png

const fs = require("fs"), zlib = require("zlib"), path = require("path"), os = require("os");
const MEDIA = path.join(__dirname, "..", "media");
const OUT = process.argv[2] || path.join(os.tmpdir(), "stonedeep-preview.png");

function readTGA(name) {
  const b = fs.readFileSync(path.join(MEDIA, name + ".tga"));
  const w = b.readUInt16LE(12), h = b.readUInt16LE(14), topLeft = (b[17] & 0x20) !== 0;
  const d = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const sy = topLeft ? y : h - 1 - y, s = 18 + (sy * w + x) * 4, o = (y * w + x) * 4;
    d[o] = b[s + 2]; d[o + 1] = b[s + 1]; d[o + 2] = b[s]; d[o + 3] = b[s + 3];
  }
  return { w, h, d };
}

let W = 640, H = 300, C = new Float32Array(W * H * 3);
// Draw texture `name` at (x0,y0) scaled to `size`, tinted. sx/sw pick a slice (for sprite sheets).
function blit(name, x0, y0, size, tint = [1, 1, 1], sx = 0, sw = null, add = false) {
  const t = readTGA(name);
  sw = sw || t.w;
  const [tw, th] = size;
  for (let y = 0; y < th; y++) for (let x = 0; x < tw; x++) {
    const tx = sx + Math.floor(x * sw / tw), ty = Math.floor(y * t.h / th), i = (ty * t.w + tx) * 4;
    const a = t.d[i + 3] / 255;
    if (!a) continue;
    const X = x0 + x, Y = y0 + y;
    if (X < 0 || Y < 0 || X >= W || Y >= H) continue;
    const o = (Y * W + X) * 3;
    for (let k = 0; k < 3; k++) C[o + k] = (add ? C[o + k] : C[o + k] * (1 - a)) + (t.d[i + k] / 255) * tint[k] * a;
  }
}

// A scene like the game's, plus a gem pocket and an ooze vein for comparison.
blit("wall", 0, 0, [W, H], [0.55, 0.45, 0.35]);
blit("vein_rock", 230, 70, [180, 180], [0.9, 0.85, 0.8]);
blit("vein_ore", 230, 70, [180, 180], [0.95, 0.55, 0.3]);
blit("vein_cracks2", 230, 70, [180, 180]);
blit("pick_handle", 110, 90, [120, 120]);
blit("pick_head", 110, 90, [120, 120], [0.55, 0.85, 1.0]);
blit("drill_bit", 395, 120, [80, 80], [0.55, 0.85, 1.0], 0, 128);
blit("drill_body", 472, 120, [80, 80]);
blit("drill_plate", 472, 120, [80, 80], [0.55, 0.85, 1.0]);
blit("vein_rock", 20, 180, [110, 110], [0.8, 0.8, 0.8]);
blit("vein_gem", 20, 180, [110, 110], [0.4, 0.9, 0.5]);
blit("vein_rock", 520, 10, [110, 110], [0.8, 0.8, 0.8]);
blit("vein_ore", 520, 10, [110, 110], [0.35, 0.85, 0.7]);
blit("vein_ooze", 520, 10, [110, 110]);
// Gadgets: land mines on the floor, a dynamite stick, an explosion (ADD blend, like in game).
blit("landmine", 150, 250, [40, 40]); blit("landmine", 190, 250, [40, 40]);
blit("dynamite", 420, 230, [48, 48]);
blit("explosion", 470, 190, [96, 96], [1, 1, 1], 0, null, true);
blit("lift_cage", 20, 20, [128, 128]);
blit("lift_icon", 120, 230, [64, 64]);

// Minimal PNG encoder
function writePNG(file) {
const raw = Buffer.alloc((W * 3 + 1) * H);
for (let y = 0; y < H; y++) for (let x = 0; x < W * 3; x++)
  raw[y * (W * 3 + 1) + 1 + x] = Math.round(Math.min(1, C[y * W * 3 + x]) * 255);
const table = [];
for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; table[n] = c; }
const crc = (buf) => { let c = -1; for (const x of buf) c = table[(c ^ x) & 255] ^ (c >>> 8); return (c ^ -1) >>> 0; };
const chunk = (type, data) => {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
  const td = Buffer.concat([Buffer.from(type), data]);
  const c = Buffer.alloc(4); c.writeUInt32BE(crc(td));
  return Buffer.concat([len, td, c]);
};
const ihdr = Buffer.alloc(13);
ihdr.writeUInt32BE(W, 0); ihdr.writeUInt32BE(H, 4); ihdr[8] = 8; ihdr[9] = 2;
fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
  chunk("IHDR", ihdr), chunk("IDAT", zlib.deflateSync(raw)), chunk("IEND", Buffer.alloc(0))]));
console.log("wrote " + file);
}
writePNG(OUT);

// Guardians: frame A and B of each sheet side by side, about the in-game size, over the cave wall.
const GUARDIANS = ["g_wolf", "g_kobold", "g_hogger", "g_trogg", "g_rockele", "g_taskmaster",
  "g_corehound", "g_firelord", "g_moltengiant", "g_lavasurger"].filter((n) => fs.existsSync(path.join(MEDIA, n + ".tga")));
W = 4 * 2 * 128 + 5 * 16; H = 3 * 128 + 4 * 16; C = new Float32Array(W * H * 3);
blit("wall", 0, 0, [W, H], [0.55, 0.45, 0.35]);
GUARDIANS.forEach((n, k) => {
  const x = 16 + (k % 4) * (256 + 16), y = 16 + Math.floor(k / 4) * (128 + 16);
  blit(n, x, y, [128, 128], [1, 1, 1], 0, 128);
  blit(n, x + 128, y, [128, 128], [1, 1, 1], 128, 128);
});
writePNG(OUT.replace(/(.png)?$/i, "") .replace(/-preview$/, "") + "-guardians.png");

// Guardian Seal barrier: untinted, Hogger orange-brown, Firelord red, and the crumble frame.
if (fs.existsSync(path.join(MEDIA, "seal_barrier.tga"))) {
  W = 2 * 256 + 48; H = 4 * 64 + 5 * 16; C = new Float32Array(W * H * 3);
  blit("wall", 0, 0, [W, H], [0.55, 0.45, 0.35]);
  const rows = [[1, 1, 1], [0.85, 0.55, 0.3], [1.0, 0.35, 0.2], [0.6, 0.75, 1.0]];
  rows.forEach((t, k) => {
    blit("seal_barrier", 16, 16 + k * 80, [256, 64], t);
    blit("seal_crumble", 16 + 256 + 16, 16 + k * 80, [256, 64], t);
  });
  writePNG(OUT.replace(/(.png)?$/i, "").replace(/-preview$/, "") + "-seal.png");
}
