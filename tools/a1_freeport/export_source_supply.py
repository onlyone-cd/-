"""生成指定奇兵版本的装备、配方及掉落运行目录。"""

import argparse
from collections import Counter, defaultdict
import csv
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "raiderz"))
from build_maintenance_catalog import xml_source
from export_b2_config import resource_modifiers
from export_playable_data import EQUIPMENT_TYPES


def identity(prefix, source_id):
    return f"{prefix}_{int(source_id):08d}"


def project_recipes(source_recipes, equipment, conditions, registry):
    path = Path(__file__).with_name("project_recipes.json")
    definitions = json.loads(path.read_text(encoding="utf-8"))
    registered = {row["id"]: row for row in registry}
    result = {}
    for row in definitions:
        recipe_id, item_id, template_id, npc_id = (
            row["recipe_id"], row["item_id"], row["template_recipe_id"], row["npc_id"]
        )
        template = source_recipes[template_id]
        item = equipment[item_id]
        item_record = registered[item_id]
        record = registered[recipe_id]
        if (recipe_id in source_recipes or recipe_id in result or record["type"] != "recipe"
                or record["source_id"] or item_record["type"] != "item"
                or item_record["source_id"] != item["source_fields"]["id"]):
            raise ValueError(f"项目配方登记不符：{recipe_id} / {item_id}")
        binding = [npc for npc in template["npcs"] if npc["npc_id"] == npc_id and npc["field"] == "3"]
        wear = conditions[item["condition"]]
        if (template["blocked"] or template["craft_condition_pending"] or not binding
                or item["weapon_id"] != "W_0002" or item["slot"] != "rweapon"
                or len(wear) != 1 or wear[0].get("type") != "level"
                or int(wear[0]["param1"]) != template["wear_level"]
                or template["wear_level"] != template["craft_level"]):
            raise ValueError(f"项目配方所依原装备、同档模板或工匠有变：{recipe_id}")
        result[recipe_id] = {
            **template,
            "recipe_id": recipe_id, "item_id": item_id, "slot": item["slot"],
            "npcs": binding, "template_recipe_id": template_id, "source_fields": {},
        }
    return result


def export(system, registry):
    def read(name, tag):
        _, _, root, state, errors = xml_source(system / (name + ".xml"))
        if root is None:
            raise ValueError(f"{name} 读取失败：{errors}")
        diagnostics[name] = {"state": state, "errors": errors}
        return root.findall(tag)

    diagnostics = {}
    items = {row.attrib["id"]: dict(row.attrib) for row in read("xitem", "ITEM")}
    weapon_ids = {row["source_id"]: row["id"] for row in registry
                  if row["type"] == "weapon_form" and row["source_id"]}
    weapon_ids.update({"1hs": "W_0001", "arc": "W_0002", "bow": "W_0002"})
    equipment = {}
    for source_id, row in items.items():
        if row.get("type", "").lower() not in EQUIPMENT_TYPES:
            continue
        item_id = identity("I", source_id)
        equipment[item_id] = {
            "item_id": item_id, "slot": row.get("slot", ""),
            "source_equipment": True,
            "weapon_id": weapon_ids.get(row.get("weapon_type"), ""),
            "sex": row.get("sex", "").lower(), "condition": row.get("condition", "0"),
            "flow_stats": [int(row.get(k, "0") or 0) for k in
                           ("ModSTR", "ModDEX", "ModINT", "ModCON", "ModHPMax", "AP", "ModENMax")],
            "magic_armor_points": int(row.get("MagicAP", "0") or 0),
            "physical_min": int(row.get("min_damage", "0") or 0),
            "physical_max": int(row.get("max_damage", "0") or 0),
            "magic_min": int(row.get("magic_min_damage", "0") or 0),
            "magic_max": int(row.get("magic_max_damage", "0") or 0),
            "resists": {k: int(row.get(k, "0") or 0) for k in ("FR", "CR", "LR", "PR", "HR", "UR")},
            "resource_modifiers": resource_modifiers(row),
            "source_fields": row,
        }
    conditions = {}
    for row in read("conditions_item", "CONDITIONS"):
        conditions[row.attrib["id"]] = [dict(child.attrib) for child in row if isinstance(child.tag, str)]

    bindings = {}
    for row in read("recipeNPC", "RECIPENPC"):
        bindings[row.attrib["recipe"]] = [
            {"npc_id": f"N_{int(value):06d}", "field": row.get("field" + key[3:], "")}
            for key, value in row.attrib.items() if key.startswith("NPC") and value.isdecimal()]
    recipes = {}
    for row in read("recipe", "RECIPE"):
        source_id = row.attrib["id"]
        recipe_id = identity("R", source_id)
        item = row.get("item", "")
        materials = Counter()
        unresolved = not item.isdecimal() or item not in items
        for key, value in row.attrib.items():
            if not key.startswith("mat") or not key[3:].isdigit():
                continue
            amount = row.get(key + "_amount", "")
            if value in items and amount.isdecimal() and int(amount) > 0:
                materials[identity("I", value)] += int(amount)
            elif value != "0":
                unresolved = True
        cost, amount = row.get("price", ""), row.get("amount", "")
        npcs = bindings.get(source_id, [])
        blocked = ""
        if unresolved or not materials or not cost.isdecimal() or not amount.isdecimal() or int(amount) < 1:
            blocked = "recipe_source_required"
        elif row.get("condition", "0") not in ("0", "") or row.get("consume", "").lower() != "true":
            blocked = "recipe_condition_required"
        elif any(material in equipment for material in materials):
            blocked = "recipe_equipment_material_required"
        elif not npcs:
            blocked = "recipe_binding_required"
        item_id = identity("I", item) if item.isdecimal() else ""
        wear_conditions = conditions.get(equipment.get(item_id, {}).get("condition", "0"), [])
        wear_level = max((int(entry["param1"]) for entry in wear_conditions
                          if entry.get("type") == "level" and entry.get("param1", "").isdecimal()), default=0)
        # 原配方把成品条件单列。保留旧专项行为，正式入口再执行可核实的制作条件。
        craft_condition = row.get("컨디션", "0")
        craft_conditions = conditions.get(craft_condition, [])
        recipes[recipe_id] = {
            "recipe_id": recipe_id, "recipe_version": 1, "item_id": item_id,
            "slot": equipment.get(item_id, {}).get("slot", ""), "cost_gold": int(cost) if cost.isdecimal() else 0,
            "quantity": int(amount) if amount.isdecimal() else 0, "materials": dict(materials),
            "npcs": npcs, "blocked": blocked, "source_fields": dict(row.attrib),
            "wear_level": wear_level,
            "craft_level": max((int(entry["param1"]) for entry in craft_conditions
                                if entry.get("type") == "level" and entry.get("param1", "").isdecimal()), default=0),
            "craft_condition_pending": craft_condition not in ("0", "") and (
                not craft_conditions or any(entry.get("type") != "level" or not entry.get("param1", "").isdecimal()
                                            for entry in craft_conditions)
            ),
        }

    pools = defaultdict(list)
    for row in read("loot", "LOOT"):
        pools[row.attrib["id"]].append(row)
    loot, loot_blocked = {}, Counter()
    for pool, rows in pools.items():
        # 重号、整池上限和来源特殊逻辑保留原记录，避免当作独立百分比重复发放。
        if len(rows) != 1 or set(rows[0].attrib) - {"id", "comment"}:
            loot_blocked["pool"] += 1
            continue
        direct = []
        for row in rows[0]:
            if not isinstance(row.tag, str):
                continue
            source_id = row.get("id")
            if row.tag != "ITEM" or set(row.attrib) - {"id", "rate", "min", "max"} or source_id not in items:
                loot_blocked["entry"] += 1
                continue
            rate = float(row.get("rate", "100"))
            minimum = int(row.get("min", "1"))
            maximum = max(minimum, int(row.get("max", "1")))
            if not 0 < rate <= 100 or minimum < 1:
                loot_blocked["value"] += 1
                continue
            direct.append({"item_id": identity("I", source_id), "rate": rate, "min": minimum, "max": maximum})
        if direct:
            loot[pool] = direct
    material_sources = defaultdict(list)
    for pool, entries in loot.items():
        for entry in entries:
            material_sources[entry["item_id"]].append(pool)
    source_loot = {key: [{"fields": dict(row.attrib), "entries": [
        {"tag": child.tag, "fields": dict(child.attrib), "items": [
            dict(item.attrib) for item in child.findall("ITEM")]} for child in row if isinstance(child.tag, str)]}
        for row in rows] for key, rows in pools.items()}
    references = {row.attrib["id"]: [dict(npc.attrib) for npc in row.findall("NPC")]
                  for row in read("item_droper", "ITEM")}
    shops = {row.attrib["id"]: {"fields": dict(row.attrib), "items": [dict(item.attrib) for item in row.findall("ITEM")]}
             for row in read("npcshop", "NPCSHOP")}
    craft_services = {row.attrib["id"]: {"fields": dict(row.attrib),
                      "recipes": [item.attrib["id"] for item in row.findall("RECIPE")]}
                      for row in read("craft", "CRAFT")}
    return {"schema": 1, "equipment": equipment, "conditions": conditions, "recipes": recipes, "loot": loot,
            "project_recipes": project_recipes(recipes, equipment, conditions, registry),
            "source_loot": source_loot, "drop_reference": references, "shops": shops, "craft_services": craft_services,
            "material_sources": dict(material_sources),
            "sale_prices": {identity("I", key): int(row["selling_price"]) for key, row in items.items()
                            if key.isdecimal() and identity("I", key) not in equipment
                            and row.get("sellable", "").lower() == "true"
                            and row.get("selling_price", "").isdecimal() and int(row["selling_price"]) > 0},
            "diagnostics": diagnostics,
            "loot_blocked": dict(loot_blocked)}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("game_server", type=Path)
    parser.add_argument("project", type=Path)
    args = parser.parse_args()
    base = Path(__file__).resolve().parents[2]
    with (base / "共享/ids/registry.csv").open(encoding="utf-8-sig", newline="") as stream:
        result = export(args.game_server / "system", list(csv.DictReader(stream)))
    (args.project / "source_supply.json").write_text(json.dumps(result, ensure_ascii=False, separators=(",", ":")),
                                                    encoding="utf-8")
    print("SOURCE SUPPLY", {key: len(result[key]) for key in
                            ("equipment", "recipes", "loot", "source_loot", "drop_reference", "shops", "craft_services")})
