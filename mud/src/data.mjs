// ══════════════════════════════════════════════════════════════
//  分光剑影 · 底层数值表（纯数据，零依赖）
//  设计基准：策划书 v1.2 第 6 章（6 部位 → 本文件扩到 12 部位）
//  所有数字都可在 sim 里跑完再调，不要凭感觉改
// ══════════════════════════════════════════════════════════════

// ── 品级：决定基础属性倍率与词条数 ────────────────────────────
// 12 部位 = 6 部位的两倍槽位，所以单件倍率整体压低了约一档，
// 否则全套一穿，攻击会飙到 3 阶怪的 5 倍，TTK 直接 0.5 秒
export const RARITIES = [
  { key: 'fan',  name: '凡品', color: '白', scale: 1.00, affixes: 0 },
  { key: 'huang',name: '黄品', color: '黄', scale: 1.15, affixes: 1 },
  { key: 'xuan', name: '玄品', color: '紫', scale: 1.35, affixes: 2 },
  { key: 'di',   name: '地品', color: '蓝', scale: 1.55, affixes: 2 },
  { key: 'tian', name: '天品', color: '橙', scale: 1.80, affixes: 3 },
];
export const RARITY_BY_KEY = Object.fromEntries(RARITIES.map(r => [r.key, r]));

// ── 12 部位 ───────────────────────────────────────────────────
// base：1 阶凡品的基础属性。12 件加起来总量约 攻12 / 血160 / 防19 / 术8，
//       即"全套凡品 ≈ 裸装 +25%"，天品全套 ≈ +80%（对应 3 阶 TTK 8~14 秒）
// allow：该部位允许出现的词条，分工沿用 v1.2 §6.1
export const SLOTS = [
  { key: 'weapon', name: '武器', base: { atk: 5 },                     allow: ['atk_pct','atk_flat','hit','crit','critdmg','atkspd','pierce'] },
  { key: 'head',   name: '头饰', base: { hp: 12, def: 1.6 },           allow: ['hp_flat','def_flat','anti_crit','hit','hp_pct'] },
  { key: 'chest',  name: '上衣', base: { hp: 46, def: 5 },             allow: ['hp_flat','def_flat','anti_crit','lifesteal','hp_pct','def_pct'] },
  { key: 'legs',   name: '裤子', base: { hp: 30, def: 3.2 },           allow: ['hp_flat','def_flat','anti_crit','lifesteal','movespd','def_pct'] },
  { key: 'wrist',  name: '护腕', base: { atk: 2.4, def: 1.2, hp: 6 },  allow: ['atk_flat','atk_pct','hit','anti_crit','atkspd'] },
  { key: 'hands',  name: '手套', base: { atk: 1.6, hp: 5 },            allow: ['atk_flat','atkspd','hit','crit'] },
  { key: 'waist',  name: '腰带', base: { hp: 26, def: 1.2 },           allow: ['hp_flat','def_flat','lifesteal','anti_crit','hp_pct'] },
  { key: 'feet',   name: '鞋子', base: { hp: 10, def: 2 },             allow: ['movespd','dodge','hp_flat','atkspd'] },
  { key: 'cloak',  name: '披风', base: { def: 3, hp: 8, dodge: 0.004 },allow: ['def_flat','dodge','anti_crit','movespd','def_pct'] },
  { key: 'neck',   name: '项链', base: { hp: 12, def: 1.4 },           allow: ['hit','crit','critdmg','pierce','dodge','anti_crit','atkspd'] },
  { key: 'ring',   name: '戒指', base: { atk: 1.5, spell: 3, hp: 5 },  allow: ['atk_flat','spell_flat','crit','critdmg','pierce'] },
  { key: 'charm',  name: '法器', base: { spell: 5, def: 0.4, pierce: 0.008 }, allow: ['hit','crit','critdmg','pierce','spell_flat'] },
];
export const SLOT_BY_KEY = Object.fromEntries(SLOTS.map(s => [s.key, s]));
export const SLOT_KEYS = SLOTS.map(s => s.key);

// ── 词条池 ────────────────────────────────────────────────────
// per：1 阶满值（品级再乘 scale）；cap：全局上限（v1.2 §6.2）
// itemCap：单件上限；pct:true 表示百分比
export const AFFIXES = {
  atk_pct:  { name: '锋锐', pct: true,  per: 0.030, cap: 0.60, itemCap: 0.09, desc: '攻击 +%' },
  atk_flat: { name: '精铁', pct: false, per: 3,     cap: 120,  itemCap: 30,   desc: '攻击 +' },
  hp_pct:   { name: '厚生', pct: true,  per: 0.035, cap: 0.70, itemCap: 0.10, desc: '气血 +%' },
  hp_flat:  { name: '坚韧', pct: false, per: 14,    cap: 800,  itemCap: 180,  desc: '气血 +' },
  def_flat: { name: '铁壁', pct: false, per: 2.5,   cap: 120,  itemCap: 25,   desc: '防御 +' },
  def_pct:  { name: '磐石', pct: true,  per: 0.040, cap: 0.60, itemCap: 0.10, desc: '防御 +%' },
  hit:      { name: '精准', pct: true,  per: 0.012, cap: 0.16, itemCap: 0.05, desc: '命中 +' },
  crit:     { name: '会心', pct: true,  per: 0.018, cap: 0.20, itemCap: 0.05, desc: '暴击 +' },
  critdmg:  { name: '摧锋', pct: true,  per: 0.045, cap: 0.60, itemCap: 0.12, desc: '暴伤 +' },
  dodge:    { name: '轻身', pct: true,  per: 0.015, cap: 0.20, itemCap: 0.04, desc: '闪避 +' },
  anti_crit:{ name: '稳心', pct: true,  per: 0.015, cap: 0.18, itemCap: 0.05, desc: '抗暴 +' },
  atkspd:   { name: '迅捷', pct: true,  per: 0.030, cap: 0.45, itemCap: 0.15, desc: '攻速 +' },
  movespd:  { name: '疾行', pct: true,  per: 0.030, cap: 0.22, itemCap: 0.06, desc: '移速 +' },
  pierce:   { name: '破法', pct: true,  per: 0.030, cap: 0.85, itemCap: 0.15, desc: '破法 +' },
  spell_flat:{ name: '通玄', pct: false, per: 4,    cap: 150,  itemCap: 40,   desc: '术法攻击 +' },
  lifesteal:{ name: '饮血', pct: false, per: 2,     cap: 12,   itemCap: 4,    desc: '击中回血' },
};

// ── 词缀共鸣：同一词条出现在 ≥3 件装备上时额外生效 ─────────────
// 这是"搭配深度"的主要来源：它绕过词条上限，所以能造出上限之外的 build
export const RESONANCE = {
  atk_pct:  { need: 3, name: '锋锐共鸣', effect: { atk_pct: 0.04 },  desc: '再 +4% 攻击' },
  crit:     { need: 3, name: '会心共鸣', effect: { critdmg: 0.10 },  desc: '暴伤 +10%' },
  hit:      { need: 3, name: '精准共鸣', effect: { atk_pct: 0.03 },  desc: '攻击 +3%' },
  dodge:    { need: 3, name: '轻身共鸣', effect: { atkspd: 0.05 },   desc: '攻速 +5%' },
  def_flat: { need: 3, name: '铁壁共鸣', effect: { dr: 0.05 },       desc: '受伤 -5%' },
  hp_pct:   { need: 3, name: '厚生共鸣', effect: { hp_pct: 0.05 },   desc: '气血 +5%' },
  atkspd:   { need: 3, name: '迅捷共鸣', effect: { movespd: 0.04 },  desc: '移速 +4%' },
  pierce:   { need: 3, name: '破法共鸣', effect: { pierce: 0.05 },   desc: '破法 +5%' },
};

// ── 套装：每套 5 件，2 / 4 / 5 件生效 ────────────────────────
// pieces 故意跨位重叠，所以两套不可能同时穿满 → 必须取舍
// 这是"一个人凑两套周期拉长"的机制来源
export const SETS = [
  {
    key: 'heifeng', name: '黑风寨', tier: 2,
    pieces: { weapon:1, chest:1, wrist:1, hands:1, neck:1 },
    b2: { atk_pct: 0.06 }, b4: { crit: 0.08 }, b5: { lifesteal: 5, dr: 0.03 },
    b2d:'攻击 +6%', b4d:'暴击 +8%', b5d:'击中回血 5 / 受伤 -3%',
  },
  {
    key: 'hantan', name: '寒潭', tier: 3,
    pieces: { cloak:1, feet:1, legs:1, ring:1, head:1 },
    b2: { dodge: 0.05 }, b4: { atkspd: 0.10 }, b5: { dodge: 0.08, movespd: 0.05 },
    b2d:'闪避 +5%', b4d:'攻速 +10%', b5d:'闪避 +8% / 移速 +5%',
  },
  {
    key: 'tiebi', name: '铁壁营', tier: 4,
    pieces: { chest:1, legs:1, waist:1, cloak:1, head:1 },
    b2: { def_flat: 80 }, b4: { dr: 0.08 }, b5: { lifesteal: 6, hp_pct: 0.10 },
    b2d:'防御 +80', b4d:'受伤 -8%', b5d:'击中回血 6 / 气血 +10%',
  },
  {
    key: 'xuanyin', name: '玄阴观', tier: 5,
    pieces: { charm:1, ring:1, neck:1, waist:1, wrist:1 },
    b2: { spell_flat: 25 }, b4: { pierce: 0.08 }, b5: { spell_mult: 0.15 },
    b2d:'术法攻击 +25', b4d:'破法 +8%', b5d:'术法倍率 +0.15',
  },
  {
    key: 'jifeng', name: '疾风堂', tier: 6,
    pieces: { hands:1, feet:1, wrist:1, weapon:1, cloak:1 },
    b2: { atkspd: 0.08 }, b4: { atkspd: 0.12 }, b5: { crit: 0.06, atkspd: 0.06 },
    b2d:'攻速 +8%', b4d:'攻速 +12%', b5d:'暴击 +6% / 攻速 +6%',
  },
  {
    key: 'changsheng', name: '长生谷', tier: 7,
    pieces: { chest:1, waist:1, head:1, legs:1, charm:1 },
    b2: { hp_pct: 0.12 }, b4: { lifesteal: 8 }, b5: { hp_pct: 0.15, dr: 0.05 },
    b2d:'气血 +12%', b4d:'击中回血 8', b5d:'气血 +15% / 受伤 -5%',
  },
];
export const SET_BY_KEY = Object.fromEntries(SETS.map(s => [s.key, s]));

// ── 玩家基础属性（按境界 0~6，可调）────────────────────────────
export const PLAYER_BASE = {
  hp: 420, atk: 30, def: 12, spell: 0,
  hit: 0.90, crit: 0.05, critdmg: 0.50, dodge: 0.03, anti_crit: 0,
  atkspd: 1.0, movespd: 1.0, pierce: 0, lifesteal: 0, dr: 0,
};
export const PLAYER_GROWTH = { hp: 78, atk: 9, def: 5, spell: 4 };
export const REALMS = ['初学','入门','熟稔','精通','化境','宗师','大宗师'];
export const ATK_INTERVAL = 0.65;   // 攻速 1.0 时的一刀间隔（秒）

// ── 怪物表（从 godot/data/mobs.gd 原样搬迁）──────────────────
// MOB_HP_SCALE 只作用于文字版：mobs.gd 的 hp 是给实时动作原型定的
// （玩家 24 攻击、0.65 秒一刀），直接搬到回合推演里 TTK 会快 2.6 倍。
// 缩放后 3 阶 9 秒 / 6 阶 30 秒 / 7 阶头目 48 秒，与 v1.2 附录 A 的目标区间对齐
export const MOB_HP_SCALE = 2.6;

export const MOBS = {
  dog:      { name:'泼皮',     lvl:1, realm:0, hp:300,  atk:30, def:12, tier:'normal' },
  wilddog:  { name:'野狗',     lvl:1, realm:0, hp:240,  atk:26, def:8,  tier:'normal' },
  bandit:   { name:'山贼',     lvl:2, realm:0, hp:600,  atk:34, def:20, tier:'normal' },
  snake:    { name:'青环蛇',   lvl:2, realm:0, hp:380,  atk:38, def:14, tier:'normal' },
  rogue:    { name:'流寇',     lvl:3, realm:1, hp:1000, atk:40, def:28, tier:'normal' },
  boar:     { name:'獠牙山猪', lvl:3, realm:1, hp:1100, atk:46, def:30, tier:'normal' },
  blade:    { name:'黑风刀客', lvl:4, realm:2, hp:1600, atk:50, def:36, tier:'normal' },
  elite:    { name:'山匪教头', lvl:5, realm:3, hp:2400, atk:60, def:44, tier:'elite'  },
  bear:     { name:'黑熊',     lvl:5, realm:3, hp:3200, atk:66, def:48, tier:'elite'  },
  cutter:   { name:'断刀客',   lvl:6, realm:4, hp:3600, atk:70, def:52, tier:'elite'  },
  chief:    { name:'山匪头目', lvl:7, realm:5, hp:5600, atk:80, def:60, tier:'boss'   },
  lord:     { name:'黑风寨主', lvl:9, realm:6, hp:9000, atk:90, def:68, tier:'boss'   },
};
export const MOB_ORDER = Object.keys(MOBS);

// ── 掉落参数 ──────────────────────────────────────────────────
// dropRate：普通/精英/头目 的装备掉落概率
export const DROP = {
  rate: { normal: 0.08, elite: 0.25, boss: 1.00 },
  // 品级权重按怪物阶数插值：低阶只能出凡/黄，高阶才可能天品
  rarityTable: {
    1: { fan: 0.62, huang: 0.28, xuan: 0.09, di: 0.01, tian: 0.00 },
    2: { fan: 0.45, huang: 0.33, xuan: 0.17, di: 0.045, tian: 0.005 },
    3: { fan: 0.30, huang: 0.32, xuan: 0.25, di: 0.10, tian: 0.03 },
    4: { fan: 0.18, huang: 0.28, xuan: 0.31, di: 0.17, tian: 0.06 },
    5: { fan: 0.10, huang: 0.22, xuan: 0.33, di: 0.24, tian: 0.11 },
    6: { fan: 0.06, huang: 0.17, xuan: 0.31, di: 0.27, tian: 0.19 },
    7: { fan: 0.04, huang: 0.14, xuan: 0.28, di: 0.28, tian: 0.26 },
  },
};
