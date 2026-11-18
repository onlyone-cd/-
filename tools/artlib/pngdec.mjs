/**
 * 极简 PNG 解码器（8 位，支持 colorType 0/2/4/6）。
 *
 * 为什么不引第三方库：整条出图流水线只需要「读进来 → 抠像 → 写出去」，
 * 而写出去已经有 artlib/png.js 了。解码只有 inflate + 五种 filter 反演，
 * 四十行搞定，比拉一个图像库依赖靠谱。
 * 上游 dsh-game-material-master 用 ffmpeg 解码，是为了顺带支持视频抽帧；
 * 我们不出视频，就不需要那个依赖。
 */
import { inflateSync } from "node:zlib";
import { readFileSync } from "node:fs";

const CHANNELS = { 0: 1, 2: 3, 4: 2, 6: 4 };

/** @returns {{width:number,height:number,rgba:Buffer,hasAlpha:boolean}} */
export function decodePng(path) {
  return decodePngBuffer(readFileSync(path));
}

export function decodePngBuffer(buf) {
  if (buf.length < 8 || buf[0] !== 0x89 || buf.toString("ascii", 1, 4) !== "PNG")
    throw new Error("不是 PNG 文件");

  let off = 8;
  let head = null;
  const idat = [];
  while (off + 8 <= buf.length) {
    const len = buf.readUInt32BE(off);
    const type = buf.toString("ascii", off + 4, off + 8);
    const data = buf.subarray(off + 8, off + 8 + len);
    if (type === "IHDR") {
      head = {
        width: data.readUInt32BE(0),
        height: data.readUInt32BE(4),
        depth: data[8],
        colorType: data[9],
        interlace: data[12],
      };
    } else if (type === "IDAT") idat.push(data);
    else if (type === "IEND") break;
    off += 12 + len;
  }
  if (head == null) throw new Error("缺少 IHDR");
  if (head.depth !== 8) throw new Error(`只支持 8 位深，实际 ${head.depth} 位`);
  if (head.interlace !== 0) throw new Error("不支持隔行扫描 PNG");
  const ch = CHANNELS[head.colorType];
  if (ch == null) throw new Error(`不支持的 colorType ${head.colorType}（调色板图请先转 RGB/RGBA）`);

  const raw = inflateSync(Buffer.concat(idat));
  const { width, height } = head;
  const stride = width * ch;
  const out = Buffer.alloc(width * height * 4);
  let prev = Buffer.alloc(stride);
  let q = 0;

  for (let y = 0; y < height; y++) {
    const filter = raw[q++];
    const line = raw.subarray(q, q + stride);
    q += stride;
    const cur = Buffer.alloc(stride);
    for (let i = 0; i < stride; i++) {
      const a = i >= ch ? cur[i - ch] : 0;
      const b = prev[i];
      const c = i >= ch ? prev[i - ch] : 0;
      let v = line[i];
      if (filter === 1) v += a;
      else if (filter === 2) v += b;
      else if (filter === 3) v += (a + b) >> 1;
      else if (filter === 4) {
        const pa = Math.abs(b - c);
        const pb = Math.abs(a - c);
        const pc = Math.abs(a + b - 2 * c);
        v += pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
      }
      cur[i] = v & 0xff;
    }
    // 统一摊成 RGBA
    for (let x = 0; x < width; x++) {
      const s = x * ch;
      const d = (y * width + x) * 4;
      if (ch === 1) {
        out[d] = out[d + 1] = out[d + 2] = cur[s];
        out[d + 3] = 255;
      } else if (ch === 2) {
        out[d] = out[d + 1] = out[d + 2] = cur[s];
        out[d + 3] = cur[s + 1];
      } else if (ch === 3) {
        out[d] = cur[s];
        out[d + 1] = cur[s + 1];
        out[d + 2] = cur[s + 2];
        out[d + 3] = 255;
      } else {
        out[d] = cur[s];
        out[d + 1] = cur[s + 1];
        out[d + 2] = cur[s + 2];
        out[d + 3] = cur[s + 3];
      }
    }
    prev = cur;
  }
  return { width, height, rgba: out, hasAlpha: ch === 2 || ch === 4 };
}

/** 画布四边的颜色中位数——用来猜 AI 给的底色。 */
export function borderColor(rgba, width, height) {
  const pick = [];
  const step = Math.max(1, Math.floor(width / 64));
  for (let x = 0; x < width; x += step) {
    for (const y of [0, 1, height - 2, height - 1]) {
      const i = (y * width + x) * 4;
      pick.push([rgba[i], rgba[i + 1], rgba[i + 2]]);
    }
  }
  const stepY = Math.max(1, Math.floor(height / 64));
  for (let y = 0; y < height; y += stepY) {
    for (const x of [0, 1, width - 2, width - 1]) {
      const i = (y * width + x) * 4;
      pick.push([rgba[i], rgba[i + 1], rgba[i + 2]]);
    }
  }
  const med = (k) => {
    const v = pick.map((p) => p[k]).sort((a, b) => a - b);
    return v[v.length >> 1];
  };
  return [med(0), med(1), med(2)];
}

export function toHex([r, g, b]) {
  return "#" + [r, g, b].map((v) => v.toString(16).padStart(2, "0")).join("");
}
