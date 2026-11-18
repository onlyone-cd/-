// 从截图里裁一块并整数倍放大，用来看细节
// 用法：node tools/crop.mjs <src.png> <dst.png> <x> <y> <w> <h> [zoom=2]
import fs from 'node:fs';
import { decodePng } from './artlib/pngdec.mjs';
import { encodePng } from './artlib/png.js';

const [src, dst, xs, ys, ws, hs, zs] = process.argv.slice(2);
if (!src || !dst) {
  console.error('用法: node tools/crop.mjs <src.png> <dst.png> <x> <y> <w> <h> [zoom]');
  process.exit(1);
}
const x = +xs, y = +ys, w = +ws, h = +hs, z = Math.max(1, +(zs || 2));

const { width, height, rgba: data } = decodePng(src);
const out = Buffer.alloc(w * z * h * z * 4);

for (let oy = 0; oy < h * z; oy++) {
  const sy = y + Math.floor(oy / z);
  for (let ox = 0; ox < w * z; ox++) {
    const sx = x + Math.floor(ox / z);
    const si = (sy * width + sx) * 4;
    const di = (oy * (w * z) + ox) * 4;
    if (sx < 0 || sy < 0 || sx >= width || sy >= height) {
      out[di] = out[di + 1] = out[di + 2] = 0; out[di + 3] = 255;
      continue;
    }
    out[di] = data[si]; out[di + 1] = data[si + 1];
    out[di + 2] = data[si + 2]; out[di + 3] = 255;
  }
}
fs.writeFileSync(dst, encodePng(out, w * z, h * z));
console.log(`CROP ${w}x${h} @${x},${y} -> ${w * z}x${h * z}  ${dst}`);
