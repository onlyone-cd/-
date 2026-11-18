// 从等距地块里裁出「表面纹理」，再拼成 2×2 镜像块。
// 镜像块的四条外边界天然连续，平铺时不会出现接缝，也不需要做羽化融合。
import fs from 'node:fs';
import path from 'node:path';
import { decodePng } from './artlib/pngdec.mjs';
import { encodePng } from './artlib/png.js';

function crop(src, cx, cy, cw, ch) {
  const { width, height, rgba } = decodePng(src);
  const out = Buffer.alloc(cw * ch * 4);
  for (let y = 0; y < ch; y++) {
    for (let x = 0; x < cw; x++) {
      const sx = cx + x, sy = cy + y;
      const si = (sy * width + sx) * 4;
      const di = (y * cw + x) * 4;
      if (sx < 0 || sy < 0 || sx >= width || sy >= height) {
        out[di] = out[di + 1] = out[di + 2] = 0; out[di + 3] = 255;
      } else {
        out[di] = rgba[si]; out[di + 1] = rgba[si + 1];
        out[di + 2] = rgba[si + 2]; out[di + 3] = 255;   // 地面必须实心
      }
    }
  }
  return { w: cw, h: ch, d: out };
}

// 轻微降低局部对比度，让平铺时重复感弱一些；同时保留高频颗粒
function soften(img, amount = 0.16) {
  const { w, h, d } = img;
  // 用 5×5 均值做低频，再往回推
  const low = new Float32Array(w * h * 3);
  const R = 2;
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      let r = 0, g = 0, b = 0, n = 0;
      for (let dy = -R; dy <= R; dy++) {
        for (let dx = -R; dx <= R; dx++) {
          const sx = Math.min(w - 1, Math.max(0, x + dx));
          const sy = Math.min(h - 1, Math.max(0, y + dy));
          const i = (sy * w + sx) * 4;
          r += d[i]; g += d[i + 1]; b += d[i + 2]; n++;
        }
      }
      const i = (y * w + x) * 3;
      low[i] = r / n; low[i + 1] = g / n; low[i + 2] = b / n;
    }
  }
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const i = (y * w + x) * 4;
      const li = (y * w + x) * 3;
      for (let c = 0; c < 3; c++) {
        const hi = d[i + c] - low[li + c];        // 高频细节
        d[i + c] = Math.max(0, Math.min(255, Math.round(low[li + c] + hi * (1 - amount * 0.35))));
      }
    }
  }
  return img;
}

function mirror2x2(img) {
  const { w, h, d } = img;
  const W = w * 2, H = h * 2;
  const out = Buffer.alloc(W * H * 4);
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      const fx = x < w ? x : (W - 1 - x);
      const fy = y < h ? y : (H - 1 - y);
      const si = (fy * w + fx) * 4;
      const di = (y * W + x) * 4;
      out[di] = d[si]; out[di + 1] = d[si + 1];
      out[di + 2] = d[si + 2]; out[di + 3] = 255;
    }
  }
  return { w: W, h: H, d: out };
}

// 自动定位菱形主面中心：取 alpha 区域里「最宽的一行」的中点。
// 地块底部有厚度侧面，直接用图片中心会切到阴影，必须靠这条线定位。
function diamondCenter(src) {
  const { width, height, rgba } = decodePng(src);
  let bestW = 0, by = 0, bl = 0, br = 0;
  for (let y = 0; y < height; y++) {
    let l = -1, r = -1;
    for (let x = 0; x < width; x++) {
      if (rgba[(y * width + x) * 4 + 3] > 12) { if (l < 0) l = x; r = x; }
    }
    if (l >= 0 && r - l + 1 > bestW) { bestW = r - l + 1; by = y; bl = l; br = r; }
  }
  return { cx: Math.round((bl + br) / 2), cy: by, w: bestW };
}

const jobs = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const outDir = process.argv[3];
fs.mkdirSync(outDir, { recursive: true });

for (const j of jobs) {
  if (j.auto) {
    const d = diamondCenter(j.src);
    j.x = d.cx - Math.round(j.w / 2);
    j.y = d.cy - Math.round(j.h / 2);
    console.log(`  auto ${d.cx},${d.cy} 菱形宽${d.w} -> 裁 ${j.x},${j.y}`);
  }
  const img = crop(j.src, j.x, j.y, j.w, j.h);
  soften(img, j.soften ?? 0.16);
  const m = mirror2x2(img);
  const dst = path.join(outDir, j.name + '.png');
  fs.writeFileSync(dst, encodePng(m.d, m.w, m.h));
  console.log(`${j.name}  ${j.w}x${j.h} -> 镜像 ${m.w}x${m.h}  ${(fs.statSync(dst).size / 1024).toFixed(0)}KB`);
}
