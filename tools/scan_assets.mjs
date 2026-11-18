#!/usr/bin/env node
// 素材盘点：给你一堆图，先说清"这是什么、有多大、能不能直接用"
//
//   node tools/scan_assets.mjs <目录> [--dup] [--top=15]
//
// 输出：文件数/体积、扩展名分布、图片尺寸直方图（判断能不能按固定帧宽切）、
//      九宫格/UI 常见尺寸提示、按体积排名、重复文件（--dup，按内容哈希）

import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

const dir = process.argv[2];
if (!dir || !fs.existsSync(dir)) {
  console.error('用法: node tools/scan_assets.mjs <目录> [--dup] [--top=15]');
  process.exit(1);
}
const wantDup = process.argv.includes('--dup');
const topN = Number((process.argv.find(a => a.startsWith('--top=')) || '--top=15').slice(6));

const EXT_IMG = new Set(['.png', '.jpg', '.jpeg', '.webp', '.bmp', '.gif', '.tga']);
let files = 0, dirs = 0, bytes = 0;
const byExt = {};
const imgSizes = {};
const big = [];
const pngInfo = [];

function walk(d) {
  for (const e of fs.readdirSync(d, { withFileTypes: true })) {
    const p = path.join(d, e.name);
    if (e.isDirectory()) { dirs++; walk(p); continue; }
    files++;
    const st = fs.statSync(p);
    bytes += st.size;
    const ext = path.extname(e.name).toLowerCase();
    byExt[ext] = (byExt[ext] || 0) + 1;
    if (EXT_IMG.has(ext)) {
      big.push({ p, size: st.size });
      if (ext === '.png') {
        try {
          const fd = fs.openSync(p, 'r');
          const buf = Buffer.alloc(33);
          fs.readSync(fd, buf, 0, 33, 0);
          fs.closeSync(fd);
          if (buf[0] === 0x89 && buf[1] === 0x50) {
            const w = buf.readUInt32BE(16), h = buf.readUInt32BE(20);
            const ct = buf[25];
            const key = `${w}x${h}`;
            imgSizes[key] = (imgSizes[key] || 0) + 1;
            pngInfo.push({ p, w, h, ct, size: st.size });
          }
        } catch { /* 读不了就跳过 */ }
      }
    }
  }
}

console.log(`扫描：${path.resolve(dir)}\n`);
walk(dir);

const mb = n => (n / 1048576).toFixed(1);
console.log(`文件 ${files}  目录 ${dirs}  合计 ${mb(bytes)} MB`);
console.log('\n扩展名分布：');
for (const [k, v] of Object.entries(byExt).sort((a, b) => b[1] - a[1]).slice(0, 12)) {
  console.log(`  ${(k || '(无)').padEnd(8)} ${String(v).padStart(6)}`);
}

if (pngInfo.length) {
  const total = pngInfo.length;
  console.log(`\nPNG 尺寸分布（共 ${total} 张）：`);
  const top = Object.entries(imgSizes).sort((a, b) => b[1] - a[1]);
  for (const [k, v] of top.slice(0, topN)) {
    console.log(`  ${k.padEnd(14)} ${String(v).padStart(6)}  ${(v / total * 100).toFixed(1)}%`);
  }
  if (top.length > topN) console.log(`  … 另有 ${top.length - topN} 种尺寸`);

  const alpha = pngInfo.filter(x => x.ct === 6).length;
  const rgb = pngInfo.filter(x => x.ct === 2).length;
  const pal = pngInfo.filter(x => x.ct === 3).length;
  console.log(`\n通道：带 alpha ${alpha} / RGB 无 alpha ${rgb} / 索引色 ${pal}`);

  // 横幅长条 = 精灵表；近似方形 = 单图/图标
  const wide = pngInfo.filter(x => x.w >= x.h * 2).length;
  const square = pngInfo.filter(x => Math.abs(x.w - x.h) <= 2).length;
  console.log(`形态：横向长条（疑似帧序列）${wide} 张 / 近似方形（疑似单图·图标）${square} 张`);

  // 常见 UI 九宫格尺寸提示
  const uiLike = pngInfo.filter(x => x.w <= 256 && x.h <= 256).length;
  console.log(`       ≤256px 的小图 ${uiLike} 张（UI 切片/图标多半在这一档）`);
}

big.sort((a, b) => b.size - a.size);
console.log(`\n最大的 ${Math.min(8, big.length)} 个文件：`);
for (const b of big.slice(0, 8)) {
  console.log(`  ${mb(b.size).padStart(7)} MB  ${path.relative(dir, b.p)}`);
}

if (wantDup) {
  console.log('\n查重（按大小分组后算 md5，只比对同大小的文件）：');
  const bySize = {};
  for (const b of big) (bySize[b.size] ||= []).push(b.p);
  let dupGroups = 0, dupBytes = 0;
  for (const [size, list] of Object.entries(bySize)) {
    if (list.length < 2) continue;
    const byHash = {};
    for (const p of list) {
      const h = crypto.createHash('md5').update(fs.readFileSync(p)).digest('hex');
      (byHash[h] ||= []).push(p);
    }
    for (const [, same] of Object.entries(byHash)) {
      if (same.length > 1) {
        dupGroups++;
        dupBytes += Number(size) * (same.length - 1);
        if (dupGroups <= 8) console.log(`  ${same.length} 份同图：${path.relative(dir, same[0])}`);
      }
    }
  }
  console.log(`  重复组 ${dupGroups} 组，可省 ${mb(dupBytes)} MB`);
}
