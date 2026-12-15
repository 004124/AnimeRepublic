'use strict';
const fs = require('fs');
const zlib = require('zlib');

const W = 1024, H = 1024;
const px = Buffer.alloc(W * H * 4);

function set(x, y, r, g, b, a) {
  if (x < 0 || y < 0 || x >= W || y >= H) return;
  const i = (y * W + x) * 4;
  const na = a / 255;
  const da = px[i + 3] / 255;
  const oa = na + da * (1 - na);
  if (oa <= 0) return;
  px[i] = Math.round((r * na + px[i] * da * (1 - na)) / oa);
  px[i + 1] = Math.round((g * na + px[i + 1] * da * (1 - na)) / oa);
  px[i + 2] = Math.round((b * na + px[i + 2] * da * (1 - na)) / oa);
  px[i + 3] = Math.round(oa * 255);
}

// 背景渐变：深靛蓝 -> 玫红
for (let y = 0; y < H; y++) {
  for (let x = 0; x < W; x++) {
    const t = (x / W) * 0.45 + (y / H) * 0.55;
    const r = Math.round(35 + 175 * t);
    const g = Math.round(24 + 32 * t);
    const b = Math.round(95 + 35 * t);
    px[(y * W + x) * 4] = r;
    px[(y * W + x) * 4 + 1] = g;
    px[(y * W + x) * 4 + 2] = b;
    px[(y * W + x) * 4 + 3] = 255;
  }
}

// 柔和光晕
const cx = 700, cy = 260;
for (let y = 0; y < H; y++) {
  for (let x = 0; x < W; x++) {
    const d = Math.hypot(x - cx, y - cy);
    if (d < 520) {
      const a = Math.pow(1 - d / 520, 2) * 90;
      set(x, y, 255, 120, 160, a);
    }
  }
}

// 中央半透明玻璃卡片
function roundRect(x0, y0, x1, y1, rad) {
  for (let y = y0; y < y1; y++) {
    for (let x = x0; x < x1; x++) {
      const dx = Math.max(x0 + rad - x, 0, x - (x1 - rad - 1));
      const dy = Math.max(y0 + rad - y, 0, y - (y1 - rad - 1));
      if (Math.hypot(dx, dy) <= rad) {
        set(x, y, 255, 255, 255, 38);
      }
    }
  }
}
roundRect(212, 232, 812, 792, 96);

// 白色播放圆 + 三角形
const ccx = 512, ccy = 512, R = 170;
for (let y = 300; y < 760; y++) {
  for (let x = 300; x < 760; x++) {
    const d = Math.hypot(x - ccx, y - ccy);
    if (d <= R) {
      // 抗锯齿边缘
      const a = Math.min(1, R - d + 0.5);
      if (a > 0) set(x, y, 255, 255, 255, Math.round(a * 235));
    }
  }
}
// 播放三角形（中心稍微右偏）
const tri = [[452, 418], [452, 606], [622, 512]];
function inTri(x, y) {
  const [a, b, c] = tri;
  const s1 = (b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0]);
  const s2 = (c[0] - b[0]) * (y - b[1]) - (c[1] - b[1]) * (x - b[0]);
  const s3 = (a[0] - c[0]) * (y - c[1]) - (a[1] - c[1]) * (x - c[0]);
  return (s1 >= 0 && s2 >= 0 && s3 >= 0) || (s1 <= 0 && s2 <= 0 && s3 <= 0);
}
for (let y = 400; y < 630; y++) {
  for (let x = 430; x < 650; x++) {
    if (inTri(x, y)) set(x, y, 236, 72, 110, 255);
  }
}

// 四角小星星
function star(sx, sy, r, r2) {
  for (let y = sy - r; y <= sy + r; y++) {
    for (let x = sx - r; x <= sx + r; x++) {
      const a1 = Math.abs(x - sx) + Math.abs(y - sy);
      if (a1 <= r2) set(x, y, 255, 240, 200, 220);
      const a2 = Math.hypot(x - sx, y - sy);
      if (a2 <= r * 0.28) set(x, y, 255, 240, 200, 220);
    }
  }
}
star(190, 180, 48, 12);
star(845, 840, 40, 10);
star(848, 170, 30, 8);
star(170, 850, 28, 7);

function crc32(buf) {
  let c, crc = 0xffffffff;
  for (let n = 0; n < buf.length; n++) {
    c = (crc ^ buf[n]) & 0xff;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    crc = c ^ (crc >>> 8);
  }
  return (crc ^ 0xffffffff) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const td = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(td), 0);
  return Buffer.concat([len, td, crc]);
}
const raw = Buffer.alloc(H * (W * 4 + 1));
for (let y = 0; y < H; y++) {
  raw[y * (W * 4 + 1)] = 0;
  px.copy(raw, y * (W * 4 + 1) + 1, y * W * 4, (y + 1) * W * 4);
}
const ihdr = Buffer.alloc(13);
ihdr.writeUInt32BE(W, 0);
ihdr.writeUInt32BE(H, 4);
ihdr[8] = 8; ihdr[9] = 6; ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;
const png = Buffer.concat([
  Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
  chunk('IHDR', ihdr),
  chunk('IDAT', zlib.deflateSync(raw, { level: 9 })),
  chunk('IEND', Buffer.alloc(0)),
]);
const out = 'AnimeRepublic/Assets.xcassets/AppIcon.appiconset/icon1024.png';
fs.writeFileSync(out, png);
console.log('wrote', out, png.length, 'bytes');
