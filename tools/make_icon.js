'use strict';
// 生成 Greasy TV 图标：从 GreasyTVLogo.png 提取蓝色标志形状 -> 白色标志 + 深蓝渐变背景
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

function readPNG(file) {
  const b = fs.readFileSync(file);
  const w = b.readUInt32BE(16), h = b.readUInt32BE(20);
  const bit = b[24], ct = b[25];
  let i = 8, idat = [];
  while (i < b.length) {
    const len = b.readUInt32BE(i);
    const type = b.slice(i + 4, i + 8).toString('ascii');
    if (type === 'IDAT') idat.push(b.slice(i + 8, i + 8 + len));
    i += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const channels = ct === 6 ? 4 : ct === 2 ? 3 : ct === 0 ? 1 : 4;
  const stride = w * channels;
  const out = Buffer.alloc(w * h * channels);
  let p = 0;
  for (let y = 0; y < h; y++) {
    const ft = raw[p++];
    for (let x = 0; x < stride; x++) {
      const v = raw[p++];
      const a = x >= channels ? out[y * stride + x - channels] : 0;
      const bb = y > 0 ? out[(y - 1) * stride + x] : 0;
      const c = (x >= channels && y > 0) ? out[(y - 1) * stride + x - channels] : 0;
      let r;
      if (ft === 0) r = v;
      else if (ft === 1) r = (v + a) & 255;
      else if (ft === 2) r = (v + bb) & 255;
      else if (ft === 3) r = (v + ((a + bb) >> 1)) & 255;
      else {
        const pp = a + bb - c;
        const pa = Math.abs(pp - a), pb = Math.abs(pp - bb), pc = Math.abs(pp - c);
        r = (v + (pa <= pb && pa <= pc ? a : pb <= pc ? bb : c)) & 255;
      }
      out[y * stride + x] = r;
    }
  }
  return { w, h, channels, data: out };
}

const S = 1024;
const src = readPNG(path.join(__dirname, '..', 'AnimeRepublic', 'Assets.xcassets', 'GreasyTVLogo.imageset', 'GreasyTVLogo.png'));
const sw = src.w, sh = src.h, sc = src.channels, sd = src.data;

// 提取蓝色图形区域（排除白色文字）
let minX = sw, minY = sh, maxX = 0, maxY = 0;
const mask = new Uint8Array(sw * sh);
for (let y = 0; y < sh; y++) {
  for (let x = 0; x < sw; x++) {
    const i = (y * sw + x) * sc;
    const r = sd[i], g = sd[i + 1], b = sd[i + 2], a = sc === 4 ? sd[i + 3] : 255;
    if (a > 20 && b > r + 25 && b > 120) {
      mask[y * sw + x] = a;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
  }
}
const mw = maxX - minX + 1, mh = maxY - minY + 1;

// 背景：Greasy 深蓝 → 品牌蓝渐变 + 左上柔光
const buf = Buffer.alloc(S * S * 3);
const mix = (a, b, t) => Math.round(a + (b - a) * t);
const smooth = (e0, e1, x) => { const t = Math.max(0, Math.min(1, (x - e0) / (e1 - e0))); return t * t * (3 - 2 * t); };
for (let y = 0; y < S; y++) {
  for (let x = 0; x < S; x++) {
    const t = (x * 0.45 + y * 0.55) / S;
    let r = mix(5, 9, t), g = mix(14, 94, t), b = mix(38, 235, t);
    const dx = x - 230, dy = y - 190, d = Math.sqrt(dx * dx + dy * dy);
    if (d < 520) {
      const k = Math.pow(1 - d / 520, 2) * 0.25;
      r = Math.min(255, r + 255 * k * 0.25);
      g = Math.min(255, g + 255 * k * 0.65);
      b = Math.min(255, b + 255 * k);
    }
    const i = (y * S + x) * 3;
    buf[i] = r; buf[i + 1] = g; buf[i + 2] = b;
  }
}

// 白色 Greasy 标志（保持原比例，约 580px 高）
const targetH = 600;
const scale = targetH / mh;
const targetW = Math.round(mw * scale);
const ox = Math.round((S - targetW) / 2) - 6;
const oy = Math.round((S - targetH) / 2) - 18;

function sampleMask(sx, sy) {
  const ix = Math.floor(sx), iy = Math.floor(sy);
  if (ix < 0 || iy < 0 || ix >= mw - 1 || iy >= mh - 1) return 0;
  const fx = sx - ix, fy = sy - iy;
  const x0 = minX + ix, y0 = minY + iy;
  const m00 = mask[y0 * sw + x0], m10 = mask[y0 * sw + x0 + 1];
  const m01 = mask[(y0 + 1) * sw + x0], m11 = mask[(y0 + 1) * sw + x0 + 1];
  return (m00 * (1 - fx) + m10 * fx) * (1 - fy) + (m01 * (1 - fx) + m11 * fx) * fy;
}

for (let y = 0; y < targetH; y++) {
  for (let x = 0; x < targetW; x++) {
    const sx = (x / targetW) * mw;
    const sy = (y / targetH) * mh;
    const alpha = sampleMask(sx, sy) / 255;
    if (alpha <= 0.005) continue;
    const dx = ox + x, dy = oy + y;
    if (dx < 0 || dy < 0 || dx >= S || dy >= S) continue;
    const i = (dy * S + dx) * 3;
    // 轻微阴影
    const shadow = 0.16 * alpha;
    let r = buf[i] * (1 - shadow), g = buf[i + 1] * (1 - shadow), b = buf[i + 2] * (1 - shadow);
    // 白色偏冷的高光
    const a = alpha;
    r = r * (1 - a) + 250 * a;
    g = g * (1 - a) + 253 * a;
    b = b * (1 - a) + 255 * a;
    buf[i] = Math.round(r); buf[i + 1] = Math.round(g); buf[i + 2] = Math.round(b);
  }
}

// 编码 RGB PNG
function crc32(b) {
  let crc = 0xFFFFFFFF;
  for (let i = 0; i < b.length; i++) {
    let c = (crc ^ b[i]) & 0xFF;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
    crc = (crc >>> 8) ^ c;
  }
  return (crc ^ 0xFFFFFFFF) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length, 0);
  const td = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td), 0);
  return Buffer.concat([len, td, crc]);
}
const ihdr = Buffer.alloc(13);
ihdr.writeUInt32BE(S, 0); ihdr.writeUInt32BE(S, 4); ihdr[8] = 8; ihdr[9] = 2;
const raw = Buffer.alloc((S * 3 + 1) * S);
for (let y = 0; y < S; y++) {
  raw[y * (S * 3 + 1)] = 0;
  buf.copy(raw, y * (S * 3 + 1) + 1, y * S * 3, (y + 1) * S * 3);
}
const png = Buffer.concat([
  Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
  chunk('IHDR', ihdr),
  chunk('IDAT', zlib.deflateSync(raw, { level: 9 })),
  chunk('IEND', Buffer.alloc(0))
]);
const iconOut = path.join(__dirname, '..', 'AnimeRepublic', 'Assets.xcassets', 'AppIcon.appiconset', 'AppIcon-1024.png');
const logoOut = path.join(__dirname, '..', 'AnimeRepublic', 'Assets.xcassets', 'AppLogo.imageset', 'AppLogo.png');
fs.writeFileSync(iconOut, png);
fs.writeFileSync(logoOut, png);
console.log('wrote', iconOut, png.length, 'bytes (mark', mw + 'x' + mh + ')');
