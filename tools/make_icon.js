'use strict';
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const S = 1024;
const buf = Buffer.alloc(S * S * 4);
const set = (x, y, r, g, b) => {
  if (x < 0 || y < 0 || x >= S || y >= S) return;
  const i = (y * S + x) * 4;
  buf[i] = r; buf[i + 1] = g; buf[i + 2] = b; buf[i + 3] = 255;
};
const mix = (a, b, t) => Math.round(a + (b - a) * t);
const smooth = (e0, e1, x) => { const t = Math.max(0, Math.min(1, (x - e0) / (e1 - e0))); return t * t * (3 - 2 * t); };

// 背景：深蓝 → 紫渐变（对角）
for (let y = 0; y < S; y++) {
  for (let x = 0; x < S; x++) {
    const t = (x + y) / (2 * S);
    set(x, y, mix(20, 128, t), mix(86, 62, t), mix(236, 232, t));
  }
}
// 左上高光
for (let y = 0; y < 620; y++) {
  for (let x = 0; x < 620; x++) {
    const dx = x - 170, dy = y - 150, d = Math.sqrt(dx * dx + dy * dy);
    if (d < 460) {
      const k = Math.pow(1 - d / 460, 2) * 0.28;
      const i = (y * S + x) * 4;
      buf[i] = Math.min(255, buf[i] + 255 * k);
      buf[i + 1] = Math.min(255, buf[i + 1] + 255 * k);
      buf[i + 2] = Math.min(255, buf[i + 2] + 255 * k);
    }
  }
}

// 白色 "C"（右侧开口）
const cx = 512, cy = 512, R = 230, r = 128;
const openHalf = 0.60; // 约 34 度
for (let y = cy - R - 6; y <= cy + R + 6; y++) {
  for (let x = cx - R - 6; x <= cx + R + 6; x++) {
    const dx = x - cx, dy = y - cy;
    const d = Math.sqrt(dx * dx + dy * dy);
    if (d <= R + 3 && d >= r - 3) {
      const ang = Math.atan2(dy, dx);
      if (dx > 0 && Math.abs(ang) < openHalf) continue;
      // 抗锯齿
      const a = Math.min(smooth(R + 3, R - 2, d), smooth(r - 3, r + 2, d));
      if (a <= 0) continue;
      const i = (y * S + x) * 4;
      buf[i] = Math.round(buf[i] * (1 - a) + 255 * a);
      buf[i + 1] = Math.round(buf[i + 1] * (1 - a) + 255 * a);
      buf[i + 2] = Math.round(buf[i + 2] * (1 - a) + 255 * a);
    }
  }
}

// "C" 内的金色播放三角
function inTriangle(px, py, x1, y1, x2, y2, x3, y3) {
  const d1 = (px - x2) * (y1 - y2) - (x1 - x2) * (py - y2);
  const d2 = (px - x3) * (y2 - y3) - (x2 - x3) * (py - y3);
  const d3 = (px - x1) * (y3 - y1) - (x3 - x1) * (py - y1);
  const hasNeg = d1 < 0 || d2 < 0 || d3 < 0;
  const hasPos = d1 > 0 || d2 > 0 || d3 > 0;
  return !(hasNeg && hasPos);
}
for (let y = cy - 90; y <= cy + 90; y++) {
  for (let x = cx - 70; x <= cx + 90; x++) {
    if (inTriangle(x, y, cx - 52, cy - 80, cx - 52, cy + 80, cx + 82, cy)) {
      set(x, y, 255, 196, 46);
    }
  }
}

// 白色星光
function spark(px, py, len) {
  for (let y = py - len; y <= py + len; y++) {
    for (let x = px - len; x <= px + len; x++) {
      const dx = Math.abs(x - px), dy = Math.abs(y - py);
      if (dx + dy < len && (dx < len * 0.16 || dy < len * 0.16 || dx + dy < len * 0.45)) {
        const i = (y * S + x) * 4;
        buf[i] = 255; buf[i + 1] = 255; buf[i + 2] = 255;
      }
    }
  }
}
spark(806, 252, 58);
spark(870, 196, 32);
spark(228, 806, 44);

// RGB PNG（无 alpha）
const rgb = Buffer.alloc(S * S * 3);
for (let i = 0, j = 0; i < buf.length; i += 4) { rgb[j++] = buf[i]; rgb[j++] = buf[i + 1]; rgb[j++] = buf[i + 2]; }
function crc32(b) { let c, crc = 0xFFFFFFFF; for (let i = 0; i < b.length; i++) { c = (crc ^ b[i]) & 0xFF; for (let k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1; crc = (crc >>> 8) ^ c; } return (crc ^ 0xFFFFFFFF) >>> 0; }
function chunk(type, data) { const len = Buffer.alloc(4); len.writeUInt32BE(data.length, 0); const td = Buffer.concat([Buffer.from(type, 'ascii'), data]); const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td), 0); return Buffer.concat([len, td, crc]); }
const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(S, 0); ihdr.writeUInt32BE(S, 4); ihdr[8] = 8; ihdr[9] = 2;
const raw = Buffer.alloc((S * 3 + 1) * S);
for (let y = 0; y < S; y++) { raw[y * (S * 3 + 1)] = 0; rgb.copy(raw, y * (S * 3 + 1) + 1, y * S * 3, (y + 1) * S * 3); }
const png = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
const out = path.join(__dirname, '..', 'AnimeRepublic', 'Assets.xcassets', 'AppIcon.appiconset', 'AppIcon-1024.png');
fs.writeFileSync(out, png);
const logoDir = path.join(__dirname, '..', 'AnimeRepublic', 'Assets.xcassets', 'AppLogo.imageset');
fs.mkdirSync(logoDir, { recursive: true });
fs.writeFileSync(path.join(logoDir, 'AppLogo.png'), png);
console.log('wrote', out, png.length, 'bytes | colorType', png[25]);
