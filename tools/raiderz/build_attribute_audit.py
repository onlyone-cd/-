"""读取指定美服包，输出属性统计、原字段与来源关系。"""

import argparse
import csv
import hashlib
import json
import re
from collections import Counter, defaultdict
from contextlib import nullcontext
from pathlib import Path

from build_maintenance_catalog import xml_source


FIELD_GROUPS = {}


def register(group, meaning, fields):
    for field in fields.split():
        FIELD_GROUPS[field.lower()] = (group, meaning)


register("四属性", "力量、敏捷、智力、体质的固定值或比例", "ModSTR ModDEX ModINT ModCON ModSTRRate ModDEXRate ModINTRate ModCONRate")
register("体力与生命", "生命与体力的上限、直接恢复、再生或消耗", "ModHPMax ModHPMaxAmp ModHP ModHPRate ModHPRegen ModHPRegenAmp RestorePercentHP ModSTAMax ModSTAMaxAmp ModSTA ModSTARate ModSTARegen ModSTARegenAmp STACost TickCostSTA TickCostHP")
register("能量", "能量上限、恢复、再生或技能消耗", "ModENMax ModENMaxAmp ModEN ModENRate ModENRegen ModENRegenAmp RestorePercentEN ENCost TickCostEN")
register("物理输出", "物理伤害区间、近战／远程／物理伤害修正或武器应用系数", "min_damage max_damage MinDamage MaxDamage ModMeleeAtkAmp ModRangeAtkAmp ModPhysicAtkAmp ApplyRate")
register("法术输出", "法术伤害区间或法术伤害修正", "magic_min_damage magic_max_damage ModMagicAtkAmp")
register("受击修正", "目标侧承伤倍率相关字段，按触发双方与结算方向核对", "ModPhysicAtkAmpForMe ModMagicAtkAmpForMe")
register("治疗", "技能治疗区间、治疗量及受治疗修正", "MinHeal MaxHeal ModHealAmp ModHealAmpForMe")
register("护甲与法防", "物理护甲、MagicAP 法防候选或物理伤害类型承伤修正", "AP MagicAP ModAP ModMagicAP ModDefSlashAmp ModDefBluntAmp ModDefPierceAmp")
register("暴击率", "物理、法术或通用暴击率修正", "ModCriticalPhysic ModCriticalMagic ModCriticalAmp")
register("暴击率", "受击侧暴击率候选，旧源码证实部分字段读取目标", "ModCriticalPhysicForMe ModCriticalMagicForMe")
register("暴击率", "本招是否允许暴击，以及暴击加成的应用系数", "CriticalEnable CriticalApplyRate")
register("暴击伤害", "近战、远程、物理或法术暴击伤害修正", "ModCriticalMeleeDmgAmp ModCriticalRangeDmgAmp ModCriticalMagicDmgAmp ModCriticalPhysicDamageAmp ModCriticalMagicDamageAmp")
register("暴击伤害", "受击侧暴击伤害修正候选", "ModCriticalPhysicDamageAmpForMe ModCriticalMagicDamageAmpForMe")
register("速度", "攻击、施法、普通移动、战斗移动或骑乘速度修正", "ModAttackSpeed ModCastSpeed ModMoveSpeed ModBattleMoveSpeed ModRideSpeed move_speed_value")
register("冷却", "单招冷却、共享冷却组、竞技场重置设置或触发 Buff 的冷却", "CoolTime CooltimeLine ArenaCooltimeResetable TriggeredBuffCooltime")
register("格挡", "格挡被动、能否格挡、完美／部分格挡、破防或格挡击退", "ExtraPassive Guardable PerfectGuardOnly PartialGuardHit GuardCrashLevel GuardKnockback AvailableOnGuard ModGuardRate")
register("闪避与命中", "分伤害类别的闪避、命中修正，及本招闪避难度和动作窗口", "ModDodgeAmp ModMeleeDodgeAmp ModRangeDodgeAmp ModMagicDodgeAmp ModMeleeHitRateAmp ModRangeHitRateAmp ModMagicHitRateAmp DodgeDifficulty Avoidable AvoidTimeStart AvoidTimeEnd")
register("元素防护", "按元素的抗性点或承伤修正，保留两类原单位", "ModFR ModCR ModLR ModPR ModHR ModUR _ModFR _ModCR _ModLR _ModPR _ModHR _ModUR _ModHRRate")
register("元素输出", "元素附伤；元素附魔表的基础与元素分配", "ModAttrDmg_Fire ModAttrDmg_Cold ModAttrDmg_Lightning ModAttrDmg_Poison ModAttrDmg_Holy ModAttrDmg_Unholy base_damage element_damage base_AP element_AP")
for element in ("Fire", "Cold", "Lightning", "Poison", "Holy", "Unholy"):
    register("元素防护", "对应元素的承伤修正", f"ModDef{element}Amp")
    register("元素输出", "对应元素的伤害区间、护甲字段或比例，见原字段", f"{element}MinDamage {element}MaxDamage {element}MagicMinDamage {element}MagicMaxDamage Mod{element}AP Mod{element}MagicAP Mod{element}APRate Mode{element}APRate")
    register("元素防护", "对应元素的护甲修正字段，区别于元素承伤倍率", f"Mod{element}AP Mod{element}MagicAP")
register("控制判定", "抵抗判定方式、类型、难度，或特定控制免疫", "ResistType ResistMethod ResistDifficulty BuffResistType1 BuffResistType2 BuffResistDifficulty1 BuffResistDifficulty2")
register("控制判定", "奇兵的 CHA 属性修正。旧源码用它处理标记为 CHA 的抵抗判定", "ModCHA ModCHARate")
for control in ("Beaten", "Knockback", "Stun", "Deflect", "Stagger", "Throwup", "Knockdown", "Uppered"):
    register("控制判定", "受击控制的数值、重量或重量比例修正", f"{control}ModValue {control}ModWeight {control}ModWeightRate")
register("强化参数", "按品级及强化等级定义的成长参数，逐件结果见强化明细", "increase_value increase_stat_bonus increase_value_min")

KEEP_ZERO = {"criticalenable", "guardable", "avoidable", "arenacooltimeresetable", "resistdifficulty", "dodgedifficulty"}
INPUTS = {
    "xitem": "物品", "talent": "技能", "buff": "Buff", "setitem": "套装",
    "conditions_item": "穿戴条件", "EnchantTable": "强化规则",
    "ElementalEnchantTable": "元素附魔", "enchant": "强化逐件",
}


def present(key, value):
    if key in KEEP_ZERO:
        return bool(value.strip())
    if value.strip().lower() in {"", "false", "none"}:
        return False
    try:
        return float(value) != 0
    except ValueError:
        return True


def attrs(node):
    return {k.lower(): v for k, v in node.attrib.items()}


def summary_pairs(record, keys):
    return " | ".join(f"{key}={record[key]}" for key in keys if key in record)


def matches(node):
    for field, value in node.attrib.items():
        key = field.lower()
        if key == "extrapassive" and value.upper() != "GUARD":
            continue
        if key in FIELD_GROUPS and present(key, value):
            yield FIELD_GROUPS[key][0], field, value


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    output = args.output
    output.mkdir(parents=True, exist_ok=True)
    sheets = defaultdict(list)
    coverage = []
    field_counts = Counter()
    owner_counts = defaultdict(set)
    examples = {}
    buffs = {}
    relations = []
    conditions = {}
    grade_headers = ["原物品ID", "强化等级", "原文件行", "生效字段与原值"]
    for source in ("conditions_item", "buff", "xitem", "talent", "setitem", "EnchantTable", "ElementalEnchantTable", "enchant"):
        path = args.source / f"{source}.xml"
        raw, encoding, root, state, error = xml_source(path)
        if root is None:
            raise ValueError(f"{path}: {error}")
        records = [node for node in root if isinstance(node.tag, str)]
        if source == "ElementalEnchantTable":
            records = [node for node in root.iter() if isinstance(node.tag, str) and node.tag in {"EnchantTable", "Item"}]
        total = 0
        grade_output = output / "奇兵_强化逐件属性.csv"
        grade_stream = grade_output.open("w", encoding="utf-8-sig", newline="") if source == "enchant" else nullcontext()
        with grade_stream as grade_file:
            writer = csv.writer(grade_file) if grade_file else None
            if writer:
                writer.writerow(grade_headers)
            for node in records:
                data = attrs(node)
                owner = data.get("id", "")
                name = data.get("name", "")
                tag = data.get("type") or data.get("talenttype") or node.tag
                line = node.sourceline
                if source == "conditions_item":
                    conditions[owner] = " | ".join(summary_pairs(attrs(child), ("type", "param1", "param2")) for child in node if isinstance(child.tag, str))
                    continue
                if source == "EnchantTable":
                    owner = f"{tag} / {data.get('tier', '')} / +{data.get('grade', '')}"
                if source == "ElementalEnchantTable":
                    parent = node.getparent()
                    if node.tag == "EnchantTable":
                        owner = f"{parent.get('name')} / +{data.get('grade', '')}"
                    else:
                        sheets["强化与元素附魔"].append(["元素道具或特效", owner, "", parent.tag, summary_pairs(data, ("element", "list")), "", path.name, line])
                groups = defaultdict(list)
                for group, field, value in matches(node):
                    groups[group].append(f"{field}={value}")
                    field_counts[(source, field)] += 1
                    examples.setdefault((source, field), (owner, value, line))
                condition = ""
                if source == "xitem":
                    condition_id = data.get("condition", "")
                    if condition_id:
                        condition = f"{condition_id} · {conditions.get(condition_id, '未定位')}"
                    elif tag.lower() in {"weapon", "armor"}:
                        condition = "原记录未填写"
                    tag = " / ".join(filter(None, (tag, data.get("slot"), data.get("weapontype"))))
                elif source == "talent":
                    condition = summary_pairs(data, ("talentline", "rank", "style", "category", "validation", "useonlygm", "extrapassiverank", "extrapassivevalue"))
                elif source == "buff":
                    condition = summary_pairs(data, ("duration", "effecttiming", "effectpoint", "effecttarget", "releasecondition", "stackslot"))
                    buffs.setdefault(owner, []).append((name, line, groups, condition))
                if writer and groups:
                    writer.writerow([owner, data.get("enchantgrade", ""), line, " | ".join(value for vals in groups.values() for value in vals)])
                elif not writer:
                    sheet = {"xitem": "物品属性", "talent": "技能属性", "buff": "Buff属性"}.get(source, "强化与元素附魔")
                    for group, values in groups.items():
                        sheets[sheet].append([group, owner, name, tag, " | ".join(values), condition, path.name, line])
                if groups:
                    total += 1
                    owner_counts[source].add(owner)
                if source == "setitem":
                    members = ", ".join(v for k, v in data.items() if re.fullmatch(r"itemid\d+", k))
                else:
                    members = ""
                for key, value in data.items():
                    if not re.fullmatch(r"\d+", value) or int(value) == 0:
                        continue
                    if source == "talent" and re.fullmatch(r"buff\d+", key):
                        slot = key[4:]
                        context = summary_pairs(data, tuple(f"buff{x}{slot}" for x in ("condition", "effectpoint", "effecttarget", "effectrange", "effectlimit", "resisttype", "resistdifficulty")))
                    elif source == "xitem" and key in {"proceffectbuffid", "gemenchantbuff"}:
                        context = summary_pairs(data, tuple(k for k in data if k.startswith("proc") and k != key))
                    elif source == "buff" and key == "triggeredbuff":
                        context = summary_pairs(data, tuple(k for k in data if k.startswith("triggeredbuff") and k != key))
                    elif source == "setitem" and re.fullmatch(r"buffid\d+", key):
                        context = f"{key[6:]} 件 · 成员 {members}"
                    else:
                        continue
                    relations.append((source, owner, name, key, value, context, path.name, line))
        coverage.append([path.name, state, encoding, len(records), total, len(owner_counts[source] - {""}), hashlib.sha256(raw).hexdigest(), error[:250]])
    for source, owner, name, key, target, context, file, line in relations:
        effects = buffs.get(target, [])
        if not effects:
            sheets["Buff来源关联"].append([INPUTS[source], owner, name, key, target, "", "目标未匹配", context, file, line, None])
        for buff_name, buff_line, groups, _ in effects:
            effects_summary = " | ".join(f"{group}：{', '.join(values)}" for group, values in groups.items())
            sheets["Buff来源关联"].append([INPUTS[source], owner, name, key, target, buff_name, effects_summary or "该 Buff 无所查属性直改，可能继续触发", context, file, line, buff_line])
    index = []
    for (source, field), count in field_counts.items():
        group, meaning = FIELD_GROUPS[field.lower()]
        first_id, first_value, first_line = examples[(source, field)]
        index.append([group, INPUTS[source], field, meaning, count, first_id, first_value, f"{source}.xml", first_line])
    index.sort(key=lambda row: (row[0], row[2].lower(), row[1]))
    payload = {"coverage": coverage, "fields": index, "sheets": dict(sheets)}
    (output / "属性表数据.json").write_text(json.dumps(payload, ensure_ascii=False), encoding="utf-8")
    print(json.dumps({"sources": [r[:6] for r in coverage], "sheets": {k: len(v) for k, v in sheets.items()}, "fields": len(index)}, ensure_ascii=False))


if __name__ == "__main__":
    main()
