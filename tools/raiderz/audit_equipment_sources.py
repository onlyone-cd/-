"""按原物品 ID 核对奇兵装备来源，保留主表行号及原字段。"""

import argparse
import json
import re
from collections import Counter, defaultdict

from build_maintenance_catalog import OUTPUT, PACKAGE, xml_source


TABLES = (
    "xitem", "conditions_item", "conditions", "recipe", "recipeNPC", "craft", "npcshop",
    "npc", "loot", "loot_global", "bpart_reward", "item_droper", "item_questrewarder",
    "quest", "randombox", "randombox2", "EnchantTable", "enchant", "ElementalEnchantTable", "setitem",
)


def id_tokens(value):
    for part in re.split(r"[,;\s]+", re.sub(r"\s*~\s*", "~", value)):
        if part.isdecimal():
            yield part
            continue
        match = re.fullmatch(r"(\d+)\s*~\s*(\d+)", part)
        if match:
            first, last = map(int, match.groups())
            if 0 <= last - first <= 100_000:
                yield from map(str, range(first, last + 1))


def record(element, root=None):
    row = {"line": element.sourceline, "fields": dict(element.attrib)}
    if root is not None and root is not element:
        row["owner_line"] = root.sourceline
        row["owner_fields"] = dict(root.attrib)
    return row


def reference_ids(table, node):
    if table in {"loot", "loot_global", "npcshop"}:
        for entry in node.iter("ITEM"):
            yield entry, entry.get("id", "")
    elif table == "quest":
        for entry in node.findall("./REWARDS/REWARD"):
            if entry.get("type", "").upper() == "ITEM":
                yield entry, entry.get("param1", "")
    elif table in {"randombox", "randombox2", "setitem"}:
        for key, value in node.attrib.items():
            if re.fullmatch(r"itemid\d+", key, re.I):
                yield node, value
        for entry in node.iterdescendants():
            if isinstance(entry.tag, str) and entry.tag.lower() == "item":
                yield entry, entry.get("itemid", entry.get("id", ""))
    elif table == "recipe":
        yield node, node.get("item", "")
    elif table == "enchant" and node.tag == "ENCHANT":
        yield node, node.get("id", "")
    elif table in {"item_droper", "item_questrewarder"} and node.tag == "ITEM":
        yield node, node.get("id", "")


def run(package, output):
    source = package / "服务端/服务端/serverbr/GameServer/system"
    trees = {}
    states = {}
    for table in TABLES:
        _, encoding, tree, state, errors = xml_source(source / (table + ".xml"))
        if tree is None:
            raise ValueError(f"源表无法读取：{table} {errors}")
        trees[table] = tree
        states[table] = {"encoding": encoding, "state": state, "diagnostics": errors}
    items = defaultdict(list)
    for node in trees["xitem"].findall("ITEM"):
        if node.get("id") and node.get("type", "").lower() in {"weapon", "armor"}:
            items[node.get("id")].append(record(node))
    links = defaultdict(lambda: defaultdict(list))
    relationship_tables = ("recipe", "npcshop", "loot", "loot_global", "quest", "randombox", "randombox2",
                           "item_droper", "item_questrewarder", "setitem", "enchant")
    for table in relationship_tables:
        for owner in trees[table]:
            if not isinstance(owner.tag, str):
                continue
            for row, raw in reference_ids(table, owner):
                for ident in id_tokens(raw):
                    if ident in items:
                        links[ident][table].append(record(row, owner))
    crafts = defaultdict(list)
    for service in trees["craft"].findall("CRAFT"):
        for row in service.findall("RECIPE"):
            crafts[row.get("id")].append(record(row, service))
    recipe_npcs = defaultdict(list)
    for row in trees["recipeNPC"].findall("RECIPENPC"):
        recipe_npcs[row.get("recipe")].append(record(row))
    loot_owners = defaultdict(list)
    for row in trees["npc"].findall("NPC"):
        for pool in id_tokens(row.get("Item_Loot", "")):
            loot_owners[pool].append({"source_table": "npc", **record(row)})
    for npc in trees["bpart_reward"].findall("NPC"):
        for row in npc.findall("BPART"):
            for pool in id_tokens(row.get("loot", "")):
                loot_owners[pool].append({"source_table": "bpart_reward", **record(row, npc)})
    conditions = {}
    for table in ("conditions_item", "conditions"):
        conditions[table] = {
            node.get("id"): {**record(node), "conditions": [record(child) for child in node if isinstance(child.tag, str)]}
            for node in trees[table].findall("CONDITIONS")
        }
    output.mkdir(parents=True, exist_ok=True)
    with (output / "奇兵装备来源逐件.jsonl").open("w", encoding="utf-8") as stream:
        for ident, variants in sorted(items.items(), key=lambda pair: int(pair[0])):
            related = links[ident]
            recipe_ids = {row["fields"]["id"] for row in related.get("recipe", [])}
            condition_ids = {row["fields"].get("condition") for row in variants}
            pools = {row.get("owner_fields", {}).get("id") for row in related.get("loot", [])}
            pools.discard(None)
            recipe_conditions = {row["fields"].get("condition", row["fields"].get("컨디션"))
                                 for row in related.get("recipe", [])} - {None}
            entry = {
                "item_id": ident, "xitem": variants, "source_links": related,
                "craft": [row for i in sorted(recipe_ids) for row in crafts[i]],
                "recipeNPC": [row for i in sorted(recipe_ids) for row in recipe_npcs[i]],
                "loot_owners": [row for pool in sorted(pools) for row in loot_owners[pool]],
                "conditions_item": [conditions["conditions_item"][i] for i in sorted(condition_ids - {None})
                                    if i in conditions["conditions_item"]],
                "recipe_conditions_candidates": {table: [definitions[i] for i in sorted(recipe_conditions) if i in definitions]
                                                 for table, definitions in conditions.items()},
            }
            stream.write(json.dumps(entry, ensure_ascii=False) + "\n")
    metrics = {
        "distinct_equipment_ids": len(items),
        "weapon_ids": sum(any(v["fields"].get("type", "").lower() == "weapon" for v in variants) for variants in items.values()),
        "armor_ids_including_accessories": sum(any(v["fields"].get("type", "").lower() == "armor" for v in variants) for variants in items.values()),
        "ids_with_source": dict(Counter(table for matches in links.values() for table, rows in matches.items() if rows)),
        "table_status": states,
    }
    (output / "奇兵装备核对统计.json").write_text(json.dumps(metrics, ensure_ascii=False, indent=2), encoding="utf-8")
    return metrics


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package", type=type(PACKAGE), default=PACKAGE)
    parser.add_argument("--output", type=type(OUTPUT), default=OUTPUT)
    args = parser.parse_args()
    summary = run(args.package, args.output)
    print(json.dumps({k: v for k, v in summary.items() if k != "table_status"}, ensure_ascii=False, indent=2))
