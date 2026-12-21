// Draws the menu-bar icons into assets/: the Shield's outline (from the app icon's path) at 18 and
// 36 px. trayTemplate (black, macOS tints it) while the score is unknown; teal with a check when
// good, amber when fair, amber with "!" when it needs attention. Run: node scripts/make-icons.js
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const zlib = require('node:zlib');

function png(size, rgba) {
  const crcTable = Array.from({ length: 256 }, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
  const crc = b => { let c = 0xffffffff; for (const x of b) c = crcTable[(c ^ x) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
  const chunk = (type, body) => { const len = Buffer.alloc(4); len.writeUInt32BE(body.length); const tb = Buffer.concat([Buffer.from(type), body]);
    const c = Buffer.alloc(4); c.writeUInt32BE(crc(tb)); return Buffer.concat([len, tb, c]); };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(size, 0); ihdr.writeUInt32BE(size, 4); ihdr[8] = 8; ihdr[9] = 6;
  const raw = Buffer.alloc(size * (size * 4 + 1));
  for (let y = 0; y < size; y++) rgba.copy(raw, y * (size * 4 + 1) + 1, y * size * 4, (y + 1) * size * 4);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]);
}
// The shield of org.novrin.shield.svg (512 box), flattened to a polygon.
const cubic = (p0, p1, p2, p3, n = 24) => Array.from({ length: n }, (_, i) => { const t = (i + 1) / n, u = 1 - t;
  return [0, 1].map(k => u * u * u * p0[k] + 3 * u * u * t * p1[k] + 3 * u * t * t * p2[k] + t * t * t * p3[k]); });
const SHIELD = [[256, 88], ...cubic([256, 88], [300, 112], [348, 124], [400, 126]), [400, 240],
  ...cubic([400, 240], [400, 340], [340, 404], [256, 432]), ...cubic([256, 432], [172, 404], [112, 340], [112, 240]), [112, 126],
  ...cubic([112, 126], [164, 124], [212, 112], [256, 88])];
const insidePoly = (x, y, poly) => { let c = false; for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
  const [xi, yi] = poly[i], [xj, yj] = poly[j]; if ((yi > y) !== (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) c = !c; } return c; };
const segDist = (x, y, [ax, ay], [bx, by]) => { const dx = bx - ax, dy = by - ay; const t = Math.max(0, Math.min(1, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)));
  return Math.hypot(x - ax - t * dx, y - ay - t * dy); };
const MARKS = {
  check: (x, y) => segDist(x, y, [184, 262], [236, 312]) < 24 || segDist(x, y, [236, 312], [332, 206]) < 24,
  bang: (x, y) => segDist(x, y, [256, 170], [256, 280]) < 24 || Math.hypot(x - 256, y - 345) < 26,
  none: () => false,
};
function draw(size, [r, g, b], mark) {
  const out = Buffer.alloc(size * size * 4), S = 4, pad = 512 * 0.06, scale = (512 - 2 * pad) / 344;
  for (let py = 0; py < size; py++) for (let px = 0; px < size; px++) {
    let hit = 0;
    for (let sy = 0; sy < S; sy++) for (let sx = 0; sx < S; sx++) {
      const x = 256 + (((px + (sx + 0.5) / S) / size) * 512 - 256) / scale;
      const y = 260 + (((py + (sy + 0.5) / S) / size) * 512 - 256) / scale;
      if (insidePoly(x, y, SHIELD) && !MARKS[mark](x, y)) hit++;
    }
    out.set([r, g, b, Math.round(255 * hit / (S * S))], (py * size + px) * 4);
  }
  return out;
}
const dir = path.join(__dirname, '..', 'assets');
fs.mkdirSync(dir, { recursive: true });
for (const [name, color, mark] of [['trayTemplate', [0, 0, 0], 'none'], ['tray-good', [45, 212, 191], 'check'],
  ['tray-fair', [251, 191, 36], 'none'], ['tray-attention', [251, 191, 36], 'bang']]) {
  for (const [suffix, size] of [['', 18], ['@2x', 36]]) fs.writeFileSync(path.join(dir, `${name}${suffix}.png`), png(size, draw(size, color, mark)));
}
