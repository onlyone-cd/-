// 掉落与"凑齐一套"的周期模拟
import { DROP, MOBS, SETS, SET_BY_KEY, SLOT_KEYS } from './data.mjs';
import { dropItem, mulberry32 } from './item.mjs';

// 某个阶能掉哪些套装（套装 tier 相同或低一阶都算产出）
export function setsAtLevel(level) {
  return SETS.filter(s => s.tier === level || s.tier === level - 1).map(s => s.key);
}

/**
 * 打 kills 次怪，返回每个套装"凑齐 5 件"的击杀数与首件击杀数。
 * 单次结果方差极大（优惠券问题的长尾），所以默认跑 40 个种子取中位数。
 */
export function simulateCollection({ level, mobKey = null, kills = 40000, seed = 1, runs = 40 }) {
  const allDone = {};
  const allFirst = {};
  let drops = 0, rarityCount = {}, slotCount = {}, mobName = '';
  const sets = setsAtLevel(level);

  for (let r = 0; r < runs; r++) {
    const one = singleRun({ level, mobKey, kills, seed: seed + r * 977, sets });
    mobName = one.mob;
    drops += one.drops;
    for (const [k, v] of Object.entries(one.rarityCount)) rarityCount[k] = (rarityCount[k] || 0) + v;
    for (const [k, v] of Object.entries(one.slotCount)) slotCount[k] = (slotCount[k] || 0) + v;
    for (const k of sets) {
      (allDone[k] ||= []).push(one.doneAt[k] ?? Infinity);
      (allFirst[k] ||= []).push(one.firstKill[k] ?? Infinity);
    }
  }
  const med = arr => {
    const s = arr.slice().sort((a, b) => a - b);
    const v = s[Math.floor(s.length / 2)];
    return Number.isFinite(v) ? v : null;
  };
  const doneAt = {}, firstKill = {};
  for (const k of sets) { doneAt[k] = med(allDone[k]); firstKill[k] = med(allFirst[k]); }

  // 两套一起凑：每轮取两套里更晚集齐的那个，再取中位
  const bothPerRun = [];
  for (let r = 0; r < runs; r++) {
    const vals = sets.map(k => allDone[k][r]);
    bothPerRun.push(Math.max(...vals));
  }

  return {
    level, mob: mobName, sets, rarityCount, slotCount,
    rate: DROP.rate[MOBS[mobKey]?.tier ?? 'normal'] ?? DROP.rate.normal,
    drops: Math.round(drops / runs),
    firstKill, doneAt, bothAt: med(bothPerRun), runs,
  };
}

function singleRun({ level, mobKey, kills, seed, sets }) {
  const rng = mulberry32(seed);
  const mob = mobKey ? MOBS[mobKey] : pickMobOfLevel(level);
  const table = DROP.rarityTable[Math.min(7, Math.max(1, level))];
  const rate = DROP.rate[mob.tier] ?? DROP.rate.normal;

  const owned = {};
  const firstKill = {};
  const doneAt = {};
  for (const k of sets) owned[k] = new Set();

  let drops = 0;
  const rarityCount = {};
  const slotCount = {};

  for (let i = 1; i <= kills; i++) {
    if (rng() >= rate) continue;
    const it = dropItem(rng, { level, rarityTable: table, setShare: 0.55, setsAtLevel: sets });
    drops++;
    rarityCount[it.rarity] = (rarityCount[it.rarity] || 0) + 1;
    slotCount[it.slot] = (slotCount[it.slot] || 0) + 1;
    if (it.set) {
      if (firstKill[it.set] === undefined) firstKill[it.set] = i;
      if (!owned[it.set].has(it.slot)) {
        owned[it.set].add(it.slot);
        const need = Object.keys(SET_BY_KEY[it.set].pieces).length;
        if (owned[it.set].size >= need && doneAt[it.set] === undefined) doneAt[it.set] = i;
      }
    }
  }
  return { mob: mob.name, drops, rarityCount, slotCount, firstKill, doneAt };
}

function pickMobOfLevel(level) {
  const cands = Object.entries(MOBS).filter(([, m]) => m.lvl === level);
  return (cands[0] && cands[0][1]) || MOBS.bandit;
}

/** 填满 12 个部位要打多少只：coupon collector 的实测值 */
export function simulateFillAllSlots({ level, mobKey = null, kills = 20000, seed = 7, runs = 200 }) {
  const out = [];
  for (let r = 0; r < runs; r++) {
    const rng = mulberry32(seed + r);
    const mob = mobKey ? MOBS[mobKey] : pickMobOfLevel(level);
    const rate = DROP.rate[mob.tier] ?? DROP.rate.normal;
    const got = new Set();
    for (let i = 1; i <= kills; i++) {
      if (rng() >= rate) continue;
      got.add(SLOT_KEYS[Math.floor(rng() * SLOT_KEYS.length)]);
      if (got.size === SLOT_KEYS.length) { out.push(i); break; }
    }
  }
  out.sort((a, b) => a - b);
  return { mid: out[Math.floor(out.length / 2)], p90: out[Math.floor(out.length * 0.9)], n: out.length };
}
