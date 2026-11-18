// 装备生成：基础属性 + 词条 + 套装归属
import {
  SLOT_BY_KEY, SLOT_KEYS, RARITIES, RARITY_BY_KEY, AFFIXES,
  SETS, SET_BY_KEY,
} from './data.mjs';

// ── 可复现随机数（同一个 seed 跑出同一批装备，方便对拍）────────
export function mulberry32(seed) {
  let a = seed >>> 0;
  return function () {
    a = (a + 0x6D2B79F5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
const pick = (rng, arr) => arr[Math.floor(rng() * arr.length)];
const rand = (rng, a, b) => a + rng() * (b - a);

// 阶数成长：1 阶 1.0，3 阶 1.9，9 阶 4.6
export const levelScale = lvl => 1 + (lvl - 1) * 0.45;

// ── 单件装备 ──────────────────────────────────────────────────
export function rollItem(rng, { slot, level, rarityKey }) {
  const slotDef = SLOT_BY_KEY[slot];
  const rar = RARITY_BY_KEY[rarityKey];
  const ls = levelScale(level);
  const base = {};
  for (const [k, v] of Object.entries(slotDef.base)) {
    base[k] = v * ls * rar.scale;
    if (AFFIXES[k] && AFFIXES[k].pct) base[k] = Math.round(base[k] * 1000) / 1000;
    else base[k] = Math.round(base[k]);
  }

  const pool = slotDef.allow.filter(k => AFFIXES[k]);
  const affixes = [];
  const used = new Set();
  for (let i = 0; i < rar.affixes && used.size < pool.length; i++) {
    let key;
    do { key = pick(rng, pool); } while (used.has(key));
    used.add(key);
    const a = AFFIXES[key];
    const rarIdx = RARITIES.findIndex(r => r.key === rarityKey);
    // 词条成长用 sqrt(阶数)，避免 36 个词条位在高阶叠成核弹
    let value = a.per * Math.sqrt(ls) * (0.70 + 0.30 * rarIdx) * rand(rng, 0.85, 1.15);
    value = Math.min(value, a.itemCap);
    if (a.pct) value = Math.round(value * 10000) / 10000;
    else value = Math.max(1, Math.round(value));
    affixes.push({ key, value });
  }

  return {
    slot, level, rarity: rarityKey, rarityName: rar.name,
    base, affixes, set: null,
  };
}

// ── 套装件：在 rollItem 之上打套装标记 ────────────────────────
export function rollSetItem(rng, { setKey, slot, level, rarityKey }) {
  const item = rollItem(rng, { slot, level, rarityKey });
  item.set = setKey;
  item.name = `${SET_BY_KEY[setKey].name}·${SLOT_BY_KEY[slot].name}`;
  return item;
}

// 某套装在某个阶的区域里，会掉哪些部位
export function setSlots(setKey) {
  const s = SET_BY_KEY[setKey];
  return Object.keys(s.pieces);
}

// 掉一件装备：先决定部位，再决定是套装件还是散件
// setShare：该阶区域里套装件占的比例（剩下的出散件）
export function dropItem(rng, { level, rarityTable, setShare = 0.55, setsAtLevel = [] }) {
  const rarityKey = weightedRarity(rng, rarityTable);
  const slot = pick(rng, SLOT_KEYS);
  const isSet = setsAtLevel.length > 0 && rng() < setShare;
  if (isSet) {
    const cands = setsAtLevel.filter(k => SET_BY_KEY[k].pieces[slot]);
    if (cands.length) return rollSetItem(rng, { setKey: pick(rng, cands), slot, level, rarityKey });
  }
  return rollItem(rng, { slot, level, rarityKey });
}

function weightedRarity(rng, table) {
  const keys = Object.keys(table);
  const r = rng();
  let acc = 0;
  for (const k of keys) {
    acc += table[k];
    if (r <= acc) return k;
  }
  return keys[keys.length - 1];
}

// ── 可读性 ────────────────────────────────────────────────────
const fmt = (key, v) => {
  const a = AFFIXES[key];
  if (!a) return `${key} ${v}`;
  return a.pct ? `${a.name} ${(v * 100).toFixed(1)}%` : `${a.name} ${v}`;
};

const BASE_CN = { atk: '攻击', hp: '气血', def: '防御', spell: '术法', dodge: '闪避', pierce: '破法' };
const BASE_PCT = { dodge: true, pierce: true };

export function itemText(it) {
  const parts = Object.entries(it.base).map(([k, v]) => {
    const cn = BASE_CN[k] || k;
    if (BASE_PCT[k]) return `${cn}+${(v * 100).toFixed(1)}%`;
    return `${cn}+${Math.round(v * 10) / 10}`;
  });
  const aff = it.affixes.map(x => fmt(x.key, x.value));
  const head = `${it.rarityName}${it.name || SLOT_BY_KEY[it.slot].name}`;
  return `${head} [${parts.join(' ')}]${aff.length ? ' | ' + aff.join(' / ') : ''}`;
}

// ── 装备强度评分：给"自动装备"和"两件比大小"用 ────────────────
// 权重按 v1.2 §6.3 的价值定位：攻击类 > 生存类
const W = {
  atk: 1.0, spell: 1.0, hp: 0.10, def: 0.55,
  atk_pct: 320, spell_flat: 1.0, hp_flat: 0.10, hp_pct: 260, def_flat: 0.55, def_pct: 200,
  hit: 180, crit: 320, critdmg: 150, dodge: 220, anti_crit: 120,
  atkspd: 420, movespd: 90, pierce: 260, lifesteal: 26, dr: 900, spell_mult: 900,
};

export function itemPower(it) {
  let s = 0;
  for (const [k, v] of Object.entries(it.base)) s += (W[k] || 0) * v;
  for (const af of it.affixes) s += (W[af.key] || 0) * af.value;
  return s;
}
