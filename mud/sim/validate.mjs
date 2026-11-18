// 验证报告：跑完这一份就知道 12 部位 + 套装 + 共鸣 的数值站不站得住
import { SLOTS, SLOT_KEYS, SETS, SET_BY_KEY, MOBS, DROP, RARITIES } from '../src/data.mjs';
import { rollItem, rollSetItem, itemText, mulberry32, itemPower } from '../src/item.mjs';
import { Hero, CAP } from '../src/hero.mjs';
import { fightN } from '../src/combat.mjs';
import { simulateCollection, simulateFillAllSlots, setsAtLevel } from '../src/loot.mjs';

const KILLS_PER_MIN = 5;   // 含跑图找怪，12 秒一只
const line = (c = '─') => console.log(c.repeat(72));
const h = s => { console.log(); line('═'); console.log(' ' + s); line('═'); };
const pad = (s, n) => String(s).padEnd(n, ' ');
const lpad = (s, n) => String(s).padStart(n, ' ');
const hr = n => (n / KILLS_PER_MIN / 60);

// ── 造装备的几种姿势 ────────────────────────────────────────
function buildHero({ realm = 2, level = 3, mode = 'fan', setKey = null, seed = 1 }) {
  const rng = mulberry32(seed);
  const hero = new Hero(realm);
  const setSlots = setKey ? Object.keys(SET_BY_KEY[setKey].pieces) : [];
  for (const slot of SLOT_KEYS) {
    let it;
    if (mode === 'none') continue;
    if (['fan', 'huang', 'xuan', 'di', 'tian'].includes(mode)) it = rollItem(rng, { slot, level, rarityKey: mode });
    else if (mode === 'set') {
      it = setSlots.includes(slot)
        ? rollSetItem(rng, { setKey, slot, level, rarityKey: 'xuan' })
        : rollItem(rng, { slot, level, rarityKey: 'xuan' });
    } else if (mode === 'set_tian') {
      it = setSlots.includes(slot)
        ? rollSetItem(rng, { setKey, slot, level, rarityKey: 'tian' })
        : rollItem(rng, { slot, level, rarityKey: 'tian' });
    } else if (mode === 'dual') {
      // 双套混搭：两套重叠的部位只能二选一
      const A = 'heifeng', B = 'xuanyin';
      const inA = Object.keys(SET_BY_KEY[A].pieces).includes(slot);
      const inB = Object.keys(SET_BY_KEY[B].pieces).includes(slot);
      if (inA && inB) it = rollSetItem(rng, { setKey: slot === 'neck' ? B : A, slot, level, rarityKey: 'tian' });
      else if (inA) it = rollSetItem(rng, { setKey: A, slot, level, rarityKey: 'tian' });
      else if (inB) it = rollSetItem(rng, { setKey: B, slot, level, rarityKey: 'tian' });
      else it = rollItem(rng, { slot, level, rarityKey: 'tian' });
    }
    if (it) hero.equip(it);
  }
  return hero;
}

function showBuild(label, hero) {
  const s = hero.stats();
  console.log(
    pad(label, 22) +
    lpad('攻击 ' + Math.round(s.atk + s.spell), 12) +
    lpad('气血 ' + s.maxHp, 11) +
    lpad('防御 ' + Math.round(s.def), 10) +
    lpad('命中 ' + (s.hit * 100).toFixed(0) + '%', 10) +
    lpad('暴击 ' + (s.crit * 100).toFixed(0) + '%', 10) +
    lpad('攻速 +' + ((s.atkspd - 1) * 100).toFixed(0) + '%', 12) +
    lpad('破法 ' + (s.pierce * 100).toFixed(0) + '%', 11)
  );
  if (s.sets.length) console.log(pad('', 22) + '  └ 套装：' + s.sets.join(' / '));
  if (s.resonance.length) console.log(pad('', 22) + '  └ 共鸣：' + s.resonance.join(' / '));
  return s;
}

// ══════════════════════════════════════════════════════════════
h('一 · 12 部位面板：从裸装到天品全套（境界「熟稔」，3 阶）');
const builds = [
  ['裸装(无装备)', buildHero({ mode: 'none' })],
  ['全凡品 ×12', buildHero({ mode: 'fan' })],
  ['全玄品 ×12', buildHero({ mode: 'xuan' })],
  ['全地品 ×12', buildHero({ mode: 'di' })],
  ['全天品 ×12', buildHero({ mode: 'tian' })],
  ['黑风寨 5 件 + 玄品', buildHero({ mode: 'set', setKey: 'heifeng' })],
  ['黑风寨 5 件 + 天品', buildHero({ mode: 'set_tian', setKey: 'heifeng' })],
];
for (const [label, hero] of builds) showBuild(label, hero);

// ══════════════════════════════════════════════════════════════
h('二 · 套装与共鸣：同一批槽位，五种穿法');
const variants = [
  ['单套满(黑风 5 件)', buildHero({ mode: 'set_tian', setKey: 'heifeng' })],
  ['单套满(铁壁 5 件)', buildHero({ mode: 'set_tian', setKey: 'tiebi' })],
  ['单套满(疾风 5 件)', buildHero({ mode: 'set_tian', setKey: 'jifeng' })],
  ['双套混搭(黑风+玄阴)', buildHero({ mode: 'dual' })],
  ['纯天品散件', buildHero({ mode: 'tian' })],
];
for (const [label, hero] of variants) {
  showBuild(label, hero);
  const st = hero.stats();
  const sets = hero.setStatus().map(s => `${s.name}×${s.count}(生效${s.active.join(',')})`).join(' ');
  console.log(pad('', 22) + '  └ 实装：' + (sets || '无套装'));
}

// ══════════════════════════════════════════════════════════════
h('三 · TTK 对比：这些配装到底差多少（打到死为止）');
const targets = [['獠牙山猪(3阶)', MOBS.boar], ['断刀客(6阶精英)', MOBS.cutter], ['山匪头目(7阶头目)', MOBS.chief]];
console.log(pad('配装', 24) + targets.map(([n]) => lpad(n, 18)).join(''));
for (const [label, hero] of variants) {
  const st = hero.stats();
  const rng = mulberry32(42);
  const cells = targets.map(([, mob]) => {
    const r = fightN(st, mob, rng, 300);
    return lpad((r.winRate < 0.5 ? '✗ ' : '') + r.ttk.toFixed(1) + 's', 18);
  });
  console.log(pad(label, 24) + cells.join(''));
}
console.log('\n（✗ 表示胜率不足 50%；TTK 取中位数；怪血已按 MOB_HP_SCALE=2.6 换算到文字版节奏）');
console.log('   目标区间参考 v1.2 附录 A：3 阶 8~12s / 6 阶 20~30s / 7 阶头目 45~60s');

// ══════════════════════════════════════════════════════════════
h('四 · 凑齐周期：这才是「拉长时间」的真正来源');
const c3 = simulateCollection({ level: 3, kills: 60000, seed: 11 });
console.log(`3 阶区（${c3.mob}，掉落率 ${(c3.rate * 100).toFixed(0)}%），可掉套装：${c3.sets.map(k => SET_BY_KEY[k].name).join('、')}`);
console.log(`  每轮 6 万杀共产出装备 ${c3.drops} 件（40 轮中位）`);
for (const k of c3.sets) {
  const done = c3.doneAt[k];
  console.log(
    pad('  ' + SET_BY_KEY[k].name, 14) +
    `首件 ${c3.firstKill[k] ?? '—'} 杀   集齐5件 ${done ?? '未集齐'} 杀` +
    (done ? `   ≈ ${hr(done).toFixed(1)} 小时` : '')
  );
}
console.log(pad('  两套一起凑（同区并行收集）', 22) +
  (c3.bothAt ? `${c3.bothAt} 杀 ≈ ${hr(c3.bothAt).toFixed(1)} 小时` : '未集齐'));
const fill = simulateFillAllSlots({ level: 3 });
console.log(`  填满 12 个部位（不挑品质）：中位 ${fill.mid} 杀 ≈ ${hr(fill.mid).toFixed(1)} 小时，P90 ${fill.p90} 杀`);

line();
const c4 = simulateCollection({ level: 4, kills: 80000, seed: 12 });
console.log(`4 阶区（${c4.mob}），可掉套装：${c4.sets.map(k => SET_BY_KEY[k].name).join('、')}`);
for (const k of c4.sets) {
  const done = c4.doneAt[k];
  console.log(`  ${SET_BY_KEY[k].name}：首件 ${c4.firstKill[k] ?? '—'} 杀，集齐 5 件 ${done ?? '未集齐'} 杀` + (done ? ` ≈ ${hr(done).toFixed(1)} 小时` : ''));
}
console.log(pad('  两套一起凑', 22) + (c4.bothAt ? `${c4.bothAt} 杀 ≈ ${hr(c4.bothAt).toFixed(1)} 小时` : '未集齐'));

// ══════════════════════════════════════════════════════════════
h('五 · 趋同度检查：12 部位会不会把所有人穿成一个样');
const capHit = { hit: 0, atkspd: 0, crit: 0, pierce: 0 };
const N = 300;
for (let i = 0; i < N; i++) {
  const hero = buildHero({ mode: 'tian', seed: 1000 + i, level: 3 });
  const s = hero.stats();
  if (s.hit >= 0.999) capHit.hit++;
  if (s.atkspd - 1 >= CAP.atkspd - 0.001) capHit.atkspd++;
  if (s.crit >= CAP.crit - 0.001) capHit.crit++;
  if (s.pierce >= CAP.pierce - 0.001) capHit.pierce++;
}
console.log(`${N} 个随机天品全套（3 阶）中，顶到词条上限的比例：`);
console.log(`  命中满    ${(capHit.hit / N * 100).toFixed(0)}%   攻速满 ${(capHit.atkspd / N * 100).toFixed(0)}%   ` +
            `暴击满 ${(capHit.crit / N * 100).toFixed(0)}%   破法满 ${(capHit.pierce / N * 100).toFixed(0)}%`);
console.log('  （这几项越高，说明那几件部位的词条位在后期已经没有选择余地）');

// ══════════════════════════════════════════════════════════════
h('六 · 时长杠杆：想把周期再拉长，拧哪个旋钮最省事');
const origRate = DROP.rate.normal;
const rows = [];
for (const rate of [0.08, 0.05, 0.03, 0.015]) {
  DROP.rate.normal = rate;
  const r = simulateCollection({ level: 3, kills: 150000, seed: 31, runs: 20 });
  const one = r.doneAt['heifeng'];
  rows.push({ rate, kills: one, hours: one ? hr(one) : null });
}
DROP.rate.normal = origRate;
console.log(pad('普通怪掉率', 14) + pad('集齐一套（杀）', 16) + pad('≈ 小时', 12) + '相对 8% 的倍数');
for (const r of rows) {
  console.log(
    pad((r.rate * 100).toFixed(1) + '%', 14) +
    lpad(r.kills ?? '—', 14) + '  ' +
    lpad(r.hours ? r.hours.toFixed(1) : '—', 10) + '  ' +
    lpad(r.hours ? (r.hours / rows[0].hours).toFixed(2) + '×' : '—', 12)
  );
}
console.log('\n  注：本节按 5 杀/分钟估算；若跑图效率只有 3 杀/分钟，所有小时数 ×1.67。');
console.log('  件数是比掉率更强的杠杆——套装件数 n 的凑齐期望约按 n·H(n) 增长：');
console.log('  5 件 ≈ 11.4 个单位、6 件 ≈ 14.7、7 件 ≈ 18.2。想拉长周期，先加件数，别一味压掉率。');

// ══════════════════════════════════════════════════════════════
h('七 · 一件天品长什么样（3 阶）');
const rng = mulberry32(99);
for (const slot of ['weapon', 'chest', 'charm']) {
  console.log('  ' + itemText(rollItem(rng, { slot, level: 3, rarityKey: 'tian' })));
}
console.log('  ' + itemText(rollSetItem(rng, { setKey: 'heifeng', slot: 'weapon', level: 3, rarityKey: 'tian' })));
console.log();
