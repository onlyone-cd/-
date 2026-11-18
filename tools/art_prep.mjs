#!/usr/bin/env node
/**
 * 出图后处理：AI 出的绿幕/白底图 → 干净透明 PNG（裁到内容包围盒，去掉碎块与水印）。
 *
 * 两条抠像路径，按画布四边的颜色自动选：
 *
 *  · **绿幕（首选）**：判据是「绿色优势值」g - max(r,b)，**逐像素全局判定**，
 *    不需要连通性——所以剑与腿之间那种被主体围住的底色也能一次清掉，
 *    而这正是白底路径的死穴（洪水填充从四边进不去）。淡青色的剑刃、米白的靴子
 *    离绿色很远，绝不会误删。出图时务必要求纯绿背景。
 *
 *  · **浅色底（兜底）**：用 artlib/chroma.js 的空间分割（来自
 *    dsh-game-material-master，MIT）——从四边按颜色连续性洪水填充，
 *    能吃掉渐变底。但封闭区域要另做补刀，且浅色主体有被误删的风险。
 *
 * 另外两件必须做的事：
 *  ① **去水印/碎块**：只保留最大连通块（+ 与它面积相当的大块），
 *     角落的「AI生成」水印和抗锯齿散点会一并消失；
 *  ② **裁剪**：AI 多是 1024×1536 的整幅图，人物只占中间，不裁的话按高度缩放
 *     会让人物凭空小一半、脚还悬空。
 *
 * 用法：
 *   node tools/art_prep.mjs in.png out.png
 *   node tools/art_prep.mjs in.png out.png --keep=2      # 最多保留 2 个块（多角色图）
 *   node tools/art_prep.mjs in.png out.png --no-trim
 */
import { writeFileSync } from "node:fs";
import { basename } from "node:path";
import { decodePng, borderColor, toHex } from "./artlib/pngdec.mjs";
import { segmentBackgroundDetailed } from "./artlib/chroma.js";
import { encodePng } from "./artlib/png.js";

function arg(name, fallback) {
  const hit = process.argv.find((a) => a.startsWith(`--${name}=`));
  return hit == null ? fallback : hit.slice(name.length + 3);
}
const flag = (name) => process.argv.includes(`--${name}`);

const files = process.argv.slice(2).filter((a) => !a.startsWith("--"));
if (files.length < 1) {
  console.error("用法: node tools/art_prep.mjs <输入.png> [输出.png] [--keep=1] [--no-trim]");
  process.exit(2);
}
const src = files[0];
const dst = files[1] ?? src.replace(/\.png$/i, ".transparent.png");
const keepMax = Number(arg("keep", "1"));

const img = decodePng(src);
const { width: W, height: H } = img;
const rgba = Buffer.from(img.rgba);
const total = W * H;
const at = (i) => i * 4;

// ── 判定底色类型 ─────────────────────────────────────────────
const bg = borderColor(img.rgba, W, H);
const isGreen = bg[1] - Math.max(bg[0], bg[2]) > 60;

let report;
if (isGreen) {
  const cut = Number(arg("cut", "42"));
  const soft = Number(arg("soft", "8"));
  let cleared = 0;
  let softened = 0;
  for (let i = 0; i < total; i++) {
    const o = at(i);
    const r = rgba[o];
    const g = rgba[o + 1];
    const b = rgba[o + 2];
    const gd = g - Math.max(r, b);
    if (gd >= cut) {
      rgba[o + 3] = 0;
      cleared++;
    } else if (gd > soft) {
      // 边缘：alpha 随绿优势线性衰减，同时去掉绿色溢出，
      // 否则细墨线外会挂一圈绿边，缩图后变成脏边
      const a = (cut - gd) / (cut - soft);
      rgba[o + 3] = Math.round(a * 255);
      const cap = Math.max(r, b);
      rgba[o + 1] = Math.round(Math.max(cap, g - gd * 0.85));
      softened++;
    }
  }
  report = `绿幕抠像 底色 ${toHex(bg)}  清除 ${((cleared / total) * 100).toFixed(1)}%  软边 ${softened}px`;
} else {
  const globalTol = Number(arg("tol", "90"));
  const forced = arg("local", null);
  let local = forced == null ? 12 : Number(forced);
  let mask = null;
  let fraction = 0;
  for (const cand of forced == null ? [12, 16, 20, 24, 32, 40, 48, 56, 64] : [local]) {
    const probe = segmentBackgroundDetailed(img.rgba, W, H, globalTol, cand);
    let c = 0;
    for (let i = 0; i < total; i++) c += probe.mask[i];
    const f = c / total;
    local = cand;
    if (mask == null || f > fraction) {
      mask = probe.mask;
      fraction = f;
    }
    if (f > 0.12 && f < 0.985) break;
  }
  let cleared = 0;
  for (let i = 0; i < total; i++) {
    if (mask[i] === 1) {
      rgba[at(i) + 3] = 0;
      cleared++;
    }
  }
  // 收边
  const dist = (i) => {
    const o = at(i);
    const dr = rgba[o] - bg[0];
    const dg = rgba[o + 1] - bg[1];
    const db = rgba[o + 2] - bg[2];
    return Math.sqrt(dr * dr + dg * dg + db * db);
  };
  let softened = 0;
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      const i = y * W + x;
      if (rgba[at(i) + 3] === 0) continue;
      const near =
        (x > 0 && rgba[at(i - 1) + 3] === 0) ||
        (x < W - 1 && rgba[at(i + 1) + 3] === 0) ||
        (y > 0 && rgba[at(i - W) + 3] === 0) ||
        (y < H - 1 && rgba[at(i + W) + 3] === 0);
      if (!near) continue;
      const a = Math.max(0, Math.min(1, (dist(i) - 10) / 26));
      rgba[at(i) + 3] = Math.round(a * 255);
      softened++;
    }
  }
  report =
    `浅色底抠像 底色 ${toHex(bg)} 局部容差 ${local} 清除 ${((cleared / total) * 100).toFixed(1)}% 收边 ${softened}px`;
}

// ── 连通块过滤：只留主体，水印与散点一并消失 ────────────────
const seen = new Uint8Array(total);
const comps = [];
for (let i = 0; i < total; i++) {
  if (seen[i] || rgba[at(i) + 3] <= 8) continue;
  const stack = [i];
  seen[i] = 1;
  let size = 0;
  while (stack.length) {
    const c = stack.pop();
    size++;
    const x = c % W;
    const y = (c - x) / W;
    if (x > 0) {
      const n = c - 1;
      if (!seen[n] && rgba[at(n) + 3] > 8) { seen[n] = 1; stack.push(n); }
    }
    if (x < W - 1) {
      const n = c + 1;
      if (!seen[n] && rgba[at(n) + 3] > 8) { seen[n] = 1; stack.push(n); }
    }
    if (y > 0) {
      const n = c - W;
      if (!seen[n] && rgba[at(n) + 3] > 8) { seen[n] = 1; stack.push(n); }
    }
    if (y < H - 1) {
      const n = c + W;
      if (!seen[n] && rgba[at(n) + 3] > 8) { seen[n] = 1; stack.push(n); }
    }
  }
  comps.push({ seed: i, size });
}
comps.sort((a, b) => b.size - a.size);
const keepSet = new Set(comps.slice(0, Math.max(1, keepMax)).map((c) => c.seed));
let droppedPx = 0;
let droppedCount = 0;
if (comps.length > keepMax) {
  // 重新走一遍标记，把不保留的块清掉（这里只需要知道种子归属，
  // 简化做法：再跑一次连通标记，种子不在 keepSet 里就整块清）
  const mark = new Int32Array(total).fill(-1);
  for (let i = 0; i < total; i++) {
    if (mark[i] !== -1 || rgba[at(i) + 3] <= 8) continue;
    const stack = [i];
    mark[i] = i;
    const cells = [];
    while (stack.length) {
      const c = stack.pop();
      cells.push(c);
      const x = c % W;
      const y = (c - x) / W;
      for (const n of [x > 0 ? c - 1 : -1, x < W - 1 ? c + 1 : -1, y > 0 ? c - W : -1, y < H - 1 ? c + W : -1]) {
        if (n < 0 || mark[n] !== -1 || rgba[at(n) + 3] <= 8) continue;
        mark[n] = i;
        stack.push(n);
      }
    }
    if (!keepSet.has(i)) {
      for (const c of cells) rgba[at(c) + 3] = 0;
      droppedPx += cells.length;
      droppedCount++;
    }
  }
}

// ── 裁到内容包围盒 ──────────────────────────────────────────
let outW = W;
let outH = H;
let out = rgba;
if (!flag("no-trim")) {
  let x0 = W;
  let y0 = H;
  let x1 = -1;
  let y1 = -1;
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      if (rgba[at(y * W + x) + 3] > 8) {
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
      }
    }
  }
  if (x1 > x0 && y1 > y0) {
    const w = x1 - x0 + 1;
    const h = y1 - y0 + 1;
    const cropped = Buffer.alloc(w * h * 4);
    for (let y = 0; y < h; y++) {
      rgba.copy(cropped, y * w * 4, ((y + y0) * W + x0) * 4, ((y + y0) * W + x0 + w) * 4);
    }
    out = cropped;
    outW = w;
    outH = h;
    console.log(`裁剪 ${W}x${H} → ${w}x${h}`);
  }
}

writeFileSync(dst, encodePng(out, outW, outH));
console.log(`${basename(src)} → ${dst}`);
console.log(`  ${report}`);
console.log(`  连通块 ${comps.length} 个，丢弃 ${droppedCount} 个（${droppedPx}px）`);
console.log(`  输出 ${outW}x${outH} RGBA`);
