// 战斗推演：按 v1.2 §7 的运算顺序，事件驱动（不算每一帧）
import { ATK_INTERVAL, MOB_HP_SCALE } from './data.mjs';

const MOB_INTERVAL = { normal: 1.15, elite: 1.05, boss: 0.95 };
const scaled = mob => ({ ...mob, hp: Math.round(mob.hp * MOB_HP_SCALE) });

// 玩家打怪一次
function playerHit(rng, st, mob, out) {
  const hitRate = Math.min(1, Math.max(0.05, st.hit));
  if (rng() >= hitRate) { out.miss++; return 0; }
  const effDef = mob.def * (1 - st.pierce);
  const delta = st.atk + st.spell - effDef;
  let dmg = delta <= 0 ? 1 : Math.floor(delta * st.spellMult);
  const critRate = Math.min(0.75, Math.max(0, st.crit));
  if (rng() < critRate) { dmg = Math.floor(dmg * (1.5 + st.critdmg)); out.crit++; }
  out.hits++;
  out.dmg += dmg;
  return dmg;
}

// 怪打玩家一次
function mobHit(rng, st, mob, out) {
  if (rng() < st.dodge) { out.dodged++; return 0; }
  const raw = Math.max(1, Math.floor(mob.atk - st.def * 0.5));
  const dmg = Math.max(1, Math.floor(raw * (1 - st.dr)));
  out.taken += dmg;
  return dmg;
}

/**
 * 打一场。返回 TTK、剩余血量、胜率由外层多场统计。
 * interval 默认取玩家攻速换算的间隔。
 */
export function fight(heroStats, mobRaw, rng, opts = {}) {
  const mob = scaled(mobRaw);
  const st = heroStats;
  const pInt = ATK_INTERVAL / Math.max(0.3, st.atkspd);
  const mInt = MOB_INTERVAL[mob.tier] || 1.15;
  let hp = st.maxHp;
  let mobHp = mob.hp;
  let t = 0;
  const out = { hits: 0, crit: 0, miss: 0, dodged: 0, dmg: 0, taken: 0 };
  let nextP = 0;
  let nextM = 0.5;
  const limit = opts.timeLimit || 180;

  while (t < limit) {
    if (nextP <= nextM) {
      t = nextP;
      nextP += pInt;
      mobHp -= playerHit(rng, st, mob, out);
      if (st.lifesteal > 0) hp = Math.min(st.maxHp, hp + st.lifesteal);
      if (mobHp <= 0) {
        return { win: true, ttk: t, hpLeft: hp / st.maxHp, ...out };
      }
    } else {
      t = nextM;
      nextM += mInt;
      hp -= mobHit(rng, st, mob, out);
      if (hp <= 0) {
        return { win: false, ttk: t, hpLeft: 0, ...out };
      }
    }
  }
  return { win: false, ttk: limit, hpLeft: hp / st.maxHp, ...out };
}

// 多场统计：胜率、中位 TTK、平均承受伤害
export function fightN(heroStats, mob, rng, n = 400) {
  const res = [];
  for (let i = 0; i < n; i++) res.push(fight(heroStats, mob, rng));
  const win = res.filter(r => r.win);
  const ttks = win.map(r => r.ttk).sort((a, b) => a - b);
  const mid = ttks.length ? ttks[Math.floor(ttks.length / 2)] : NaN;
  const taken = res.reduce((s, r) => s + r.taken, 0) / n;
  const hpLeft = win.length ? win.reduce((s, r) => s + r.hpLeft, 0) / win.length : 0;
  const critRate = win.length
    ? win.reduce((s, r) => s + (r.hits ? r.crit / r.hits : 0), 0) / win.length : 0;
  return {
    winRate: win.length / n,
    ttk: mid,
    ttkMin: ttks[0] || NaN,
    ttkMax: ttks[ttks.length - 1] || NaN,
    taken, hpLeft, critRate,
    dps: win.length ? (mob.hp * MOB_HP_SCALE) / mid : 0,
  };
}
