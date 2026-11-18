// 角色：12 个部位、属性汇总、套装与共鸣
import {
  SLOT_KEYS, AFFIXES, SETS, SET_BY_KEY, RESONANCE,
  PLAYER_BASE, PLAYER_GROWTH, REALMS,
} from './data.mjs';
import { itemPower } from './item.mjs';

// 词条合计的上限（v1.2 §6.2）。套装与共鸣不在此列，可以越过上限——
// 这是 12 部位下防止"配装趋同"的唯一有效杠杆
export const CAP = {
  hit: 0.20, crit: 0.20, critdmg: 0.60, dodge: 0.20, anti_crit: 0.18,
  atkspd: 0.45, movespd: 0.22, pierce: 0.85, lifesteal: 12,
  atk_pct: 0.60, hp_pct: 0.70, def_pct: 0.60,
  atk_flat: 120, hp_flat: 800, def_flat: 120, spell_flat: 150,
};

export class Hero {
  constructor(realm = 0) {
    this.realm = realm;
    this.slots = Object.fromEntries(SLOT_KEYS.map(k => [k, null]));
    this.bag = [];
  }

  get level() { return this.realm + 1; }

  equip(item) {
    const old = this.slots[item.slot];
    this.slots[item.slot] = item;
    return old;
  }

  unequip(slot) {
    const it = this.slots[slot];
    this.slots[slot] = null;
    return it;
  }

  // 按评分自动换装：只有更强才穿
  tryEquip(item) {
    const cur = this.slots[item.slot];
    if (!cur || itemPower(item) > itemPower(cur)) {
      this.slots[item.slot] = item;
      if (cur) this.bag.push(cur);
      return true;
    }
    this.bag.push(item);
    return false;
  }

  equippedList() { return SLOT_KEYS.map(k => this.slots[k]).filter(Boolean); }

  // ── 套装生效情况 ────────────────────────────────────────────
  setStatus() {
    const count = {};
    for (const it of this.equippedList()) {
      if (it.set) count[it.set] = (count[it.set] || 0) + 1;
    }
    const out = [];
    for (const [key, n] of Object.entries(count)) {
      const s = SET_BY_KEY[key];
      const active = [];
      if (n >= 2) active.push(2);
      if (n >= 4) active.push(4);
      if (n >= 5) active.push(5);
      out.push({ key, name: s.name, count: n, active });
    }
    return out.sort((a, b) => b.count - a.count);
  }

  // ── 词缀共鸣 ────────────────────────────────────────────────
  resonanceStatus() {
    const hits = {};
    for (const it of this.equippedList()) {
      const seen = new Set(it.affixes.map(a => a.key));
      for (const k of seen) {
        if (RESONANCE[k]) hits[k] = (hits[k] || 0) + 1;
      }
    }
    return Object.entries(hits)
      .filter(([k, n]) => n >= RESONANCE[k].need)
      .map(([k]) => k);
  }

  // ── 最终属性 ────────────────────────────────────────────────
  stats() {
    const b = PLAYER_BASE;
    const g = PLAYER_GROWTH;
    const flat = { atk: b.atk + g.atk * this.realm, hp: b.hp + g.hp * this.realm,
                   def: b.def + g.def * this.realm, spell: b.spell + g.spell * this.realm };
    const pct = { atk: 0, hp: 0, def: 0 };
    const raw = { hit: b.hit - 0.90, crit: b.crit - 0.05, critdmg: b.critdmg - 0.50,
                  dodge: b.dodge - 0.03, anti_crit: 0, atkspd: 0, movespd: 0,
                  pierce: 0, lifesteal: 0, dr: 0, spell_mult: 0 };

    // 1) 装备本体 + 词条
    for (const it of this.equippedList()) {
      for (const [k, v] of Object.entries(it.base)) {
        if (k === 'atk' || k === 'hp' || k === 'def' || k === 'spell') flat[k] += v;
        else if (k === 'dodge') raw.dodge += v;
        else if (k === 'pierce') raw.pierce += v;
      }
      for (const { key, value } of it.affixes) {
        switch (key) {
          case 'atk_flat': flat.atk += value; break;
          case 'hp_flat': flat.hp += value; break;
          case 'def_flat': flat.def += value; break;
          case 'spell_flat': flat.spell += value; break;
          case 'atk_pct': pct.atk += value; break;
          case 'hp_pct': pct.hp += value; break;
          case 'def_pct': pct.def += value; break;
          default: raw[key] = (raw[key] || 0) + value; break;
        }
      }
    }

    // 2) 词条合计钳位（套装/共鸣之后才加，不受此限）
    for (const [k, cap] of Object.entries(CAP)) {
      if (k === 'atk_pct' && pct.atk > cap) pct.atk = cap;
      if (k === 'hp_pct' && pct.hp > cap) pct.hp = cap;
      if (k === 'def_pct' && pct.def > cap) pct.def = cap;
      if (raw[k] !== undefined && raw[k] > cap) raw[k] = cap;
      if (k === 'atk_flat' && flat.atk > 9999) { /* 额外钳位不必要 */ }
    }

    const bonus = { atk_pct: 0, hp_pct: 0, def_pct: 0, dr: 0, spell_mult: 0 };
    const bonusRaw = { hit: 0, crit: 0, critdmg: 0, dodge: 0, anti_crit: 0,
                       atkspd: 0, movespd: 0, pierce: 0, lifesteal: 0 };
    const bonusFlat = { atk: 0, hp: 0, def: 0, spell: 0 };

    const apply = (eff) => {
      for (const [k, v] of Object.entries(eff || {})) {
        if (k in bonus) bonus[k] += v;
        else if (k in bonusRaw) bonusRaw[k] += v;
        else if (k in bonusFlat) bonusFlat[k] += v;
      }
    };

    // 3) 套装
    const setBonusActive = [];
    for (const s of this.setStatus()) {
      const def = SET_BY_KEY[s.key];
      for (const n of s.active) {
        apply(def['b' + n]);
        setBonusActive.push(`${def.name}${n}件`);
      }
    }

    // 4) 共鸣
    const reso = this.resonanceStatus();
    for (const k of reso) apply(RESONANCE[k].effect);

    const totalPct = {
      atk: pct.atk + bonus.atk_pct,
      hp: pct.hp + bonus.hp_pct,
      def: pct.def + bonus.def_pct,
    };

    return {
      maxHp: Math.round((flat.hp + bonusFlat.hp) * (1 + totalPct.hp)),
      atk: Math.round((flat.atk + bonusFlat.atk) * (1 + totalPct.atk) * 100) / 100,
      def: Math.round((flat.def + bonusFlat.def) * (1 + totalPct.def) * 100) / 100,
      spell: Math.round((flat.spell + bonusFlat.spell) * 100) / 100,
      hit: Math.min(1, b.hit + raw.hit + bonusRaw.hit),
      crit: Math.max(0, b.crit + raw.crit + bonusRaw.crit),
      critdmg: b.critdmg + raw.critdmg + bonusRaw.critdmg,
      dodge: Math.min(0.60, b.dodge + raw.dodge + bonusRaw.dodge),
      anti_crit: b.anti_crit + raw.anti_crit + bonusRaw.anti_crit,
      atkspd: b.atkspd + raw.atkspd + bonusRaw.atkspd,
      movespd: b.movespd + raw.movespd + bonusRaw.movespd,
      pierce: Math.min(0.85, b.pierce + raw.pierce + bonusRaw.pierce),
      lifesteal: raw.lifesteal + bonusRaw.lifesteal,
      dr: Math.min(0.75, bonus.dr),
      spellMult: 1 + bonus.spell_mult,
      realmName: REALMS[Math.min(this.realm, REALMS.length - 1)],
      sets: setBonusActive,
      resonance: reso.map(k => RESONANCE[k].name),
      filled: this.equippedList().length,
    };
  }
}
