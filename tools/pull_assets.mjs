#!/usr/bin/env node
// 直链网盘素材拉取器（零依赖，Node 18+）
//
//   node tools/pull_assets.mjs <输出目录> <url1> [url2] ...
//   node tools/pull_assets.mjs <输出目录> --list=urls.txt
//
// 支持：任意 http(s) 直链（123 云盘 / 夸克 / 微云 / OSS / GitHub Release 等）
// 特性：断点续传（Range）、并发 4、失败重试 3 次、已存在且大小一致则跳过
// 注意：需要登录态才能下的链接（百度网盘 / 部分夸克分享）本脚本拿不到，请先转成直链

import fs from 'node:fs';
import path from 'node:path';
import { Readable } from 'node:stream';
import { pipeline } from 'node:stream/promises';

const args = process.argv.slice(2);
const outDir = args.shift();
if (!outDir) {
  console.error('用法: node tools/pull_assets.mjs <输出目录> <url...> | --list=urls.txt');
  process.exit(1);
}

let urls = [];
for (const a of args) {
  if (a.startsWith('--list=')) {
    const f = a.slice(7);
    urls.push(...fs.readFileSync(f, 'utf8').split(/\r?\n/).map(s => s.trim()).filter(Boolean).filter(s => !s.startsWith('#')));
  } else if (a.startsWith('http')) {
    urls.push(a);
  }
}
if (!urls.length) {
  console.error('没有可下载的 URL');
  process.exit(1);
}
fs.mkdirSync(outDir, { recursive: true });

const UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/120.0 Safari/537.36';

function safeName(url, res) {
  // 优先用 Content-Disposition 里的文件名
  const cd = res.headers.get('content-disposition') || '';
  const m = cd.match(/filename\*=UTF-8''([^;]+)/i) || cd.match(/filename="?([^";]+)"?/i);
  if (m) {
    try { return decodeURIComponent(m[1]).replace(/[\\/:*?"<>|]/g, '_'); } catch { /* fall through */ }
  }
  const p = new URL(url).pathname;
  const base = decodeURIComponent(p.split('/').pop() || 'file');
  return base.replace(/[\\/:*?"<>|]/g, '_') || `file_${Date.now()}`;
}

async function downloadOne(url, attempt = 1) {
  const tmp = null;
  try {
    const head = await fetch(url, { method: 'HEAD', headers: { 'User-Agent': UA }, redirect: 'follow' });
    const clen = Number(head.headers.get('content-length') || 0);
    const name = safeName(url, head);
    const dest = path.join(outDir, name);

    if (fs.existsSync(dest) && clen && fs.statSync(dest).size === clen) {
      return { url, name, skipped: true, size: clen };
    }

    const part = dest + '.part';
    let start = 0;
    if (fs.existsSync(part)) start = fs.statSync(part).size;

    const headers = { 'User-Agent': UA };
    if (start > 0) headers.Range = `bytes=${start}-`;

    const res = await fetch(url, { headers, redirect: 'follow' });
    if (!res.ok && res.status !== 206) throw new Error(`HTTP ${res.status}`);

    const total = clen || start + Number(res.headers.get('content-length') || 0);
    const body = Readable.fromWeb(res.body);
    await pipeline(body, fs.createWriteStream(part, { flags: start > 0 ? 'a' : 'w' }));
    fs.renameSync(part, dest);
    const size = fs.statSync(dest).size;
    if (total && size !== total) throw new Error(`大小不符 ${size}/${total}`);
    return { url, name, size };
  } catch (e) {
    if (attempt < 3) {
      await new Promise(r => setTimeout(r, 800 * attempt));
      return downloadOne(url, attempt + 1);
    }
    return { url, error: e.message };
  }
}

async function run() {
  const t0 = Date.now();
  const queue = urls.slice();
  const results = [];
  const CONC = 4;

  async function worker() {
    while (queue.length) {
      const u = queue.shift();
      const r = await downloadOne(u);
      results.push(r);
      if (r.error) console.log(`  ✗ ${r.url.slice(0, 70)}  ${r.error}`);
      else if (r.skipped) console.log(`  = ${r.name}  (已存在)`);
      else console.log(`  ✓ ${r.name}  ${(r.size / 1048576).toFixed(2)} MB`);
    }
  }
  await Promise.all(Array.from({ length: CONC }, worker));

  const ok = results.filter(r => !r.error);
  const bytes = ok.reduce((s, r) => s + (r.size || 0), 0);
  console.log(`\n完成：${ok.length}/${results.length} 个，共 ${(bytes / 1048576).toFixed(1)} MB，耗时 ${((Date.now() - t0) / 1000).toFixed(1)}s`);
  console.log(`输出目录：${path.resolve(outDir)}`);
  if (results.some(r => r.error)) process.exitCode = 2;
}

run();
