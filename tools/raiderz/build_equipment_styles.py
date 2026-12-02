"""从奇兵装备来源逐件目录生成流派查阅数据。"""

import argparse
import json
import re
from collections import Counter
from itertools import chain
from pathlib import Path

from build_maintenance_catalog import xml_source


TAGS = {
    "力量／近战": ("ModSTR ModSTRRate ModMeleeAtkAmp ModCriticalMeleeDmgAmp"),
    "敏捷／远程": ("ModDEX ModDEXRate ModRangeAtkAmp ModCriticalRangeDmgAmp"),
    "智力／法术": ("ModINT ModINTRate ModMagicAtkAmp ModCriticalMagic ModCriticalMagicDmgAmp ModCriticalMagicDamageAmp ModCastSpeed"),
    "物理暴击": ("ModCriticalPhysic ModCriticalPhysicDamageAmp"),
    "通用暴击": ("ModCriticalAmp"),
    "生存／格挡": ("ModCON ModCONRate ModHPMax ModHPMaxAmp ModHPRegen AP ModGuardRate"),
    "能量／体力": ("ModENMax ModENMaxAmp ModENRegen ModENRegenAmp ModSTAMax ModSTAMaxAmp ModSTARegen ModSTARegenAmp"),
    "移速／攻速": ("ModMoveSpeed ModBattleMoveSpeed ModAttackSpeed"),
    "法防／元素防护": ("MagicAP ModFR ModCR ModLR ModPR ModHR ModUR ModDefFireAmp ModDefColdAmp ModDefLightningAmp ModDefPoisonAmp ModDefHolyAmp ModDefUnholyAmp"),
}


def number(value):
    try:
        result = float(value)
        return int(result) if result.is_integer() else result
    except (TypeError, ValueError, OverflowError):
        return None


def tags(fields):
    fields = {k.lower(): number(v) for k, v in fields.items()}
    return [
        tag for tag, keys in TAGS.items()
        if any((fields.get(k.lower()) or 0) > 0 for k in keys.split())
    ]


def stats(fields):
    return " | ".join(f"{k}={v}" for k, v in fields.items()
                      if k.lower().startswith(("mod", "mode", "_mod", "restore", "tickcost"))
                      and number(v) not in (0, None))


def buff_data(source):
    _, _, root, status, errors = xml_source(source / "buff.xml")
    if root is None:
        raise ValueError(errors)
    return {
        (node.get("ID") or node.get("id")): (dict(node.attrib), node.sourceline)
        for node in root if isinstance(node.tag, str)
    }, status


def look_entries(source):
    item_root = xml_source(source / "xitem.xml")[2]
    condition_root = xml_source(source / "conditions_item.xml")[2]
    conditions = {node.get("id"): node for node in condition_root.findall("CONDITIONS")}
    set_root = xml_source(source / "setitem.xml")[2]
    sets = {}
    for node in set_root.findall("SETITEM"):
        for key, ident in node.attrib.items():
            if re.fullmatch(r"itemid\d+", key.lower()):
                sets.setdefault(ident, []).append({"fields": dict(node.attrib), "line": node.sourceline})
    for node in item_root.findall("ITEM"):
        if node.get("type", "").lower() != "look" or not node.get("id"):
            continue
        ident = node.get("id")
        condition = conditions.get(node.get("condition"))
        rules = [] if condition is None else [{"fields": dict(condition.attrib),
            "conditions": [{"fields": dict(child.attrib)} for child in condition if isinstance(child.tag, str)]}]
        yield {"item_id": ident, "xitem": [{"fields": dict(node.attrib), "line": node.sourceline}],
               "source_links": {"setitem": sets.get(ident, [])}, "conditions_item": rules}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("catalog", type=Path)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    buffs, buff_status = buff_data(args.source)
    sheets = {"武器": [], "防具盾牌饰品": [], "外观装备": [], "套装与触发": []}
    counts = Counter()
    with args.catalog.open(encoding="utf-8") as stream:
        entries = list(map(json.loads, stream))
    categories = {"weapon": "武器", "armor": "防具盾牌饰品", "look": "外观装备"}
    for entry in chain(entries, look_entries(args.source)):
        source_links = entry["source_links"]
        by_condition = {
            row["fields"]["id"]: "；".join(
                " ".join(f"{k}={v}" for k, v in rule["fields"].items())
                for rule in row["conditions"])
            for row in entry["conditions_item"]
        }
        set_ids = set()
        for record in source_links.get("setitem", []):
            fields = record["fields"]
            set_ids.add(fields["id"])
            for k, buff in fields.items():
                if re.fullmatch(r"buffid\d+", k.lower()):
                    effect, buff_line = buffs.get(buff, ({}, None))
                    sheets["套装与触发"].append([
                        entry["item_id"], "套装", fields["id"], int(k[6:]), buff, "、".join(tags(effect)),
                        stats(effect), "matched" if effect else "未匹配", "setitem.xml", record["line"], buff_line])
        for v in entry["xitem"]:
            fields = v["fields"]
            row = {k.lower(): value for k, value in fields.items()}
            kind = categories[row["type"].lower()]
            hints = tags(fields)
            counts.update(hints)
            core = {name: number(row.get(key)) or 0 for name, key in (
                ("力量", "modstr"), ("敏捷", "moddex"), ("智力", "modint"), ("体质", "modcon"))}
            peak = max(core.values())
            lead = "／".join(name for name, value in core.items() if value == peak)
            theme = ("主四维：" + lead + "｜" if peak > 0 else "") + ("、".join(hints) or "无显式流派词条")
            cond = row.get("condition", "")
            triggered = row.get("proceffectbuffid", "")
            if triggered and triggered != "0":
                effect, buff_line = buffs.get(triggered, ({}, None))
                sheets["套装与触发"].append([
                    entry["item_id"], "装备触发", "", None, triggered, "、".join(tags(effect)),
                    stats(effect), "matched" if effect else "未匹配", "xitem.xml", v["line"], buff_line])
            sheets[kind].append([
                entry["item_id"], row.get("name", ""), row.get("slot", ""),
                row.get("weapon_type", row.get("armor_type", "")), row.get("tier", ""), theme,
                *(number(row.get(key)) for key in (
                    "modstr", "moddex", "modint", "modcon", "ap", "magicap", "modhpmax", "modenmax",
                    "min_damage", "max_damage", "magic_min_damage", "magic_max_damage", "modcriticalphysic", "modcriticalmagic")),
                stats(fields), cond, by_condition.get(cond, "未定位" if cond else "主表未填"),
                "、".join(sorted(set_ids)), triggered, v["line"],
            ])
    assert len(sheets["武器"]) == 2235 and len(sheets["防具盾牌饰品"]) == 6072 and sheets["外观装备"]
    args.output.write_text(json.dumps({"sheets": sheets, "counts": dict(counts), "buff_status": buff_status},
                                      ensure_ascii=False), encoding="utf-8")
    print("装备目录", {k: len(v) for k, v in sheets.items()})


if __name__ == "__main__":
    main()
