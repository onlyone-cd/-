// ══════════════════════════════════════════════════════════════
//  分光剑影 · 文字版界面
//  数值层完全复用 ../src/（同一份 data/hero/item/combat），
//  这里只负责：指令解析、逐条战报播报、界面渲染
// ══════════════════════════════════════════════════════════════

import {
  SLOTS, SLOT_BY_KEY, SLOT_KEYS, RARITIES, AFFIXES, SET_BY_KEY,
  MOBS, DROP, ATK_INTERVAL, MOB_HP_SCALE, REALMS,
} from '../src/data.mjs';
import { Hero } from '../src/hero.mjs';
import { rollItem, dropItem, mulberry32, itemPower } from '../src/item.mjs';
import { setsAtLevel } from '../src/loot.mjs';

// ── 常量 ──────────────────────────────────────────────────────
const MOB_INTERVAL = { normal: 1.15, elite: 1.05, boss: 0.95 };
const RAR_IDX = Object.fromEntries(RARITIES.map((r, i) => [r.key, i]));
const SAVE_KEY = 'fxjy_save_v1';
const LOG_MAX = 260;

// ── 战报文词：文字 MUD 的手感全在这里，别只用一句话反复念 ──
const pick = a => a[Math.floor(Math.random() * a.length)];

const WINDUP = ['你抢步上前，一剑', '你沉肩蓄势，横剑', '你脚下错步，反手', '你提气追身，长剑',
  '你侧身让过锋芒，就势', '你腕间一转，剑锋'];
const VERB = ['斩', '劈', '挑', '刺', '撩', '削', '扫', '点', '抹', '截'];
const CRIT = [
  ['剑光暴涨，正中要害！', '受创'], ['一线寒芒贯入破绽，', '结结实实吃了'],
  ['你算准它换气的空隙，', '被撕开一道口子，损'], ['剑势陡然加沉，', '闷声退了半步，折损'],
];
const MISS = ['剑锋擦过衣角，你扑了个空，', '对手一矮身，剑走偏锋，', '这一剑递得太急，被轻轻带开，',
  '它退得快，你的剑只削下一片布角，'];
const DODGE = ['欺身一记反击，你侧步避过。', '这一下来得凶险，你堪堪卸开。',
  '扑得极快，你斜身滑开半步。', '抢攻一手，被你就势带偏。'];
const MOBHIT = ['一记重手砸来', '贴身撞进你怀里', '反手扫中你的肩', '趁你收势未稳，抢攻一手'];
const FINISH = ['闷哼一声，颓然倒地。', '踉跄两步，扑倒在地。', '喉咙里咯咯作响，再也站不起来。',
  '身子一软，瘫了下去。'];

// 血量分档：跨档时插一句，长战斗才不至于全是流水账
function moodOf(r) {
  if (r <= 0.15) return '已站不稳脚步，只余招架之力。';
  if (r <= 0.30) return '气息紊乱，手上慢了半拍。';
  if (r <= 0.50) return '已露败象，开始往后退。';
  if (r <= 0.75) return '吃了些亏，动作谨慎起来。';
  if (r <= 0.95) return '仍是硬撑，不肯退。';
  return '';
}

// ── 状态 ──────────────────────────────────────────────────────
let hero = new Hero(0);
let rng = mulberry32(Date.now() & 0x7fffffff);
let kills = 0;
let merit = 0;          // 修为
let busy = false;       // 战斗中锁输入
let speed = 1;          // 1 / 2 / 4
let uid = 1;

// ── DOM ───────────────────────────────────────────────────────
const $ = id => document.getElementById(id);
const elLog = $('log');
const elGrid = $('slotGrid');
const elStats = $('statList');
const elBag = $('bagList');
const elCmd = $('cmd');

const sleep = ms => new Promise(r => setTimeout(r, ms / speed));

// ══════════════════════════════════════════════════════════════
//  渲染
// ══════════════════════════════════════════════════════════════
function iconFor(it) {
  const i = RAR_IDX[it.rarity] ?? 0;
  const v = i <= 1 ? 1 : i <= 3 ? 2 : 3;
  return `./assets/icon/${it.slot}/${v}.png`;
}

function pct(v) { return (v * 100).toFixed(v < 0.1 ? 1 : 0) + '%'; }

function baseText(it) {
  return Object.entries(it.base).map(([k, v]) => {
    if (k === 'atk') return `攻 +${v}`;
    if (k === 'hp') return `血 +${v}`;
    if (k === 'def') return `防 +${v}`;
    if (k === 'spell') return `术 +${v}`;
    if (k === 'dodge') return `闪 +${pct(v)}`;
    if (k === 'pierce') return `破 +${pct(v)}`;
    return `${k} +${v}`;
  }).join('　');
}

function affixText(it) {
  return it.affixes.map(({ key, value }) => {
    const a = AFFIXES[key];
    return `<span class="pill">${a.name}${a.pct ? '+' + pct(value) : '+' + value}</span>`;
  }).join(' ');
}

function itemFull(it) {
  const setTag = it.set ? `<span class="pill">${it.name}</span> ` : '';
  return `${setTag}<span class="r-${it.rarity}">${it.rarityName}·${SLOT_BY_KEY[it.slot].name}</span>`
    + `　<span class="l-hint">${baseText(it)}</span>`
    + (it.affixes.length ? `<br>　　${affixText(it)}` : '');
}

function renderGrid() {
  elGrid.innerHTML = '';
  for (const k of SLOT_KEYS) {
    const it = hero.slots[k];
    const s = SLOT_BY_KEY[k];
    const d = document.createElement('div');
    d.className = 'cell' + (it ? ` filled r-${it.rarity}` : ' empty');
    d.dataset.label = s.name;
    d.title = it ? `${it.rarityName}·${s.name}` : s.name + '（空）';
    if (it) {
      d.innerHTML = `<img src="${iconFor(it)}" alt=""><span class="nm r-${it.rarity}">${s.name}</span>`;
    } else {
      d.innerHTML = `<span class="ph">${s.name}</span>`;
    }
    d.onclick = () => { if (!busy) showSlot(k); };
    elGrid.appendChild(d);
  }
  $('fillHint').textContent = `${hero.equippedList().length} / 12`;
}

function renderStats() {
  const st = hero.stats();
  $('realm').textContent = REALMS[Math.min(hero.realm, REALMS.length - 1)];
  $('qAtk').textContent = st.atk;
  $('qDef').textContent = st.def;
  $('qSpd').textContent = st.atkspd.toFixed(2);

  const rows = [
    ['气血', st.maxHp],
    ['攻击', st.atk],
    ['防御', st.def],
    ['术法', st.spell],
    ['命中', pct(st.hit)],
    ['暴击', pct(st.crit)],
    ['暴伤', '+' + pct(st.critdmg)],
    ['闪避', pct(st.dodge)],
    ['攻速', st.atkspd.toFixed(2)],
    ['破法', pct(st.pierce)],
    ['吸血', st.lifesteal],
    ['减伤', pct(st.dr)],
  ];
  elStats.innerHTML = rows.map(([k, v]) =>
    `<div class="row"><span class="k">${k}</span><span class="v">${v}</span></div>`).join('');

  const sets = hero.setStatus().filter(s => s.active.length);
  const reso = st.resonance;
  const bits = [];
  for (const s of sets) bits.push(`${s.name}${s.active[s.active.length - 1]}件`);
  for (const r of reso) bits.push(r);
  $('setHint').textContent = bits.length ? bits.join(' · ') : '无套装 / 共鸣';
}

function renderBag() {
  $('bagHint').textContent = `${hero.bag.length} 件`;
  if (!hero.bag.length) {
    elBag.innerHTML = '<div class="empty">囊中空空</div>';
    return;
  }
  elBag.innerHTML = hero.bag.map((it, i) =>
    `<div class="it" data-i="${i}"><span class="idx">${i + 1}</span><span class="d r-${it.rarity}">`
    + `${it.set ? it.name : it.rarityName + '·' + SLOT_BY_KEY[it.slot].name}</span>`
    + `<span class="l-hint">战 ${Math.round(itemPower(it))}</span></div>`).join('');
  elBag.querySelectorAll('.it').forEach(n => {
    n.onclick = () => { if (!busy) cmdEquip(+n.dataset.i); };
  });
}

function setHp(cur, max) {
  const r = Math.max(0, Math.min(1, cur / max));
  $('hpFill').style.width = (r * 100).toFixed(1) + '%';
  $('hpText').textContent = `${Math.max(0, Math.round(cur))} / ${Math.round(max)}`;
}

function renderAll() {
  const st = hero.stats();
  renderGrid(); renderStats(); renderBag();
  setHp(st.maxHp, st.maxHp);
  save();
}

// ══════════════════════════════════════════════════════════════
//  战报
// ══════════════════════════════════════════════════════════════
function put(html, cls = 'l-sys') {
  const p = document.createElement('p');
  p.className = cls;
  p.innerHTML = html;
  elLog.appendChild(p);
  while (elLog.children.length > LOG_MAX) elLog.removeChild(elLog.firstChild);
  elLog.scrollTop = elLog.scrollHeight;
}

function head(text) { put(text, 'l-head'); }

// ══════════════════════════════════════════════════════════════
//  战斗
// ══════════════════════════════════════════════════════════════

// 把一场战斗推演成事件序列，再逐条播报
function simulate(mobKey) {
  const st = hero.stats();
  const raw = MOBS[mobKey];
  const mob = { ...raw, hp: Math.round(raw.hp * MOB_HP_SCALE) };
  const pInt = ATK_INTERVAL / Math.max(0.3, st.atkspd);
  const mInt = MOB_INTERVAL[mob.tier] || 1.15;

  let hp = st.maxHp;
  let mobHp = mob.hp;
  let t = 0, nextP = 0, nextM = 0.5;
  const ev = [];

  while (t < 300) {
    if (nextP <= nextM) {
      t = nextP; nextP += pInt;
      // 玩家出手
      if (rng() >= Math.min(1, Math.max(0.05, st.hit))) {
        ev.push({ k: 'miss', t, hp, mobHp });
      } else {
        const effDef = mob.def * (1 - st.pierce);
        const delta = st.atk + st.spell - effDef;
        let dmg = delta <= 0 ? 1 : Math.floor(delta * st.spellMult);
        const crit = rng() < Math.min(0.75, Math.max(0, st.crit));
        if (crit) dmg = Math.floor(dmg * (1.5 + st.critdmg));
        mobHp -= dmg;
        if (st.lifesteal > 0) hp = Math.min(st.maxHp, hp + st.lifesteal);
        ev.push({ k: crit ? 'crit' : 'hit', t, hp, mobHp, dmg });
      }
      if (mobHp <= 0) { ev.push({ k: 'win', t, hp, mobHp: 0 }); break; }
    } else {
      t = nextM; nextM += mInt;
      if (rng() < st.dodge) {
        ev.push({ k: 'dodge', t, hp, mobHp });
      } else {
        const rawDmg = Math.max(1, Math.floor(mob.atk - st.def * 0.5));
        const dmg = Math.max(1, Math.floor(rawDmg * (1 - st.dr)));
        hp -= dmg;
        ev.push({ k: 'hurt', t, hp, mobHp, dmg });
        if (hp <= 0) { ev.push({ k: 'lose', t, hp: 0, mobHp }); break; }
      }
    }
  }
  return { ev, mob, st };
}

async function doFight(mobKey) {
  const raw = MOBS[mobKey];
  if (!raw) { put(`没有「${mobKey}」这一号对手。打「怪」看看有什么。`); return; }
  if (raw.lvl > hero.realm + 3) {
    put(`【${raw.name}】已是你眼下难以企及的对手。先去历练一番。`);
    return;
  }

  busy = true;
  clearShortcuts(true);
  const { ev, mob, st } = simulate(mobKey);
  const tierName = { normal: '寻常', elite: '精英', boss: '头目' }[mob.tier];

  head(`—— 遭遇 ${tierName} · ${mob.name}（${mob.hp} 气血）——`);
  await sleep(220);

  let lastHp = st.maxHp;
  let lastMood = '';
  for (const e of ev) {
    const n = mob.name;
    switch (e.k) {
      case 'hit':
        put(`${pick(WINDUP)}${pick(VERB)}向【${n}】，造成 <em>${e.dmg}</em> 点伤害。`, 'l-you');
        break;
      case 'crit': {
        const c = pick(CRIT);
        put(`${c[0]}【${n}】${c[1]} <em>${e.dmg}</em> 点！`, 'l-crit');
        break;
      }
      case 'miss':
        put(`${pick(MISS)}未能触及【${n}】。`, 'l-miss');
        break;
      case 'dodge':
        put(`【${n}】${pick(DODGE)}`, 'l-dodge');
        break;
      case 'hurt':
        put(`【${n}】${pick(MOBHIT)}，你气血 <em>-${e.dmg}</em>。`, 'l-mob');
        break;
      case 'win':
        put(`【${n}】${pick(FINISH)}（历时 ${e.t.toFixed(1)} 秒）`, 'l-win');
        break;
      case 'lose':
        put(`你气血翻涌，视线发黑——败了。（历时 ${e.t.toFixed(1)} 秒）`, 'l-lose');
        break;
    }
    // 血量跨档时插一句战况，让长战斗有节奏
    if (e.mobHp > 0 && mob.hp > 0) {
      const mood = moodOf(e.mobHp / mob.hp);
      if (mood && mood !== lastMood) {
        lastMood = mood;
        put(`　<span class="l-hint">【${n}】${mood}</span>`, 'l-hint');
      }
    }
    if (e.hp !== lastHp || e.k === 'win' || e.k === 'lose') {
      setHp(e.hp, st.maxHp);
      lastHp = e.hp;
    }
    await sleep(e.k === 'win' || e.k === 'lose' ? 200 : 145);
  }

  const won = ev[ev.length - 1].k === 'win';

  if (won) {
    kills++;
    const prevRealm = hero.realm;
    merit += mob.lvl;
    await settleLoot(mob, raw);
    tryBreakthrough(prevRealm);
  } else {
    put('你退回原处运功调息，片刻后气血回复如初。', 'l-hint');
    await sleep(200);
    setHp(st.maxHp, st.maxHp);
  }

  busy = false;
  clearShortcuts(false);
  renderAll();
}

// ── 掉落结算 ──────────────────────────────────────────────────
async function settleLoot(mob, raw) {
  const rate = DROP.rate[mob.tier] ?? DROP.rate.normal;
  if (rng() >= rate) {
    put('四下寂寂，并无所得。', 'l-hint');
    return;
  }
  const level = Math.min(7, Math.max(1, mob.lvl));
  const table = DROP.rarityTable[level];
  const it = dropItem(rng, {
    level, rarityTable: table, setShare: 0.55, setsAtLevel: setsAtLevel(level),
  });
  await sleep(240);

  const cur = hero.slots[it.slot];
  const better = !cur || itemPower(it) > itemPower(cur);
  const name = it.set ? it.name : `${it.rarityName}·${SLOT_BY_KEY[it.slot].name}`;

  put(`▶ 拾得 <span class="r-${it.rarity}">${name}</span>`, 'l-drop');
  put(`　${baseText(it)}${it.affixes.length ? '　' + affixText(it) : ''}`, 'l-hint');

  if (better) {
    hero.bag.push(it);
    put(`　<span class="gain">较你身上的为佳</span>，已放入囊中（装 ${hero.bag.length}）。`, 'l-hint');
  } else {
    hero.bag.push(it);
    put(`　不如身上这件，先收进囊中。`, 'l-hint');
  }
}

// ── 突破 ──────────────────────────────────────────────────────
function needMerit(realm) { return (realm + 1) * 12; }

function tryBreakthrough(prevRealm) {
  while (hero.realm < REALMS.length - 1 && merit >= needMerit(hero.realm)) {
    merit -= needMerit(hero.realm);
    hero.realm++;
    put(`◆ 修为精进，境界提升至【${REALMS[hero.realm]}】！`, 'l-win');
  }
  if (hero.realm > prevRealm) {
    const st = hero.stats();
    setHp(st.maxHp, st.maxHp);
  }
}

// ══════════════════════════════════════════════════════════════
//  指令
// ══════════════════════════════════════════════════════════════
function showSlot(k) {
  const s = SLOT_BY_KEY[k];
  const it = hero.slots[k];
  if (!it) { put(`【${s.name}】空无一物。`, 'l-hint'); return; }
  put(`【${s.name}】${itemFull(it)}`, 'l-you');
}

function cmdEquip(i) {
  const it = hero.bag[i];
  if (!it) { put('囊中没有这一件。', 'l-hint'); return; }
  const old = hero.equip(it);
  hero.bag.splice(i, 1);
  if (old) hero.bag.push(old);
  const name = it.set ? it.name : `${it.rarityName}·${SLOT_BY_KEY[it.slot].name}`;
  put(`你换上 <span class="r-${it.rarity}">${name}</span>。`, 'l-you');
  if (old) put(`　换下的旧物已收入囊中。`, 'l-hint');
  renderAll();
}

function cmdUnequip(k) {
  const it = hero.unequip(k);
  if (!it) { put('那个部位本就空着。', 'l-hint'); return; }
  hero.bag.push(it);
  put(`你卸下【${SLOT_BY_KEY[k].name}】。`, 'l-you');
  renderAll();
}

function nameToSlot(s) {
  return SLOT_KEYS.find(k => k === s || SLOT_BY_KEY[k].name === s) || null;
}

function listMobs() {
  head('—— 可寻的对手 ——');
  const rows = Object.entries(MOBS)
    .filter(([, m]) => m.lvl <= hero.realm + 3)
    .sort((a, b) => a[1].lvl - b[1].lvl);
  const tierTxt = { normal: '寻常', elite: '精英', boss: '头目' };
  for (const [k, m] of rows) {
    put(`　<span class="l-hint">${tierTxt[m.tier]}</span> ${m.name}`
      + `　<span class="l-hint">${m.lvl} 阶 · ${Math.round(m.hp * MOB_HP_SCALE)} 气血 · 攻 ${m.atk}</span>`
      + `　<span class="l-hint">〔打 ${m.name}〕</span>`, 'l-you');
  }
  put('　打不过就先去打弱的。境界上来，能碰的对手自然多。', 'l-hint');
}

function help() {
  head('—— 指 令 ——');
  const list = [
    ['打 &lt;对手&gt;', '与对手交手一场，如 打 泼皮'],
    ['连打 &lt;次数&gt; &lt;对手&gt;', '连打多场，如 连打 5 泼皮'],
    ['怪', '列出眼下的对手'],
    ['看 &lt;部位&gt;', '查看身上某件，如 看 武器'],
    ['装 &lt;编号&gt;', '装上囊中某件，如 装 1'],
    ['卸 &lt;部位&gt;', '卸下某件，如 卸 手套'],
    ['背包', '列出囊中所有'],
    ['状态', '查看全部属性'],
    ['重来', '清空存档重新开始'],
  ];
  for (const [a, b] of list) put(`　<code>${a}</code>　<span class="l-hint">${b}</span>`, 'l-you');
  put('　也可以直接点右侧的装备格与囊中物件。', 'l-hint');
}

async function run(input) {
  const s = input.trim();
  if (!s) return;
  if (busy) { put('此刻正交手，无暇他顾。', 'l-hint'); return; }

  put(`<span class="l-hint">&gt; ${s}</span>`, 'l-hint');
  const [a, ...rest] = s.split(/\s+/);
  const tail = rest.join(' ');

  switch (a) {
    case '打': case '攻': case 'k':
      if (!tail) { listMobs(); return; }
      await doFight(resolveMob(tail));
      return;
    case '连打': case '连': {
      const n = parseInt(rest[0], 10);
      const name = rest.slice(1).join(' ');
      if (!n || !name) { put('用法：连打 5 泼皮', 'l-hint'); return; }
      const key = resolveMob(name);
      if (!MOBS[key]) { put(`没有「${name}」这一号对手。`, 'l-hint'); return; }
      for (let i = 0; i < Math.min(n, 30); i++) {
        if (MOBS[key].lvl > hero.realm + 3) break;
        await doFight(key);
        if (hero.stats().maxHp <= 0) break;
        await sleep(120);
      }
      return;
    }
    case '怪': case '对手': case 'ls':
      listMobs(); return;
    case '看': case '查': {
      const k = nameToSlot(tail);
      if (k) { showSlot(k); return; }
      const i = parseInt(tail, 10);
      if (i > 0 && hero.bag[i - 1]) {
        put(itemFull(hero.bag[i - 1]), 'l-you');
        put(`　<span class="l-hint">装 ${i} 可换上</span>`, 'l-hint');
        return;
      }
      put('看什么？可用部位名或囊中编号，如 看 武器 / 看 1', 'l-hint');
      return;
    }
    case '装': case '穿': {
      const i = parseInt(tail, 10);
      if (i > 0) { cmdEquip(i - 1); return; }
      put('用法：装 1（编号见右侧囊中）', 'l-hint');
      return;
    }
    case '卸': {
      const k = nameToSlot(tail);
      if (k) { cmdUnequip(k); return; }
      put('用法：卸 手套', 'l-hint');
      return;
    }
    case '背包': case '囊': case 'i':
      renderBag(); put(`囊中 ${hero.bag.length} 件，点右侧可装。`, 'l-hint'); return;
    case '状态': case '属性':
      printStatus(); return;
    case '帮': case '帮助': case '?': case 'h':
      help(); return;
    case '重来':
      if (confirm('清空存档，重新开始？')) { localStorage.removeItem(SAVE_KEY); newGame(); }
      return;
    default:
      put(`不明白「${a}」是什么意思。打「帮」看看。`, 'l-hint');
  }
}

function resolveMob(name) {
  if (MOBS[name]) return name;
  const hit = Object.entries(MOBS).find(([k, m]) => m.name === name || m.name.includes(name));
  return hit ? hit[0] : null;
}

function printStatus() {
  const st = hero.stats();
  head(`—— ${REALMS[hero.realm]} · 修为 ${merit} / ${hero.realm < 6 ? needMerit(hero.realm) : '—'} ——`);
  put(`　气血 ${st.maxHp}　攻击 ${st.atk}　防御 ${st.def}　术法 ${st.spell}`, 'l-you');
  put(`　命中 ${pct(st.hit)}　暴击 ${pct(st.crit)}　暴伤 +${pct(st.critdmg)}　闪避 ${pct(st.dodge)}`, 'l-you');
  put(`　攻速 ${st.atkspd.toFixed(2)}　破法 ${pct(st.pierce)}　吸血 ${st.lifesteal}　减伤 ${pct(st.dr)}`, 'l-you');
  put(`　已着 ${st.filled} 件　斩敌 ${kills}　囊中 ${hero.bag.length} 件`, 'l-hint');
  const sets = hero.setStatus().filter(s => s.count >= 2);
  for (const s of sets) {
    const def = SET_BY_KEY[s.key];
    const tier = s.active.map(n => `${n}件：${def['b' + n + 'd'] || '—'}`).join('　');
    put(`　<span class="gain">${s.name}（${s.count} 件）</span>　<span class="l-hint">${tier}</span>`, 'l-hint');
    if (s.count < 5) {
      const next = [2, 4, 5].find(n => n > s.count);
      if (next) put(`　<span class="l-hint">再凑 ${next - s.count} 件可启 ${next} 件效果</span>`, 'l-hint');
    }
  }
  if (st.resonance.length) put(`　<span class="gain">共鸣</span>　${st.resonance.join('、')}`, 'l-hint');
}

// ══════════════════════════════════════════════════════════════
//  存档
// ══════════════════════════════════════════════════════════════
function save() {
  try {
    localStorage.setItem(SAVE_KEY, JSON.stringify({
      realm: hero.realm, slots: hero.slots, bag: hero.bag,
      merit, kills,
    }));
  } catch (e) { /* 容量超了就算了 */ }
}

function load() {
  try {
    const raw = localStorage.getItem(SAVE_KEY);
    if (!raw) return false;
    const d = JSON.parse(raw);
    hero = new Hero(d.realm || 0);
    for (const k of SLOT_KEYS) hero.slots[k] = d.slots?.[k] || null;
    hero.bag = d.bag || [];
    merit = d.merit || 0;
    kills = d.kills || 0;
    return true;
  } catch (e) { return false; }
}

// ══════════════════════════════════════════════════════════════
//  开局
// ══════════════════════════════════════════════════════════════
function newGame() {
  hero = new Hero(0);
  merit = 0; kills = 0;
  rng = mulberry32(Date.now() & 0x7fffffff);

  // 新手行装：8 件凡品（0 词条），够打泼皮，不白送强度
  const starter = ['weapon', 'chest', 'legs', 'head', 'feet', 'hands', 'waist', 'wrist'];
  for (const slot of starter) hero.equip(rollItem(rng, { slot, level: 1, rarityKey: 'fan' }));

  elLog.innerHTML = '';
  head('—— 黑 风 寨 ——');
  put('山寨口的风带着血腥味。你提剑而立，身上的行装是师父留下的旧物。', 'l-hint');
  put('先拿欺软怕硬的泼皮试试手：<code>打 泼皮</code>。打不过就 <code>连打</code> 练几场。', 'l-hint');
  put('不熟悉操作就打 <code>帮</code>。', 'l-hint');
  renderAll();
}

// ── 快捷键 ────────────────────────────────────────────────────
function clearShortcuts(lock) {
  document.querySelectorAll('.shortcuts button').forEach(b => {
    b.disabled = lock;
    b.style.opacity = lock ? .4 : 1;
  });
  elCmd.disabled = lock;
  $('btnRun').disabled = lock;
}

function bindShortcuts() {
  const box = $('shortcuts');
  const refresh = () => {
    const items = [
      ['打 泼皮', '打泼皮'],
      ['打 野狗', '打野狗'],
      ['打 山贼', '打山贼'],
      ['连打 5 泼皮', '连打泼皮'],
      ['怪', '对手'],
      ['状态', '状态'],
      ['背包', '囊'],
      ['帮', '帮 助'],
    ];
    box.innerHTML = items.map(([c, t]) => `<button data-cmd="${c}">${t}</button>`).join('');
    box.querySelectorAll('button').forEach(b => {
      b.onclick = () => { if (!busy) run(b.dataset.cmd); };
    });
  };
  refresh();
}

function boot() {
  bindShortcuts();
  if (!load()) newGame();
  else {
    elLog.innerHTML = '';
    head('—— 续 前 缘 ——');
    put(`你回到山寨口。境界【${REALMS[hero.realm]}】，已着 ${hero.equippedList().length} 件，囊中 ${hero.bag.length} 件。`, 'l-hint');
    put('打 <code>怪</code> 看看有什么对手。', 'l-hint');
    renderAll();
  }

  elCmd.addEventListener('keydown', e => {
    if (e.key === 'Enter') { const v = elCmd.value; elCmd.value = ''; run(v); }
  });
  $('btnRun').onclick = () => { const v = elCmd.value; elCmd.value = ''; run(v); };
  $('btnClear').onclick = () => { elLog.innerHTML = ''; };
  $('btnSpeed').onclick = () => {
    speed = speed === 1 ? 2 : speed === 2 ? 4 : 1;
    $('btnSpeed').textContent = speed === 1 ? '常速' : speed === 2 ? '二倍' : '四倍';
  };
  elCmd.focus();

  // 便于演示与自测：?go=打 泼皮 启动即执行
  const q = new URLSearchParams(location.search).get('go');
  if (q) setTimeout(() => run(q), 400);
}

boot();
