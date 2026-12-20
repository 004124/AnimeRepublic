'use strict';
// 生成 #0AFC83 透明 Logo 图形（从 GreasyTVLogo.png 提取标志形状）
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

function readPNG(file) {
  const b = fs.readFileSync(file);
  const w = b.readUInt32BE(16), h = b.readUInt32BE(20);
  let i = 8, idat = [];
  while (i < b.length) {
    const len = b.readUInt32BE(i);
    const type = b.slice(i + 4, i + 8).toString('ascii');
    if (type === 'IDAT') idat.push(b.slice(i + 8, i + 8 + len));
    i += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const bpp = 4, stride = w * bpp;
  const out = Buffer.alloc(w * h * bpp);
  let p = 0;
  for (let y = 0; y < h; y++) {
    const ft = raw[p++];
    for (let x = 0; x < stride; x++) {
      const v = raw[p++];
      const a = x >= bpp ? out[y * stride + x - bpp] : 0;
      const bb = y > 0 ? out[(y - 1) * stride + x] : 0;
      const c = (x >= bpp && y > 0) ? out[(y - 1) * stride + x - bpp] : 0;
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
  return { w, h, data: out };
}

const src = readPNG(path.join(__dirname, '..', 'AnimeRepublic', 'Assets.xcassets', 'GreasyTVLogo.imageset', 'GreasyTVLogo.png'));
const { w, h, data } = src;
let minX = w, minY = h, maxX = 0, maxY = 0;
const mask = new Uint8Array(w * h);
for (let y = 0; y < h; y++) {
  for (let x = 0; x < w; x++) {
    const i = (y * w + x) * 4;
    const r = data[i], g = data[i + 1], b = data[i + 2], a = data[i + 3];
    if (a > 20 && b > r + 25 && b > 120) {
      mask[y * w + x] = a;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
  }
}
const mw = maxX - minX + 1, mh = maxY - minY + 1;
const S = 512;
const scale = Math.min(S / mw, S / mh) * 0.94;
const tw = Math.round(mw * scale), th = Math.round(mh * scale);
const ox = Math.round((S - tw) / 2), oy = Math.round((S - th) / 2);
const out = Buffer.alloc(S * S * 4);

function sample(sx, sy) {
  const ix = Math.floor(sx), iy = Math.floor(sy);
  if (ix < 0 || iy < 0 || ix >= mw - 1 || iy >= mh - 1) return 0;
  const fx = sx - ix, fy = sy - iy;
  const x0 = minX + ix, y0 = minY + iy;
  const m00 = mask[y0 * w + x0], m10 = mask[y0 * w + x0 + 1];
  const m01 = mask[(y0 + 1) * w + x0], m11 = mask[(y0 + 1) * w + x0 + 1];
  return (m00 * (1 - fx) + m10 * fx) * (1 - fy) + (m01 * (1 - fx) + m11 * fx) * fy;
}
for (let y = 0; y < th; y++) {
  for (let x = 0; x < tw; x++) {
    const a = sample((x / tw) * mw, (y / th) * mh);
    if (a <= 1) continue;
    const dx = ox + x, dy = oy + y;
    const i = (dy * S + dx) * 4;
    out[i] = 255; out[i + 1] = 255; out[i + 2] = 255; out[i + 3] = Math.round(a);
  }
}
function crc32(b) {
  let crc = 0xFFFFFFFF;
  for (let i = 0; i < b.length; i++) {
    let c = (crc ^ b[i]) & 0xFF;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
    crc = (crc >>> 8) ^ c;
  }
  return (crc ^ 0xFFFFFFFF) >>> 0;
}
function chunk(type, d) {
  const len = Buffer.alloc(4); len.writeUInt32BE(d.length, 0);
  const td = Buffer.concat([Buffer.from(type, 'ascii'), d]);
  const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td), 0);
  return Buffer.concat([len, td, crc]);
}
const ihdr = Buffer.alloc(13);
ihdr.writeUInt32BE(S, 0); ihdr.writeUInt32BE(S, 4); ihdr[8] = 8; ihdr[9] = 6;
const raw = Buffer.alloc((S * 4 + 1) * S);
for (let y = 0; y < S; y++) {
  raw[y * (S * 4 + 1)] = 0;
  out.copy(raw, y * (S * 4 + 1) + 1, y * S * 4, (y + 1) * S * 4);
}
const png = Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
const dest = path.join(__dirname, '..', 'AnimeRepublic', 'Resources', 'logo.png');
fs.writeFileSync(dest, png);
console.log('wrote', dest, png.length);
