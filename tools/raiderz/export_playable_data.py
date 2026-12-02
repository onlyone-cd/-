"""导出奇兵玩家技能树、全装备及任务原表，供《渊猎》逐项接入。"""

import argparse
import json
from collections import Counter, defaultdict
from pathlib import Path

from build_maintenance_catalog import xml_source


PLAYER_STYLES = ("defender", "berserker", "cleric", "sorcerer", "assassin", "ranger", "common")
WEAPON_FORMS = ("1hs", "1hb", "1hp", "2hd", "2hb", "sta", "bow", "dwd", "dwp")
EQUIPMENT_TYPES = {"weapon", "armor", "look"}
EQUIPMENT_UPGRADE_TYPES = {"enchant", "gemenchant", "gemremove", "gemextract"}
SKILL_COMPANIONS = ("talent_ext", "talent_hit_info", "talent_pos_info", "talent_Effect_info")
# 独立奇兵源码 CSCommon/include/CSTalentDef.h:5–6。保留候选，逐招核对实际类别。
NORMAL_ATTACK_ID_RANGE = range(100000, 200000)
ATTRIBUTE_NAMES = {"ap", "magicap", "min_damage", "max_damage", "magic_min_damage", "magic_max_damage",
                   "applyrate", "criticalenable", "dodgedifficulty", "resisttype", "resistmethod",
                   "resistdifficulty", "encost", "stacost", "cooltime", "castingtime", "guardcrashlevel"}


def attribute_fields(stem, root):
    counts = Counter()
    for node in root.iter():
        if not isinstance(node.tag, str):
            continue
        for key in node.attrib:
            normalized = key.lower()
            if (normalized in ATTRIBUTE_NAMES or normalized.startswith(
                    ("mod", "_mod", "restore", "tickcost", "mf_", "buffid", "proceffectbuff"))
                    or normalized.endswith("applyrate")
                    or stem in {"EnchantTable", "enchant", "ElementalEnchantTable"}):
                counts[key] += 1
    return counts


def source_record(node):
    return {
        "tag": node.tag,
        "line": node.sourceline,
        "fields": dict(node.attrib),
        "text": (node.text or "").strip(),
        "children": [source_record(child) for child in node if isinstance(child.tag, str)],
    }


def skill_test_groups(trees):
    groups = {"weapon": {code: [] for code in WEAPON_FORMS}, "common": [], "pending": []}
    for style, lines in trees.items():
        for line, rows in lines.items():
            ranks = defaultdict(list)
            for row in rows:
                ranks[row["fields"].get("Rank", "")].append(row)
            for rank, variants in ranks.items():
                labels = {tuple(sorted(part.strip().lower() for part in
                                       row["fields"].get("WeaponAllowed", "").split(",") if part.strip()))
                          for row in variants}
                raw_codes = sorted({code for variant in labels for code in variant})
                case = {
                    "style": style, "line": line, "rank": rank,
                    "source_rows": [{"id": row["fields"]["id"], "line": row["line"],
                                     "weapon_allowed": row["fields"].get("WeaponAllowed", ""),
                                     "skill_type": row["fields"].get("SkillType", ""),
                                     "focus": row["fields"].get("NeedFocus", "")} for row in variants],
                    "declared_weapons": raw_codes,
                }
                if style == "common" and rank and not raw_codes:
                    groups["common"].append(case)
                elif (style != "common" and rank and len(labels) == 1 and raw_codes
                      and all(code in WEAPON_FORMS for code in raw_codes)):
                    for code in raw_codes:
                        groups["weapon"][code].append(case)
                else:
                    if not rank:
                        case["reason"] = "missing_rank"
                    elif style == "common":
                        case["reason"] = "weapon_label_on_common"
                    elif not raw_codes:
                        case["reason"] = "missing_weapon_label"
                    elif len(labels) > 1:
                        case["reason"] = "conflicting_weapon_labels"
                    else:
                        case["reason"] = "unsupported_weapon_label"
                    groups["pending"].append(case)
    return groups


def export(system, output):
    sources = {}
    attribute_sources = {}

    def read(stem):
        name = f"{stem}.xml"
        _, encoding, root, status, errors = xml_source(system / name)
        if root is None:
            raise ValueError(f"{name} 读取失败：{errors}")
        sources[name] = {"encoding": encoding, "status": status, "errors": errors}
        if stem in {"xitem", "talent", "buff", "setitem", "EnchantTable", "enchant", "ElementalEnchantTable"}:
            attribute_sources[name] = attribute_fields(stem, root)
        return root

    trees = {style: defaultdict(list) for style in PLAYER_STYLES}
    source_ids = set()
    restricted = []
    outside_trees = defaultdict(list)
    for node in read("talent").findall("TALENT"):
        style, line, source_id = (node.get(key) for key in ("Style", "TalentLine", "id"))
        if not source_id:
            continue
        if style in trees and line:
            if node.get("UseOnlyGM", "").lower() == "true":
                restricted.append(source_record(node))
                continue
            trees[style][line].append(source_record(node))
            source_ids.add(source_id)
        elif (style == "license" or node.get("WeaponAllowed") or node.get("TalentType") == "item"
              or (source_id.isdecimal() and int(source_id) in NORMAL_ATTACK_ID_RANGE)):
            # 武器附带技、其他武器限制及执照另查，保留原行，由后续逐个核实用途。
            outside_trees[source_id].append(source_record(node))

    companions = {}
    for stem in SKILL_COMPANIONS:
        records = defaultdict(list)
        root = read(stem)
        for node in root:
            if isinstance(node.tag, str) and (node.get("id") in source_ids or node.get("id") in outside_trees):
                records[node.get("id")].append(source_record(node))
        companions[stem] = records

    item_root = read("xitem")
    equipment = [
        source_record(node)
        for node in item_root.findall("ITEM")
        if node.get("type", "").lower() in EQUIPMENT_TYPES
    ]
    upgrade_items = [source_record(node) for node in item_root.findall("ITEM")
                     if node.get("type", "").lower() in EQUIPMENT_UPGRADE_TYPES]
    quests = [source_record(node) for node in read("quest").findall("QUEST")]
    equipment_tables = {
        stem: [source_record(node) for node in read(stem) if isinstance(node.tag, str)]
        for stem in ("conditions_item", "conditions", "setitem", "buff", "EnchantTable", "enchant", "ElementalEnchantTable")
    }
    variants = {
        style: {
            line: dict(Counter(row["fields"].get("Rank", "") for row in rows))
            for line, rows in lines.items()
            if len({row["fields"].get("Rank") for row in rows}) < len(rows)
        }
        for style, lines in trees.items()
    }
    equipment_types = Counter(row["fields"]["type"].lower() for row in equipment)
    equipment_fields = Counter(key for row in equipment for key in row["fields"]
                               if key.lower().startswith(("mod", "_mod", "restore", "tickcost"))
                               or key.lower() in {"ap", "magicap", "min_damage", "max_damage",
                                                  "magic_min_damage", "magic_max_damage"})
    quest_levels = Counter(row["fields"].get("level", "") for row in quests)
    unique_ranks = sum(len({row["fields"].get("Rank") for row in rows})
                       for lines in trees.values() for rows in lines.values())
    test_groups = skill_test_groups(trees)
    weapon_ranks = {(case["style"], case["line"], case["rank"])
                    for cases in test_groups["weapon"].values() for case in cases}
    if len(weapon_ranks) + len(test_groups["common"]) + len(test_groups["pending"]) != unique_ranks:
        raise ValueError("技能阶分类未覆盖全部源数据")
    summary = {
        "skill_lines_by_style": {style: len(lines) for style, lines in trees.items()},
        "skill_lines": sum(map(len, trees.values())),
        "skill_rows": sum(len(rows) for lines in trees.values() for rows in lines.values()),
        "unique_skill_source_ids": len(source_ids),
        "unique_skill_ranks": unique_ranks,
        "skill_ranks_by_test_group": {
            "weapon": len(weapon_ranks), "common": len(test_groups["common"]), "pending": len(test_groups["pending"]),
        },
        "skill_test_cases_by_weapon": {code: len(cases) for code, cases in test_groups["weapon"].items()},
        "restricted_rows": len(restricted),
        "lines_with_rank_variants": sum(map(len, variants.values())),
        "outside_tree_candidate_ids": len(outside_trees),
        "equipment_by_type": equipment_types,
        "equipment_upgrade_items": len(upgrade_items),
        "equipment_stat_fields": equipment_fields,
        "weapon_forms": Counter(row["fields"].get("weapon_type", "") for row in equipment
                                if row["fields"]["type"].lower() == "weapon"),
        "quests": len(quests),
        "quest_goals": Counter(row["fields"].get("type", "")
                               for quest in quests for group in quest["children"] if group["tag"] == "OBJECTIVES"
                               for row in group["children"]),
        "quest_rewards": Counter(row["fields"].get("type", "")
                                 for quest in quests for group in quest["children"] if group["tag"] == "REWARDS"
                                 for row in group["children"]),
        "quest_source_levels": quest_levels,
        "missing_quest_source_levels": [level for level in range(1, 81) if str(level) not in quest_levels],
    }
    if not all(trees.values()) or not all(equipment_types.get(kind) for kind in EQUIPMENT_TYPES) or not quests:
        raise ValueError("玩家技能、装备或任务源表缺少分类")
    for name, rows in (("装备", equipment), ("强化道具", upgrade_items), ("任务", quests)):
        ids = [row["fields"].get("id") for row in rows]
        if None in ids or len(ids) != len(set(ids)):
            raise ValueError(f"{name}缺原 ID 或重复，需先核对版本")
    output.mkdir(parents=True, exist_ok=True)
    for name, data in {
        "summary": {"coverage": summary, "sources": sources},
        "skills": {"trees": trees, "restricted": restricted, "variants": variants,
                   "outside_tree_candidates": outside_trees, "companions": companions},
        "skill_test_groups": test_groups,
        "attribute_fields": {"sources": attribute_sources},
        "equipment": {"items": equipment, "upgrade_items": upgrade_items, "references": equipment_tables},
        "quests": quests,
    }.items():
        (output / f"{name}.json").write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("game_server", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    print(json.dumps(export(args.game_server / "system", args.output), ensure_ascii=False))


if __name__ == "__main__":
    main()
