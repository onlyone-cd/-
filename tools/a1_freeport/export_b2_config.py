"""核对奇兵来源，生成 B2 战斗和 C1 奖励的服务端本机配置。"""

import argparse
import csv
import json
import math
import re
from pathlib import Path
from xml.etree import ElementTree as XML

ROOT = Path(__file__).resolve().parents[2]
PARAMETERS = ("char_atk", "char_hp", "monster_windup", "monster_atk_elite", "monster_atk_normal", "atk_windup", "atk_active", "atk_recovery", "atk_hit_count",
              "monster_hp_normal", "monster_hp_elite", "monster_respawn", "bpart_threshold_horn", "hunt_monster_size_multiplier")

def read_source(path):
    # 原 NPC 表存在不合法的 XML 注释，去除注释后严格解析数据节点。
    return XML.fromstring(re.sub(rb"<!--.*?-->", b"", path.read_bytes(), flags=re.S))


def item_record(item_rows, source_id):
    entries = re.findall(rb'<ITEM\s+id="' + re.escape(source_id.encode("ascii")) + rb'"\s+[^\r\n]*?/>', item_rows)
    if len(entries) != 1:
        raise ValueError(f"物品记录缺失或重复：{source_id}")
    return XML.fromstring(entries[0])


def test_integer(values, key):
    value = int(values[key]["test_value"])
    if values[key]["status"] != "test" or value <= 0:
        raise ValueError(f"样板数值无效：{key}")
    return value


def formal_integer(values, key):
    row = values[key]
    value = int(row["formal_value"])
    if row["status"] != "formal" or value <= 0:
        raise ValueError(f"正式数值无效：{key}")
    return value


def copper_route(server, registry, units, values):
    from audit_opening_routes import read_xml, marker_offsets, coordinates

    system = server / "system"
    sword = registry["I_00073000"]["source_id"]
    smith = registry["N_003003"]["source_id"]
    mine = registry["N_107257"]["source_id"]
    copper = registry["I_00050011"]["source_id"]
    recipe = read_source(system / "recipe.xml").find(f".//RECIPE[@id='{sword}']")
    binding = read_source(system / "recipeNPC.xml").find(f".//RECIPENPC[@recipe='{sword}'][@NPC1='{smith}'][@field1='3']")
    if recipe is None or binding is None or recipe.get("mat1") != copper or int(recipe.get("amount")) != 1:
        raise ValueError("海盗剑原配方或自由港工匠绑定有变")
    case = read_xml(server / "field/3.field.xml").find(f".//SPAWN/NPC[@id='{smith}']/..")
    plains = read_xml(server / "field/107.field.xml")
    anchor = plains.find(".//MARKER[@id='2']")
    cfg = json.loads(Path(__file__).with_name("probe_config.json").read_text(encoding="utf-8-sig"))
    ox, oy, oz = cfg["origin_source"]
    x, y, z = coordinates(case)
    gather_sources = {}
    spots = {}
    for pool, title in ((mine, "泰雷斯矿点"), ("107259", "泰雷斯皮料箱"), ("107260", "泰雷斯伐木点")):
        offsets = {}
        for spawn in plains.findall(f".//SPAWN/NPC[@id='{pool}']/.."):
            if spawn.get("enabled") != "true":
                continue
            offset = marker_offsets(anchor, coordinates(spawn), units)
            if abs(offset["east_m"]) < 62.5 and 0 < offset["inland_m"] < 200:
                offsets[spawn.get("id")] = [offset["east_m"], offset["inland_m"]]
        if offsets:
            gather_sources[pool] = {"title": title, "offsets": offsets}
        if pool == mine:
            spots = offsets
    if not spots:
        raise ValueError("泰雷斯内陆没有铜矿点")
    # 裁片只保留现有走面。缺少原刷点的材料按源池接到首段样板采集点。
    site_anchor = spots[min(spots, key=lambda key: spots[key][1])]
    for pool, title, east, inland in (("107259", "泰雷斯皮料箱", -4, 7),
                                      ("107260", "泰雷斯伐木点", -14, 7),
                                      ("111400", "泰雷斯富矿点", -9, 12),
                                      ("111402", "泰雷斯厚皮箱", -4, 17),
                                      ("111403", "泰雷斯原木堆", -14, 12)):
        source = gather_sources.setdefault(pool, {"title": title, "offsets": {}})
        source["fallback"] = {"N_" + pool.zfill(6): [site_anchor[0] + east, site_anchor[1] + inland]}
    vendor = registry["N_003001"]["source_id"]
    vendor_row = read_source(system / "npc.xml").find(f"./NPC[@id='{vendor}']")
    vendor_spawn = read_xml(server / "field/3.field.xml").find(f".//SPAWN/NPC[@id='{vendor}']/..")
    if vendor_row is None or vendor_row.get("IType2") != "trade" or vendor_spawn is None:
        raise ValueError("自由港商人原交易或刷点缺失")
    vendor_shop = read_source(system / "npcshop.xml").find(f"./NPCSHOP[@id='{vendor_row.get('IAct2')}']")
    if vendor_shop is None or float(vendor_shop.get("sellmod", "0")) != 1.0:
        raise ValueError("诺亚货单缺失或原出售倍率有变")
    vx, vy, vz = coordinates(vendor_spawn)
    port = read_xml(server / "field/3.field.xml")
    outfit_smiths = {}
    for npc_id, title in (("N_003005", "锁甲工匠"), ("N_003007", "布甲工匠"),
                          ("N_003009", "饰品工匠"), ("N_003031", "皮甲工匠")):
        source_id = registry[npc_id]["source_id"]
        x1, y1, z1 = coordinates(port.find(f".//SPAWN/NPC[@id='{source_id}']/.."))
        outfit_smiths[npc_id] = {"title": title, "position": [(x1-ox)/units, (z1-oz)/units, (oy-y1)/units]}
    raw_items = (system / "xitem.xml").read_bytes()
    blade = item_record(raw_items, sword)
    training = item_record(raw_items, "9")
    if recipe.get("컨디션") != blade.get("condition"):
        raise ValueError("海盗剑原制作与装备门槛不同")
    condition = read_source(system / "conditions_item.xml").find(f"./CONDITIONS[@id='{blade.get('condition')}']/CONDITION[@type='level']")
    if condition is None:
        raise ValueError("海盗剑缺少原等级条件")
    drop = read_source(system / "loot.xml").find(f".//LOOT[@id='{mine}']/ITEM[@id='{copper}']")
    return {"smith_position": [(x-ox)/units, (z-oz)/units, (oy-y)/units], "mine_offsets": spots,
            "gather_sources": gather_sources, "vendor_position": [(vx-ox)/units, (vz-oz)/units, (oy-vy)/units],
            "outfit_smiths": outfit_smiths,
            "rate": float(drop.get("rate")), "minimum": int(drop.get("min")), "maximum": int(drop.get("max")),
            "recovery_seconds": test_integer(values, "copper_mine_recovery_seconds"),
            "recipe": {"recipe_id": "R_00073000", "recipe_version": 1, "npc_id": "N_003003", "item_id": "I_00073000",
                       "slot": blade.get("slot"), "required_level": int(condition.get("param1")),
                       "cost_gold": int(recipe.get("price")), "materials": {"I_00050011": int(recipe.get("mat1_amount"))},
                       "sources": {"I_00050011": "N_107257"}},
            "attack_increase": int(blade.get("min_damage")) - int(training.get("min_damage"))}


def plains_source_config(server, registry, meshes, units, values, talents):
    from audit_opening_routes import audit

    opening = audit(server)
    route = opening["first_plains_route"]
    quest = opening["quests"][route["source_id"]]
    requirements = quest["conditions"]["children"]
    if len(requirements) != 1 or requirements[0]["type"] != "level":
        raise ValueError("泰雷斯原任务的等级条件有变")
    npc = next(row for row in read_source(server / "system/npc.xml").iter("NPC")
               if row.get("id") == registry["M_107003"]["source_id"] and row.get("Mode", "0") == "0")
    colt = read_source(server / f"script/npc/colt/{int(npc.attrib['id']):07d}.colt.xml")
    # 现有区域怪只执行普通物理攻击，绑定原 AI 的普通攻击条目。
    basic = colt.find(".//COMBAT/DEFAULT/ACTION[@type='talent'][@param1='210700301']")
    if basic is None:
        raise ValueError("苔蜘蛛原 AI 缺少普攻 210700301")
    action_id = basic.attrib["param1"]
    attack = talents.find(f"./TALENT[@id='{action_id}']")
    if attack is None or attack.get("NPC") != npc.attrib["id"] or attack.get("DamageType") != "physic" \
            or attack.get("UseAni") != "atk1" or float(attack.attrib["ApplyRate"]) != 1:
        raise ValueError("苔蜘蛛普攻来源与现有区域怪动作不符")
    guard_attack = guard_attack_fields(attack.attrib)
    guard_attack.update({"source_action_id": action_id, "level": int(npc.attrib["MinLevel"]),
                         "grade": int(npc.attrib["Grade"])})
    rig = npc.attrib["MeshName"]
    shape = meshes.find(f".//MeshInfo[@MeshName='{rig}']/HitInfo/Group[@ID='{npc.get('HitTestIndex', '0')}']")
    if shape is None or not shape.findall("Capsule"):
        raise ValueError("泰雷斯原蜘蛛缺少命中体")
    scale = float(npc.attrib["Scale"])
    capsules = []
    for capsule in shape.findall("Capsule"):
        x, y, z, xx, yy, zz, radius = map(lambda value: float(value) * scale / units, capsule.text.split())
        capsules.append({"a": [x, z, -y], "b": [xx, zz, -yy], "radius": radius, "horn": False})
    reward = {row["type"]: row for row in quest["rewards"]}
    items = {f"I_{int(item):08d}": int(count) for item, count in
             zip(reward["ITEM"]["param1"].split(","), reward["ITEM"]["param2"].split(","), strict=True)}
    for item in items:
        if registry[item]["type"] != "item":
            raise ValueError(f"泰雷斯任务奖励未登记：{item}")
    return {"quest_id": route["quest_id"], "item_id": "I_00010019", "collection": route["collection"],
            "items": items, "source_level": int(requirements[0]["param1"]),
            "source_xp": int(reward["XP"]["param1"]), "source_silver": int(reward["SILVER"]["param1"]),
            "required_level": test_integer(values, "plains_107081_required_level"),
            "reward_gold": test_integer(values, "plains_107081_reward_gold"),
            "monster": {"rig": rig, "rig_scale": scale, "hp": int(npc.attrib["MaxHP"]),
                        "source_level": int(npc.attrib["MinLevel"]),
                        "damage": int(npc.attrib["MinDamage"]), "damage_max": int(npc.attrib["MaxDamage"]),
                        "speed": float(npc.attrib["RunSpeed"]) / units,
                        "death_pool": route["loot_id"], "capsules": capsules, "huge": False,
                        "guard_attack": guard_attack}}


def reward_config(system, values, registry, definitions, loot_rows):
    # 原物品表有其他行的 XML 错误。只提取本样板注册的两条独立物品记录。
    item_rows = re.sub(rb"<!--.*?-->", b"", (system / "xitem.xml").read_bytes(), flags=re.S)
    rules = {}
    for event, item_id, pool, minimum_key, maximum_key in (
        ("death", "I_00058170", definitions["normal"]["death_pool"], "drop_normal_count", "drop_normal_count_max"),
        ("part_break", "I_00050850", definitions["elite"]["part_pool"], "drop_bpart_count", "drop_bpart_count"),
    ):
        source_id = registry[item_id]["source_id"]
        candidates = [node for node in loot_rows[pool].findall("ITEM") if node.get("id") == source_id]
        if item_record(item_rows, source_id).get("type") != "inventory" or len(candidates) != 1:
            raise ValueError(f"C1 奖励物品缺失、重复或类型不符：{pool}/{item_id}")
        counts = [test_integer(values, key) for key in (minimum_key, maximum_key)]
        if counts[0] > counts[1]:
            raise ValueError(f"C1 奖励数量无效：{item_id}")
        rules[event] = {"source_pool": pool, "item_id": item_id, "min_quantity": counts[0], "max_quantity": counts[1]}
    rules["part_break"]["part"] = definitions["elite"]["part"]
    npc_key, recipe_key, output_key = "N_003021", "R_62134900", "I_62134900"
    npc, recipe, output = (registry[key]["source_id"] for key in (npc_key, recipe_key, output_key))
    original = read_source(system / "recipe.xml").find(f".//RECIPE[@id='{recipe}']")
    binding = read_source(system / "recipeNPC.xml").find(f".//RECIPENPC[@recipe='{recipe}'][@NPC1='{npc}']")
    item = item_record(item_rows, output)
    if original is None or original.get("item") != output or binding is None or item.get("slot") != "hands":
        raise ValueError("C1 工匠、配方或手套的来源引用不符")
    shell, horn = rules["death"]["item_id"], rules["part_break"]["item_id"]
    workshop = {
        "recipe": {"npc_id": npc_key, "recipe_id": recipe_key, "recipe_version": 1, "item_id": output_key,
                   "slot": item.attrib["slot"], "cost_gold": test_integer(values, "recipe_cost"),
                   "materials": {shell: test_integer(values, "recipe_material_a"), horn: test_integer(values, "recipe_material_b")},
                   "sources": {shell: definitions["normal"]["id"], horn: definitions["elite"]["part"]}},
        "start_gold": test_integer(values, "craft_start_gold"),
        "interact_radius": test_integer(values, "smith_interact_radius"),
        "inventory_slots": test_integer(values, "craft_inventory_slots"),
        "equipment_stats": {"attack": test_integer(values, "equip_atk_bonus"),
                            "defense": test_integer(values, "equip_def_bonus")},
        "base_stats": {"attack": test_integer(values, "char_atk"), "defense": test_integer(values, "char_def")},
        "tutorial": {"quest_id": registry["Q_0001"]["id"], "reward_gold": test_integer(values, "quest_reward_gold")},
    }
    return {"schema": 1, "rules": rules, "workshop": workshop}


def source_skill_rules(talents):
    styles = {"defender", "berserker", "assassin", "sorcerer", "ranger", "cleric", "common"}
    lines = {}
    for node in talents.findall("TALENT"):
        fields = node.attrib
        line = fields.get("TalentLine")
        if (fields.get("Style") not in styles or not line
                or fields.get("UseOnlyGM", "").lower() == "true"):
            continue
        rule = {
            "source_id": fields["id"], "line": line, "style": fields["Style"],
            "rank": int(fields.get("Rank", "1")),
            "weapon_forms": fields.get("WeaponAllowed", "").split(",") if fields.get("WeaponAllowed") else [],
            "cooldown_seconds": float(fields.get("CoolTime", "0")),
            "cooldown_group": fields.get("CooltimeLine", ""),
            "next_line": fields.get("ComboTalentLine", ""),
            "combo_start_seconds": float(fields["ComboStartTime"]) if "ComboStartTime" in fields else None,
            "previous_lines": fields.get("PrevComboTalentLine", "").split(",") if fields.get("PrevComboTalentLine") else [],
        }
        ranks = lines.setdefault(line, {})
        variants = ranks.setdefault(str(rule["rank"]), [])
        if rule not in variants:
            variants.append(rule)
    return lines


def source_growth_catalog(talents, skill_rules, registry):
    project_skills = {row["source_id"]: key for key, row in registry.items()
                      if row["type"] == "skill" and row["source_id"] in skill_rules}
    catalog = {line: {"skill_id": project_skills.get(line, ""), "ranks": {}} for line in skill_rules}
    for node in talents.findall("TALENT"):
        row = node.attrib
        line, rank = row.get("TalentLine"), row.get("Rank", "1")
        rules = skill_rules.get(line, {}).get(rank, [])
        if row.get("UseOnlyGM", "").lower() == "true" or not any(
            rule["source_id"] == row["id"] and rule["style"] == row.get("Style") for rule in rules
        ):
            continue
        catalog[line]["ranks"].setdefault(rank, []).append({
            "source_id": row["id"], "style": row["Style"],
            "weapon_forms": row["WeaponAllowed"].split(",") if row.get("WeaponAllowed") else [],
            "min_level": int(row.get("TNeed_Level", "0")),
            "prerequisite_source_id": row.get("TNeed_Talent", ""),
            "style_points": int(row.get("TNeed_StyleTP", "0")),
            "skill_type": row.get("SkillType", ""),
            "energy": int(row.get("ENCost", "0")), "stamina": int(row.get("STACost", "0")),
            "motion": row.get("UseAni", ""), "focus": row.get("NeedFocus", ""),
            "damage_type": row.get("DamageType", ""), "apply_ratio": row.get("ApplyRate", ""),
            "cast_seconds": float(row.get("CastingTime", "0")),
            "effects": {key: value for key, value in row.items()
                        if key.startswith(("Buff", "ExtraPassive", "ConvertBuff"))},
        })
    if len(catalog) != 223 or sum(len(line["ranks"]) for line in catalog.values()) != 639:
        raise ValueError("全量成长技能目录行数与指定源版本不一致")
    return catalog


def staged_book_plan(catalog):
    stages = [
        {"min_level": 0, "max_level": 10, "monsters": ["107003"]},
        {"min_level": 11, "max_level": 30, "monsters": ["118007", "111034"]},
        {"min_level": 31, "max_level": 50, "monsters": ["118640", "119104"]},
        {"min_level": 51, "max_level": 80, "monsters": ["999999"]},
        {"min_level": 81, "max_level": 0, "monsters": ["999999"]},
    ]
    for stage in stages:
        stage.update({"weapon": [], "common": [], "pending": []})
    for line, entry in catalog.items():
        for rank, variants in entry["ranks"].items():
            step = int(rank)
            # 第一阶分基础／前置；后续阶按进度相对最高阶分布，保留超过 80 重的补齐池。
            stage_index = int(any(v["prerequisite_source_id"] or v["style_points"] for v in variants))
            if step > 1:
                stage_index = min(4, step - 1)
            stage_index = max(stage_index, next((i for i, stage in enumerate(stages)
                              if stage["max_level"] == 0 or max(v["min_level"] for v in variants) <= stage["max_level"]), 4))
            declared = {tuple(sorted(v["weapon_forms"])) for v in variants}
            if all(v["style"] == "common" for v in variants) and declared == {()}:
                group, weapons = "common", []
            elif len(declared) == 1 and next(iter(declared)):
                group, weapons = "weapon", list(next(iter(declared)))
            else:
                group, weapons = "pending", []
            stages[stage_index][group].append({"line": line, "rank": step, "weapons": weapons})
    return stages


HEAVY_MELEE_LINES = ("20401", "20501", "20701", "21901", "22300", "22400", "21201")
DUAL_PIERCE_LINES = ("33600", "33700", "33800", "33900", "34000", "34500")
DUAL_PIERCE_PASSIVES = ("31400", "31700")
GUIDED_SPELL_LINES = ("50501", "52760", "50601", "52000")
AREA_SPELL_LINES = ("52770", "52720", "53000")
SORCERER_BOOK_LINES = GUIDED_SPELL_LINES + AREA_SPELL_LINES + ("53700",)


def project_bow_skills(talents, values, registry, mastery):
    def numbers(key):
        return [float(part) for part in values["bow_project_" + key]["test_value"].split("/")]

    profiles, books = {}, {}
    for skill, line, mode, name, count in (
            ("S_0002", "40901", "rapid", "连射", 4), ("S_94001", "41001", "bleed", "出血箭", 5),
            ("S_94002", "41101", "pierce", "穿透箭", 5), ("S_94003", "41301", "snare", "缚足射击", 5),
            ("S_94004", "41701", "gust", "疾风射击", 5), ("S_94005", "41401", "scatter", "散射", 3)):
        ratios = numbers(mode)
        rows = talents.findall(f"./TALENT[@TalentLine='{line}']")[:count]
        if skill not in registry or len(ratios) != count or len(rows) != count:
            raise ValueError(f"项目弓技能阶数配置不齐：{skill}")
        profiles[skill] = {"name": name, "reference_line": line, "ranks": {}}
        for rank, (row, ratio) in enumerate(zip(rows, ratios, strict=True), 1):
            if int(row.attrib["Rank"]) != rank:
                raise ValueError(f"弓参考表顺序发生变化：{line}")
            profile = {"mode": mode, "ratio": ratio, "reach": 16.0,
                       "cooldown": float(row.attrib["CoolTime"]), "stamina": int(row.attrib["STACost"])}
            if mode == "rapid":
                profile.update(shots=2, cooldown=4.0)
            elif mode == "gust":
                profile.update(shots=3, cooldown=numbers("gust_cooldown")[0])
            elif mode == "bleed":
                profile["bleed"] = numbers("bleed_weights")
            elif mode == "pierce":
                profile["weights"] = numbers("pierce_weights")
            elif mode == "snare":
                profile.update(slow=numbers("snare_rates")[rank - 1], slow_seconds=numbers("snare_seconds")[0])
            elif mode == "scatter":
                profile.update(reach=numbers("scatter_reach")[0],
                               angle=numbers("scatter_angle")[0])
            profile["shot_gap"] = numbers("shot_gap")[0]
            profiles[skill]["ranks"][str(rank)] = profile
            if skill != "S_0002":
                book_id = f"I_94000{skill[-1]}{rank:02d}"
                if book_id not in registry:
                    raise ValueError(f"项目弓阶书未登记：{book_id}")
                books.setdefault(skill, {})[str(rank)] = {"skill_id": skill, "rank": rank,
                    "book_id": book_id, "weapon_id": "W_0002", "weapon_ids": ["W_0002"],
                    "mastery_required": mastery}
    return profiles, books


def staged_book_ranks(catalog, registry, mastery_required, lines=("11601", "10801")):
    result = {}
    for line in lines:
        entry = catalog[line]
        skill_id = entry["skill_id"]
        for rank, variants in entry["ranks"].items():
            forms = {"2hd", "2hb"} if line in HEAVY_MELEE_LINES else {"1hs", "1hb"}
            weapons = ["W_0005", "W_0007"] if line in HEAVY_MELEE_LINES else ["W_0001", "W_0003"]
            if line in SORCERER_BOOK_LINES:
                forms, weapons = {"1hs", "sta"}, ["W_0001", "W_0006"]
            elif line in DUAL_PIERCE_LINES + DUAL_PIERCE_PASSIVES:
                forms, weapons = {"dwp"}, ["W_0008"]
            if any(variant != variants[0] for variant in variants) or set(variants[0]["weapon_forms"]) != forms:
                raise ValueError(f"阶段阶书的技能归属不明确：{line}/{rank}")
            item_id = f"I_91{int(variants[0]['source_id']):06d}"
            if item_id not in registry:
                raise ValueError(f"阶段阶书未登记：{item_id}")
            result.setdefault(skill_id, {})[rank] = {
                "skill_id": skill_id, "rank": int(rank), "book_id": item_id, "weapon_id": weapons[0],
                "mastery_required": mastery_required,
                "weapon_ids": weapons,
            }
            if line in ("53700",) + DUAL_PIERCE_PASSIVES:
                result[skill_id][rank]["uses_weapon_mastery"] = True
    return result


def staged_book_monsters(npc, normal, registry, units):
    result = {}
    for key, title in (("M_118640", "克里普战士"), ("M_119104", "黑克里普")):
        source_id = registry[key]["source_id"]
        row = npc.find(f"./NPC[@id='{source_id}']")
        reference = npc.find(f"./NPC[@id='{normal['source_id']}']")
        if (row is None or any(row.get(field) != reference.get(field)
                               for field in ("MeshName", "HitTestIndex"))):
            raise ValueError(f"阶段猎物原模型或命中体不同：{source_id}")
        ratio = float(row.get("Scale", "1")) / float(reference.get("Scale", "1"))
        capsules = [{**shape, "a": [value * ratio for value in shape["a"]],
                     "b": [value * ratio for value in shape["b"]], "radius": shape["radius"] * ratio}
                    for shape in normal["capsules"]]
        result["book_" + source_id] = {
            "source_id": source_id, "title": title, "mesh_path": row.attrib["MeshPath"], "rig": row.attrib["MeshName"],
            "source_level": int(row.attrib["MinLevel"]), "hp": int(row.attrib["MaxHP"]),
            "hunt_level": 31,
            "damage": int(row.attrib["MinDamage"]), "damage_max": int(row.attrib["MaxDamage"]),
            "speed": float(row.attrib["RunSpeed"]) / units, "death_pool": row.attrib["Item_Loot"],
            "huge": row.get("Huge", "False").lower() == "true", "capsules": capsules, "rig_scale": ratio,
        }
    return result


def monster_combat_stats(row, units):
    integer = lambda key: int(row.get(key, "0") or 0)
    return {
        "hp": integer("MaxHP"), "source_level": integer("MinLevel"), "max_source_level": integer("MaxLevel"),
        "damage": integer("MinDamage"), "damage_max": integer("MaxDamage"),
        "magic_damage": integer("MagicMinDamage"), "magic_damage_max": integer("MagicMaxDamage"),
        "armor_points": integer("AP"), "magic_armor_points": integer("MagicAP"),
        "armor_type": row.get("ArmorType", "").lower(), "grade": integer("Grade"),
        "elemental_armor": {key: integer(field) for key, field in
                            zip(("FR", "CR", "LR", "PR", "HR", "UR"),
                                ("FireAP", "ColdAP", "LightningAP", "PoisonAP", "HolyAP", "UnholyAP"), strict=True)
                            if field in row},
        "resists": {key: integer(key) for key in ("FR", "CR", "LR", "PR", "HR", "UR") if key in row},
        "walk_speed": float(row.get("Speed", "0")) / units,
        "speed": float(row.get("RunSpeed", "0")) / units,
        "source_pool": row.get("Item_Loot", ""),
    }


def early_trial_profiles(server, registry, npc_table, spider, talents, hits, units):
    result = {}
    for level, project_id, action in (
            (10, "M_107006", "210700601"), (20, "M_111033", "211103201"), (30, "M_117123", "211712301")):
        entry = registry[project_id]
        source = entry["source_id"]
        row = npc_table.find(f"./NPC[@id='{source}']")
        fields = row.attrib
        if fields.get("Mode", "0") != "0" or fields["MeshName"] != spider["rig"] or fields.get("HitTestIndex", "0") != "0":
            raise ValueError(f"试炼猎物的原模型或命中组需要单独接入：{source}")
        script = server / "script" / "npc" / "colt" / f"{int(source):07d}.colt.xml"
        attack = talents.find(f"./TALENT[@id='{action}']")
        hit = hits.find(f"./TALENT_HIT[@id='{action}']/HitSegment")
        if (not any(node.get("param1") == action for node in read_source(script).iter("ACTION"))
                or attack.get("UseAni") != "atk1" or float(attack.attrib["ApplyRate"]) != 1):
            raise ValueError(f"试炼首段普通攻击的原数据有变：{source}")
        stats = monster_combat_stats(row, units)
        guard = guard_attack_fields(attack.attrib)
        guard.update(source_action_id=action, level=stats["source_level"], grade=stats["grade"])
        scale = float(fields["Scale"])
        ratio = scale / float(spider["rig_scale"])
        capsules = [{**shape, "a": [value * ratio for value in shape["a"]],
                     "b": [value * ratio for value in shape["b"]], "radius": shape["radius"] * ratio}
                    for shape in spider["capsules"]]
        result[str(level)] = {**stats, "id": project_id, "source_id": source, "title": entry["purpose"],
                              "rig": spider["rig"], "rig_scale": scale, "capsules": capsules,
                              "size_tier": "elite", "death_pool": stats["source_pool"],
                              "guard_attack": guard, "windup_seconds": float(hit.attrib["CheckTime"])}
    return result


def additional_hunters(npc, meshes, registry, units):
    result = {}
    for source, tier, offset in (
            ("107001", "normal", [-7, 2]), ("107024", "normal", [7, 2]),
            ("107032", "normal", [-9, 8]), ("113015", "normal", [9, 8]),
            ("101102", "normal", [-10, 14]), ("107009", "elite", [9, 14]),
            ("107010", "boss", [0, 19])):
        ident = "M_" + source
        row = next(row for row in npc.findall(f"./NPC[@id='{source}']") if row.get("Mode", "0") == "0")
        rig = row.attrib["MeshName"]
        shape = meshes.find(f".//MeshInfo[@MeshName='{rig}']/HitInfo/Group[@ID='{row.get('HitTestIndex', '0')}']")
        scale = float(row.get("Scale", "1"))
        capsules = []
        for part in shape.findall("Capsule"):
            x, y, z, xx, yy, zz, radius = (float(value) * scale / units for value in part.text.split())
            capsules.append({"a": [x, z, -y], "b": [xx, zz, -yy], "radius": radius, "horn": False})
        if not capsules or not row.get("Item_Loot"):
            raise ValueError(f"新增猎物缺少原命中体或掉落池：{source}")
        result["hunt_" + source] = {**monster_combat_stats(row, units),
            "id": ident, "source_id": source, "title": registry[ident]["purpose"], "rig": rig,
            "mesh_path": row.attrib["MeshPath"], "rig_scale": scale, "size_tier": tier,
            "huge": row.get("Huge", "False").lower() == "true", "capsules": capsules,
            "death_pool": row.attrib["Item_Loot"], "offset": offset}
    return result


def starter_hunters(hunters, registry, values):
    result = {}
    armor = formal_integer(values, "hunt_starter_armor")
    for project_id, kind, offsets in (
            ("M_910001", "wolf", [[-12, 22], [-2, 22]]),
            ("M_910002", "goblin", [[-12, 34], [-2, 34]]),
            ("M_910003", "tree", [[8, 22], [8, 34]])):
        entry = registry[project_id]
        source = hunters["hunt_" + entry["source_id"]]
        damage_key = "hunt_starter_wolf_damage" if kind == "wolf" else "hunt_starter_damage"
        result["starter_" + kind] = {**source, "id": project_id, "title": entry["purpose"],
            "starter_hunt": True, "source_level": 1, "max_source_level": 1, "huge": False,
            "hp": formal_integer(values, f"hunt_starter_{kind}_hp"), "offsets": offsets,
            "damage": formal_integer(values, damage_key + "_min"),
            "damage_max": formal_integer(values, damage_key + "_max"),
            "armor_points": armor, "magic_armor_points": armor}
    return result


def defender_learning_rules(talents, registry, skill_rules):
    weapon_ids = {"1hs": registry["W_0001"]["id"], "1hb": registry["W_0003"]["id"]}
    source_to_project = {}
    weapon_ranks = {}
    for skill_id in ("S_10701", "S_12600", "S_10601"):
        line = registry[skill_id]["source_id"]
        weapon_ranks[skill_id] = {}
        for rank, rules in skill_rules[line].items():
            if len(rules) != 1 or set(rules[0]["weapon_forms"]) != set(weapon_ids):
                raise ValueError(f"守卫修习链的武器或变体需复核：{line} 阶 {rank}")
            source_to_project[rules[0]["source_id"]] = (skill_id, int(rank))
            weapon_ranks[skill_id][rank] = sorted(weapon_ids.values())
    prerequisites = {}
    for source_id, (skill_id, rank) in source_to_project.items():
        fields = talents.find(f"./TALENT[@id='{source_id}']").attrib
        required_source = fields.get("TNeed_Talent")
        if required_source:
            required_skill, required_rank = source_to_project[required_source]
            prerequisites.setdefault(skill_id, {})[str(rank)] = {"skill_id": required_skill, "rank": required_rank}
    return weapon_ranks, prerequisites


def defender_combo_fixture(talents, extensions, hits):
    fixture = {}
    for source_id in ("11601", "10801", "11001", "10901", "12100"):
        fields = talents.find(f"./TALENT[@id='{source_id}']").attrib
        extension = extensions.find(f"./TALENT[@id='{source_id}']")
        hit = hits.find(f"./TALENT_HIT[@id='{source_id}']/HitSegment")
        if float(fields.get("CastingTime", "0")) != 0 or hit is None:
            raise ValueError(f"守卫连招固定靶动作缺少直接命中证据：{source_id}")
        fixture[source_id] = {
            "source_action_id": source_id,
            "hit_seconds": float(hit.attrib["CheckTime"]),
            "duration_by_weapon": {form: float(extension.find(f"ActAniTime[@weapontype='{code}']").attrib["act_animation_time"])
                                   for form, code in (("1hs", 1), ("1hb", 2))},
            "apply_ratio": float(fields["ApplyRate"]),
        }
    return fixture


def defender_combo_ranks(registry, talents, extensions, hits, units, buffs):
    result = {}
    defender = ("S_11601", "S_10801", "S_11001", "S_10901", "S_12100", "S_10701", "S_12600")
    for skill in defender + tuple("S_" + line for line in HEAVY_MELEE_LINES + DUAL_PIERCE_LINES):
        line = registry[skill]["source_id"]
        forms = (("2hd", 4), ("2hb", 7)) if line in HEAVY_MELEE_LINES else (("1hs", 1), ("1hb", 2))
        if line in DUAL_PIERCE_LINES:
            forms = (("dwp", 9),)
        ranks = {}
        rows = talents.findall(f"./TALENT[@TalentLine='{line}']")
        for row in rows:
            fields = row.attrib
            action = fields["id"]
            if fields.get("Mode") == "2hb" and line in HEAVY_MELEE_LINES:
                continue
            if line in HEAVY_MELEE_LINES:
                for mode in (entry for entry in rows if entry.get("id") == action and entry.get("Mode") == "2hb"):
                    keys = ("UseAni", "ENCost", "STACost", "ApplyRate", "SeparateHit", "Buff_Include",
                            "Buff_KeepInclude", "Buff1", "Buff2", "CoolTime", "TNeed_Talent")
                    if any(mode.get(key) != fields.get(key) for key in keys):
                        raise ValueError(f"双手钝器原施放变体需单独核对：{action}")
            hit = hits.find(f"./TALENT_HIT[@id='{action}']")
            if hit.get("ref_id"):
                hit = hits.find(f"./TALENT_HIT[@id='{hit.attrib['ref_id']}']")
            segments = hit.findall("HitSegment")
            if len(segments) != {"10701": 2, "20501": 3, "21201": 2, "33700": 3,
                                 "33800": 2, "33900": 2, "34000": 2}.get(line, 1):
                raise ValueError(f"守卫技能原命中段发生变化：{action}")
            segment = segments[0]
            extension = extensions.find(f"./TALENT[@id='{action}']")
            if not extension.findall("ActAniTime") and extension.get("reference_id"):
                extension = extensions.find(f"./TALENT[@id='{extension.attrib['reference_id']}']")
            capsule = [float(value) / units for value in segment.findtext("Capsule").split()]
            durations = {form: float(extension.find(f"ActAniTime[@weapontype='{code}']").attrib["act_animation_time"])
                         for form, code in forms}
            rank = fields["Rank"]
            if (rank in ranks or len(capsule) != 7 or fields["Stance"] != "combat"
                    or set(fields["WeaponAllowed"].split(",")) != set(durations) or float(fields.get("CastingTime", "0"))):
                raise ValueError(f"守卫技能需独立核对：{action}")
            ranks[rank] = {"source_action_id": action, "hit_seconds": float(segment.attrib["CheckTime"]),
                           "duration_by_weapon": durations, "hit_capsule": capsule,
                           "apply_ratio": float(fields["ApplyRate"]), "stamina": int(fields["STACost"]),
                           "energy": int(fields["ENCost"]), "on_guard": fields.get("AvailableOnGuard") == "True",
                           "motion": fields["UseAni"]}
            if len(segments) > 1:
                separate_hits = fields.get("SeparateHit") == "True"
                if separate_hits != (line != "33800"):
                    raise ValueError(f"原独立命中标记有变：{action}")
                ranks[rank]["stop_after_hit"] = not separate_hits
                if skill == "S_10701" and fields.get("NextFocus") != "Counter":
                    raise ValueError(f"突进的原反击或分段条件有变：{action}")
                if skill == "S_10701":
                    ranks[rank]["counter_on_hit"] = True
                ranks[rank]["basic_impacts"] = [
                    {"seconds": float(part.attrib["CheckTime"]),
                     "capsule": [float(value) / units for value in part.findtext("Capsule").split()]}
                    for part in segments
                ]
            if skill == "S_12600":
                if fields.get("NeedFocus") != "Counter":
                    raise ValueError(f"猛击的原反击条件有变：{action}")
                ranks[rank]["requires_counter"] = True
            if skill in ("S_10901", "S_12100", "S_21901"):
                buff = buffs.find(f"./BUFF[@ID='{fields['Buff1']}']")
                if fields.get("BuffCondition1") != "hit_this_talent" or buff is None:
                    raise ValueError(f"原技能命中效果有变：{action}")
            if skill == "S_10901":
                if fields.get("BuffEffectPoint1") != "self" or buff.get("EffectTiming") != "gain":
                    raise ValueError(f"混沌打击原回耐力触发条件有变：{action}")
                ranks[rank]["stamina_on_hit"] = int(buff.attrib["ModSTA"])
            if skill in ("S_12100", "S_21901"):
                if fields.get("BuffEffectPoint1") != "target" or buff.get("StackType") != "stack_n_update":
                    raise ValueError(f"穿刺打击原破甲叠加条件有变：{action}")
                ranks[rank]["armor_on_hit"] = {
                    "physical": float(buff.attrib["APRate"]), "magic": float(buff.attrib["MagicAPRate"]),
                    "seconds": float(buff.attrib["Duration"]), "max_stacks": int(buff.attrib["StackMaxCount"]),
                }
            if skill == "S_33600":
                mark = buffs.find(f"./BUFF[@ID='{fields['Buff1']}']").attrib
                restore = buffs.find(f"./BUFF[@ID='{mark['TriggeredBuff']}']").attrib
                if (fields["BuffCondition1"] != "hit_this_talent" or fields["BuffEffectPoint1"] != "target"
                        or mark["TriggeredBuffTiming"] != "hit_me" or mark["TriggeredBuffEffectPoint"] != "target"):
                    raise ValueError(f"混沌毒刺原回能触发条件有变：{action}")
                ranks[rank]["resource_mark"] = {"id": mark["ID"], "power": int(mark["StackPower"]),
                    "seconds": float(mark["Duration"]), "chance_percent": float(mark["TriggeredBuffRate"]),
                    "stamina": int(restore["ModSTA"]), "energy": int(restore["ModEN"])}
            if line in HEAVY_MELEE_LINES + DUAL_PIERCE_LINES:
                starts = {}
                for index in ("1", "2"):
                    if fields.get("BuffCondition" + index) != "start_talent" or fields.get("BuffEffectPoint" + index) != "self":
                        continue
                    buff_id = fields["Buff" + index]
                    start = buffs.find(f"./BUFF[@ID='{buff_id}']")
                    starts[buff_id] = float(start.attrib["Duration"])
                if starts:
                    ranks[rank]["start_buffs"] = starts
                if fields.get("Buff_Include"):
                    if fields.get("Buff_KeepInclude") != "false":
                        raise ValueError(f"重武器原开招增益消耗有变：{action}")
                    ranks[rank]["consume_buff"] = fields["Buff_Include"]
        result[skill] = ranks
    return result


def extra_weapon_basics(registry, talents, extensions, hits, items, units):
    result = {}
    for weapon, item_id, action in (("W_0003", "2", "102001"), ("W_0004", "9990022", "103001"),
                                    ("W_0005", "4", "104001"), ("W_0006", "5", "105001"),
                                    ("W_0007", "8", "107001"), ("W_0008", "3", "109001")):
        form = registry[weapon]["source_id"]
        item = item_record(items, item_id).attrib
        talent = talents.find(f"./TALENT[@id='{action}']").attrib
        extension = extensions.find(f"./TALENT[@id='{action}']/ActAniTime")
        segments = hits.findall(f"./TALENT_HIT[@id='{action}']/HitSegment")
        if (item["weapon_type"] != form or talent["WeaponAllowed"] != form or not segments
                or (len(segments) > 1 and talent.get("SeparateHit") != "True")):
            raise ValueError(f"武器首段普攻来源不符：{form}")
        impacts = [{"seconds": float(segment.attrib["CheckTime"]),
                    "capsule": [float(value) / units for value in segment.findtext("Capsule").split()]}
                   for segment in segments]
        seconds = float(extension.attrib["act_animation_time"])
        if any(len(impact["capsule"]) != 7 or not 0 < impact["seconds"] < seconds for impact in impacts):
            raise ValueError(f"武器首段普攻命中时间异常：{form}")
        result[weapon] = {"weapon_id": weapon, "source_form": form, "source_item_id": item_id,
                          "mesh": item["mesh_name"], "mount": item["parent_name"],
                          "physical_min": int(item["min_damage"]), "physical_max": int(item["max_damage"]),
                          "magic_min": int(item["magic_min_damage"]), "magic_max": int(item["magic_max_damage"]),
                          "source_action_id": action, "hit_seconds": impacts[0]["seconds"], "duration_seconds": seconds,
                          "basic_impacts": impacts, "apply_ratio": float(talent["ApplyRate"])}
    return result


def massive_strike_profile(server, registry, talents, extensions, hits, units):
    first = registry["S_10601"]["source_id"]
    duration = re.search(rb"(?m)^FOCUS_COUNTER_DURATION_TIME\s*=\s*([\d.]+)\s*;",
                         (server / "script/Const.lua").read_bytes())
    if duration is None:
        raise ValueError("缺少美服反击状态时长")
    ranks = []
    for rank in range(1, 6):
        source_id = str(int(first) + rank - 1)
        matches = talents.findall(f"./TALENT[@id='{source_id}']")
        if len(matches) != 1:
            raise ValueError(f"重击原技能 ID 缺失或重号：{source_id}")
        fields = matches[0].attrib
        if (fields["TalentLine"] != first or int(fields["Rank"]) != rank
                or fields["NeedFocus"] != "Counter" or fields["Stance"] != "combat"):
            raise ValueError(f"重击阶数或施放条件发生变化：{source_id}")
        extension = extensions.find(f"./TALENT[@id='{source_id}']")
        hit = hits.find(f"./TALENT_HIT[@id='{source_id}']")
        if rank > 1 and (hit.get("ref_id") != first or extension.get("reference_id") != first):
            raise ValueError(f"重击高阶引用发生变化：{source_id}")
        if rank > 1:
            hit = hits.find(f"./TALENT_HIT[@id='{first}']")
        segment = hit.find("HitSegment")
        capsule = [float(value) / units for value in segment.findtext("Capsule").split()]
        act = {anim.attrib["weapontype"]: float(anim.attrib["act_animation_time"])
               for anim in extension.findall("ActAniTime")}
        weapons = fields["WeaponAllowed"].split(",")
        if weapons != ["1hs", "1hb"] or len(capsule) != 7 or set(act) != {"1", "2"}:
            raise ValueError(f"重击武器、动作或胶囊配置不完整：{source_id}")
        hit_seconds = float(segment.attrib["CheckTime"])
        recovery_seconds = float(fields["PC_ReturnAniStartTime"])
        if any(not 0 < hit_seconds < recovery_seconds < seconds for seconds in act.values()):
            raise ValueError(f"重击命中和收招顺序失效：{source_id}")
        ranks.append({
            "source_action_id": source_id, "rank": rank, "weapon_forms": weapons,
            "apply_ratio": float(fields["ApplyRate"]), "stamina": int(fields["STACost"]),
            "cooldown_seconds": float(fields["CoolTime"]), "hit_seconds": hit_seconds,
            "recovery_start_seconds": recovery_seconds, "duration_by_weapon": {"1hs": act["1"], "1hb": act["2"]},
            "motion": fields["UseAni"], "prerequisite_source_id": fields["TNeed_Talent"],
            "hit_capsule_m": capsule,
        })
    focus_buff = read_source(server / "system/buff.xml").find("./BUFF[@ID='1552']")
    if focus_buff is None or focus_buff.get("Type") != "BUFF" or focus_buff.get("EffectPoint") != "self":
        raise ValueError("缺少原反击自身增益 1552")
    return {"skill_id": registry["S_10601"]["id"], "focus_seconds": float(duration[1]), "ranks": ranks,
            "counter_buff": {"source_buff_id": focus_buff.attrib["ID"],
                             "physical_attack_amp": float(focus_buff.attrib["ModPhysicAtkAmp"]),
                             "magic_attack_amp": float(focus_buff.attrib["ModMagicAtkAmp"]),
                             "move_speed_amp": float(focus_buff.attrib["ModMoveSpeed"]),
                             "battle_move_speed_amp": float(focus_buff.attrib["ModBattleMoveSpeed"])}}


def source_spell_ranks(talents, extensions, units):
    result = {}
    for line in GUIDED_SPELL_LINES:
        ranks = {}
        for row in talents.findall(f"./TALENT[@TalentLine='{line}']"):
            fields = row.attrib
            action = fields["id"]
            event_data = extensions.find(f"./TALENT[@id='{action}']")
            inherited_id = event_data.get("reference_id")
            projectiles = event_data.findall("./Events/Act/Event[@type='projectile']")
            if not projectiles and inherited_id:
                projectiles = extensions.find(f"./TALENT[@id='{inherited_id}']").findall(
                    "./Events/Act/Event[@type='projectile']")
            act = {entry.attrib["weapontype"]: float(entry.attrib["act_animation_time"])
                   for entry in event_data.findall("ActAniTime")}
            rank = fields["Rank"]
            if (len(projectiles) != 1 or projectiles[0].get("ProjectileType") != "guided"
                    or set(act) != {"1", "5"} or fields["WeaponAllowed"] != "1hs,sta"
                    or fields["TargetType"] != "oneclick" or fields["Stance"] != "combat" or rank in ranks):
                raise ValueError(f"指定法术原弹道、武器或阶数有变：{action}")
            arrow = projectiles[0].attrib
            ranks[rank] = {"source_action_id": action, "energy": int(fields["ENCost"]),
                           "apply_ratio": float(fields["ApplyRate"]), "reach": float(fields["Range"]),
                           "cast_seconds": float(fields.get("CastingTime", "0")),
                           "act_by_weapon": {"1hs": act["1"], "sta": act["5"]},
                           "release_seconds": float(arrow["time"]),
                           "cooldown_seconds": float(fields["CoolTime"]), "flight_reach": float(arrow["ProjectileRange"]),
                           "speed": float(arrow["ProjectileSpeed"]) / units, "height": float(arrow["start_z"]) / units,
                           "resist": {"type": fields["ResistType"], "method": fields["ResistMethod"],
                                      "difficulty": int(fields["ResistDifficulty"])},
                           "critical_enabled": fields.get("CriticalEnable") == "True"}
        result["S_" + line] = ranks
    return result


def source_area_spells(talents, extensions, hits, buffs, units):
    result = {}
    for line in AREA_SPELL_LINES:
        ranks = {}
        for row in talents.findall(f"./TALENT[@TalentLine='{line}']"):
            fields = row.attrib
            action = fields["id"]
            ext = extensions.find(f"./TALENT[@id='{action}']")
            hit = hits.find(f"./TALENT_HIT[@id='{action}']")
            if hit.get("ref_id"):
                hit = hits.find(f"./TALENT_HIT[@id='{hit.attrib['ref_id']}']")
            act = {entry.attrib["weapontype"]: float(entry.attrib["act_animation_time"])
                   for entry in ext.findall("ActAniTime")}
            if (set(act) != {"1", "5"} or fields["WeaponAllowed"] != "1hs,sta"
                    or fields["EffectPoint"] != "hitcapsule" or fields["EffectTarget"] != "enemy"):
                raise ValueError(f"范围法术的原武器或判定方式有变：{action}")
            impacts = [{"seconds": float(segment.attrib["CheckTime"]),
                        "capsule": [float(value) / units for value in segment.findtext("Capsule").split()]}
                       for segment in hit.findall("HitSegment")]
            if not impacts or any(len(impact["capsule"]) != 7 for impact in impacts):
                raise ValueError(f"范围法术缺少原命中胶囊：{action}")
            rank = {"source_action_id": action, "energy": int(fields["ENCost"]),
                    "apply_ratio": float(fields["ApplyRate"]), "act_by_weapon": {"1hs": act["1"], "sta": act["5"]},
                    "resist": {"type": fields["ResistType"], "method": fields["ResistMethod"],
                               "difficulty": int(fields["ResistDifficulty"])},
                    "critical_enabled": fields.get("CriticalEnable") == "True", "impacts": impacts,
                    "separate_hits": fields.get("SeparateHit") == "True", "target_limit": int(fields.get("EffectLimit", "0")),
                    "motion": {"PS_area_fire": "fire", "PS_area_fire3_fast": "fire3_fast"}[fields["UseAni"]]}
            if fields.get("BuffCondition1") == "hit_this_talent":
                slow = buffs.find(f"./BUFF[@ID='{fields['Buff1']}']").attrib
                rank["slow"] = {"id": fields["Buff1"], "seconds": float(slow["Duration"]),
                                "factor": 1.0 + float(slow["ModMoveSpeed"]), "power": int(slow["StackPower"]),
                                "resist": {"type": slow["ResistType"], "method": slow["ResistMethod"],
                                           "difficulty": int(slow["ResistDifficulty"])}}
            if line == "52720":
                if fields.get("Buff1") != "3005" or fields.get("BuffCondition1") != "start_talent":
                    raise ValueError(f"连环爆破缺少原连招增益：{action}")
                rank["combo_buff_seconds"] = float(buffs.find("./BUFF[@ID='3005']").attrib["Duration"])
            ranks[fields["Rank"]] = rank
        result["S_" + line] = ranks
    return result


def magic_probe_profile(system, registry, talents, extensions, units):
    source_id = registry["S_50501"]["source_id"]
    matches = talents.findall(f"./TALENT[@id='{source_id}']")
    extension = extensions.find(f"./TALENT[@id='{source_id}']")
    if len(matches) != 1 or extension is None or matches[0].get("Category") != "magic":
        raise ValueError("缺少原版火焰箭")
    fields = matches[0].attrib
    projectiles = extension.findall("./Events/Act/Event[@type='projectile']")
    weapons = fields["WeaponAllowed"].split(",")
    act = {entry.attrib["weapontype"]: float(entry.attrib["act_animation_time"])
           for entry in extension.findall("ActAniTime")}
    if len(projectiles) != 1 or projectiles[0].get("ProjectileType") != "guided" or weapons != ["1hs", "sta"] or set(act) != {"1", "5"}:
        raise ValueError("火焰箭武器或弹道与源映射不符")
    arrow = projectiles[0].attrib
    item_data = re.sub(rb"<!--.*?-->", b"", (system / "xitem.xml").read_bytes(), flags=re.S)
    equipment = {}
    resist_items = dict(zip(("FR", "CR", "LR", "PR", "HR", "UR"),
                            ("9900022", "9900023", "9900014", "9900015", "9900016", "9900017"), strict=True))
    for item_id in ("64010309", "64010009", "64034617", *resist_items.values()):
        item = item_record(item_data, item_id).attrib
        equipment[item_id] = {
            "item_id": "I_" + item_id, "slot": item["slot"],
            "weapon_form": item.get("weapon_type", ""),
            "flow_stats": [int(item.get(key, 0)) for key in ("ModSTR", "ModDEX", "ModINT", "ModCON", "ModHPMax", "AP", "ModENMax")],
            "magic_min": int(item.get("magic_min_damage", 0)),
            "magic_max": int(item.get("magic_max_damage", 0)),
            "magic_armor_points": int(item.get("MagicAP", 0)),
            "resists": {code: int(item.get("Mod" + code, 0)) for code in resist_items},
        }
    if any(equipment[item]["resists"][code] <= 0 for code, item in resist_items.items()):
        raise ValueError("六系抗性对照装备的对应字段缺失")
    burn = read_source(system / "buff.xml").find("./BUFF[@ID='40322']")
    if burn is None or burn.get("ResistMethod") != "binary" or burn.get("ResistType") != "FR":
        raise ValueError("缺少原二元火抗对照")
    return {"skill_id": registry["S_50501"]["id"], "source_action_id": source_id,
            "weapon_forms": weapons, "energy": int(fields["ENCost"]), "apply_ratio": float(fields["ApplyRate"]),
            "reach": float(fields["Range"]), "cast_seconds": float(fields["CastingTime"]),
            "act_by_weapon": {"1hs": act["1"], "sta": act["5"]}, "release_seconds": float(arrow["time"]),
            "cooldown_seconds": float(fields["CoolTime"]), "flight_reach": float(arrow["ProjectileRange"]),
            "speed": float(arrow["ProjectileSpeed"]) / units, "height": float(arrow["start_z"]) / units,
            "equipment": equipment, "resist_items": resist_items,
            "burn_resist": {"type": burn.attrib["ResistType"], "method": burn.attrib["ResistMethod"],
                            "difficulty": int(burn.attrib["ResistDifficulty"])},
            "resist": {"type": fields["ResistType"], "method": fields["ResistMethod"],
                       "difficulty": int(fields["ResistDifficulty"])},
            "critical_enabled": fields.get("CriticalEnable") == "True"}


RESOURCE_MODIFIERS = (
    "ModHPRegen", "ModENRegen", "ModSTARegen", "ModHPRegenAmp", "ModENRegenAmp", "ModSTARegenAmp",
    "ModMoveSpeed", "ModBattleMoveSpeed", "ModAttackSpeed", "ModCastSpeed",
)


def resource_modifiers(fields):
    return {key: float(fields[key]) for key in RESOURCE_MODIFIERS if key in fields and float(fields[key]) != 0}


def guard_attack_fields(row):
    return {"source_guardable": row.get("Guardable") == "True",
            "crash": row.get("GuardCrashLevel", "PARTIAL").lower(),
            "partial_hit": row.get("PartialGuardHit") == "True",
            "perfect_only": row.get("PerfectGuardOnly") == "True",
            "category": row["Category"], "dodge_difficulty": int(row["DodgeDifficulty"])}


def guard_probe_profile(system, registry, items, talents):
    shield_id = registry["I_00000007"]["source_id"]
    shield = item_record(items, shield_id).attrib

    def talent(source_id):
        rows = talents.findall(f"./TALENT[@id='{source_id}']")
        if len(rows) != 1:
            raise ValueError(f"格挡测试的技能缺失或重号：{source_id}")
        return rows[0].attrib

    guard_weapons = {}
    guard_actions = {}
    for weapon, shield_action, weapon_action in (("1hs", "101050", "101060"), ("1hb", "102050", "102060")):
        actions = {}
        for mode, source_id in (("shield", shield_action), ("weapon", weapon_action)):
            row = talent(source_id)
            if row["SkillType"] != "guard" or row["WeaponAllowed"] != weapon or row["Stance"] != "combat" \
                    or row.get("NeedTraining") != "False":
                raise ValueError(f"非原基础格挡技能：{source_id}")
            actions[mode] = {"source_action_id": source_id, "stamina": int(row["STACost"])}
        guard_weapons[weapon] = weapon_action
        guard_actions[weapon] = actions
    ranks = []
    mastery = registry["S_10301"]
    for source_id in range(int(mastery["source_id"]), int(mastery["source_id"]) + 3):
        row = talent(str(source_id))
        if row["ExtraPassive"] != "GUARD":
            raise ValueError(f"防御专精原被动类型有变：{source_id}")
        ranks.append(int(row["ExtraPassiveParam"]))
    buffs = read_source(system / "buff.xml")
    bastion_line = registry["S_11501"]["source_id"]
    bastion_ranks = []
    for rank, row in enumerate(talents.findall(f"./TALENT[@TalentLine='{bastion_line}']"), 1):
        bastion = row.attrib
        buff_id = bastion["Buff1"]
        buff = buffs.find(f"./BUFF[@ID='{buff_id}']")
        if buff is None or buff.get("PassiveExtraAttrib") != "ABSOLUTE_GUARD":
            raise ValueError(f"缺少堡垒绝对格挡 Buff：{buff_id}")
        if int(bastion["Rank"]) != rank or bastion["Stance"] != "combat" or bastion.get("AvailableOnGuard") != "True" \
                or bastion.get("BuffCondition1") != "use_this_talent" or bastion.get("BuffEffectPoint1") != "self":
            raise ValueError(f"堡垒施放条件有变：{bastion['id']}")
        bastion_ranks.append({"source_action_id": bastion["id"], "source_buff_id": buff_id,
                              "weapon_forms": bastion["WeaponAllowed"].split(","), "energy": int(bastion["ENCost"]),
                              "stamina": int(bastion["STACost"]), "cooldown_seconds": float(bastion["CoolTime"]),
                              "duration_seconds": float(buff.attrib["Duration"]),
                              "physical_taken_amp": float(buff.attrib["ModPhysicAtkAmpForMe"]),
                              "magic_taken_amp": float(buff.attrib["ModMagicAtkAmpForMe"])})
    if len(bastion_ranks) != 3:
        raise ValueError("堡垒原阶数有变")
    if shield["armor_type"] != "shield" or shield["slot"] != "lweapon" \
            or talent(registry["S_12000"]["source_id"])["ExtraPassive"] != "USE_COUNTER":
        raise ValueError("盾牌或反击被动原配置有变")
    attacks = {}
    for source_id in ("50501", "10601", "40901"):
        attacks[source_id] = guard_attack_fields(talent(source_id))
    dodge_modifiers = {}
    for buff_id, suffix in (("3000", "DodgeAmp"), ("40009", "HitRateAmp")):
        buff = buffs.find(f"./BUFF[@ID='{buff_id}']")
        dodge_modifiers[buff_id] = {
            category.lower(): float(buff.attrib[f"Mod{category}{suffix}"])
            for category in ("Melee", "Range", "Magic")
        }
    return {"shield": {"item_id": registry["I_00000007"]["id"], "slot": shield["slot"],
                       "armor_type": shield["armor_type"], "flow_stats": [0, 0, 0, 0, 0, int(shield["AP"])],
                       "magic_armor_points": int(shield["MagicAP"])},
            "shield_items": [f"I_{int(source_id):08d}" for source_id in re.findall(
                rb'<ITEM\s+id="(\d+)"(?=[^>]*\barmor_type="shield")(?=[^>]*\bslot="lweapon")', items)],
            "weapon_forms": {registry["W_0001"]["id"]: "1hs", registry["W_0003"]["id"]: "1hb"},
            "guard_weapons": guard_weapons, "guard_actions": guard_actions, "mastery_ranks": ranks,
            "skills": {name: registry[skill_id]["id"] for name, skill_id in
                       (("mastery", "S_10301"), ("bastion", "S_11501"), ("counter", "S_12000"))},
            "bastion_ranks": bastion_ranks,
            "attacks": attacks, "dodge_modifiers": dodge_modifiers}


def equipment_effect_profile(system, items, registry):
    set_id = "1800395"
    original_set = read_source(system / "setitem.xml").find(f"./SETITEM[@id='{set_id}']")
    members = [original_set.attrib["itemid1"], original_set.attrib["itemid2"]]
    set_buff_id = original_set.attrib["buffid2"]
    buffs = read_source(system / "buff.xml")
    set_buff = buffs.find(f"./BUFF[@ID='{set_buff_id}']").attrib
    if set_buff["Type"] != "SETITEM" or float(set_buff["Duration"]) != -1:
        raise ValueError("缺少冰霜饰品的常驻套装配置")
    effects = {}
    gems = {}
    for gem_id in ("32524000", "32524001"):
        gem = item_record(items, gem_id).attrib
        trigger = buffs.find(f"./BUFF[@ID='{gem['GemEnchantBuff']}']").attrib
        effect_id = trigger["TriggeredBuff"]
        effects[effect_id] = dict(buffs.find(f"./BUFF[@ID='{effect_id}']").attrib)
        gems[gem_id] = {"item_id": registry[f"I_{int(gem_id):08d}"]["id"], "fields": dict(gem), "trigger": dict(trigger)}
    fixtures = {}
    for item_id in (*members, "100", "101"):
        project_id = registry[f"I_{int(item_id):08d}"]["id"]
        fixtures[item_id] = {"item_id": project_id, "fields": dict(item_record(items, item_id).attrib)}
    return {"sets": [{"id": set_id, "members": [fixtures[id]["item_id"] for id in members],
                      "count": 2, "buff": dict(set_buff)}],
            "gems": gems, "effects": effects}, fixtures


def equipment_upgrade_profile(system, items, registry, fixtures):
    agent_id = "39999004"
    agent = item_record(items, agent_id).attrib
    condition_table = read_source(system / "conditions_item.xml")
    targets = {}
    for source_id in ("100", "101"):
        fixture = fixtures[source_id]
        item = fixture["fields"]
        condition = condition_table.find(f"./CONDITIONS[@id='{item['condition']}']/CONDITION[@type='level']")
        if condition is None:
            raise ValueError(f"镶嵌样板武器缺少等级条件：{source_id}")
        targets[fixture["item_id"]] = {"level": int(condition.attrib["param1"]), "weapon": item["weapon_type"],
                                       "sockets": item["EquipEnchantSlot"]}
    if agent["EnchantCategory"] != "G" or any(row["level"] > int(agent["EnchantLimitLevel"]) for row in targets.values()):
        raise ValueError("镶嵌辅助剂不适用于样板武器")
    item_id = registry["I_62134900"]["source_id"]
    grade_rows = read_source(system / "enchant.xml").findall(f"./ENCHANT[@id='{item_id}']")
    grades = {"0": dict(item_record(items, item_id).attrib)}
    for row in grade_rows:
        grade = row.attrib["EnchantGrade"]
        if grade in grades:
            raise ValueError(f"逐件强化重复：{item_id} +{grade}")
        grades[grade] = dict(row.attrib)
    if set(grades) != {str(grade) for grade in range(16)}:
        raise ValueError("手套的原强化档位与核定的 +0 至 +15 不一致")
    return {"agent_item_id": registry[f"I_{int(agent_id):08d}"]["id"], "targets": targets,
            "grades": {registry["I_62134900"]["id"]: grades},
            "elemental_preview": elemental_enchant_profile(system, items)}


def elemental_enchant_profile(system, items):
    table = read_source(system / "ElementalEnchantTable.xml")
    stones = {}
    for row in table.findall("./ELEMENT_GEM/Item"):
        source_id, element = row.attrib["id"], row.attrib["element"]
        item_record(items, source_id)
        if source_id in stones or element in stones.values():
            raise ValueError(f"元素原石映射重复：{source_id} {element}")
        stones[source_id] = element
    tiers = {}
    for tier in table.findall("./TIER"):
        name = tier.attrib["name"]
        if name in tiers:
            raise ValueError(f"元素附魔品级重复：{name}")
        grades = {}
        for row in tier.findall("./EnchantTable"):
            grade = row.attrib["grade"]
            if grade in grades:
                raise ValueError(f"元素附魔等级重复：{name} {grade}")
            grades[grade] = {key: int(value) for key, value in row.attrib.items() if key != "grade"}
        if set(grades) != {str(grade) for grade in range(1, 11)}:
            raise ValueError(f"元素附魔档位不全：{name}")
        tiers[name] = grades
    if len(stones) != 6 or len(tiers) != 6:
        raise ValueError("元素附魔缺少原石或品级")
    return {"stones": stones, "tiers": tiers}


def resource_profile(server, system, items):
    const = (server / "script/Const.lua").read_bytes()
    keys = ("REGEN_TICK", "HP_REGEN_AMOUNT", "EN_REGEN_AMOUNT", "STA_REGEN_AMOUNT",
            "HP_REGEN_RATE_IN_COMBAT", "EN_REGEN_RATE_IN_COMBAT", "STA_REGEN_RATE_IN_COMBAT", "SITTING_REGEN_RATE")
    values = {}
    for key in keys:
        match = re.search(rb"(?m)^" + key.encode() + rb"\s*=\s*([\d.]+)\s*;", const)
        if match is None:
            raise ValueError(f"资源常量缺失：{key}")
        values[key] = float(match[1])
    # buff.xml 含旧式 XML 注释，沿用本导出的只读解析。
    buffs = read_source(system / "buff.xml")
    effects = {}
    for buff_id in ("1120", "1552", "2034"):
        row = buffs.find(f"./BUFF[@ID='{buff_id}']")
        if row is None:
            raise ValueError(f"速度样板缺少原 Buff：{buff_id}")
        effects[buff_id] = resource_modifiers(row.attrib)
    equipment = {}
    for item_id in ("64033111", "64033112", "64043500"):
        item = item_record(items, item_id).attrib
        equipment[item_id] = {"item_id": "I_" + item_id, "slot": item["slot"],
                              "resource_modifiers": resource_modifiers(item)}
    return {"constants": values, "buffs": effects, "equipment": equipment}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("game_server", type=Path)
    parser.add_argument("project", type=Path)
    args = parser.parse_args()
    with (ROOT / "渊猎_数值表_v0.1.csv").open(encoding="utf-8-sig", newline="") as source:
        rows = list(csv.DictReader(source))
    values = {row["id"]: row for row in rows}
    if len(values) != len(rows):
        raise ValueError("数值表 ID 重复")
    params = {key: float(values[key]["test_value"]) for key in PARAMETERS if values[key]["status"] == "test"}
    if not 0.0 < params.get("hunt_monster_size_multiplier", 0.0) <= 1.0:
        raise ValueError("统一试玩怪物尺寸倍率须在 (0, 1] 内")
    if len(params) != len(PARAMETERS) or any(not 0 < value < float("inf") for value in params.values()):
        raise ValueError("B2 测试数值缺失或超出范围")
    if params["atk_hit_count"] != 1:
        raise ValueError("B2 单次普攻仅支持一次有效命中")

    with (ROOT / "共享" / "ids" / "registry.csv").open(encoding="utf-8-sig", newline="") as source:
        rows = list(csv.DictReader(source))
    registry = {row["id"]: row for row in rows}
    if len(registry) != len(rows):
        raise ValueError("共享 ID 重复")
    system = args.game_server / "system"
    npc = read_source(system / "npc.xml")
    definitions = {}
    for role, key in (("normal", "M_118007"), ("elite", "M_111034")):
        source_id = registry[key]["source_id"]
        candidates = [node for node in npc.iter("NPC") if node.get("id") == source_id and node.get("Mode", "0") == "0"]
        if len(candidates) != 1:
            raise ValueError(f"怪物来源未找到或默认形态重复：{key}")
        row = candidates[0]
        definitions[role] = {"id": key, "source_id": source_id, "mesh_path": row.attrib["MeshPath"],
                             "death_pool": row.attrib["Item_Loot"], "huge": row.get("Huge", "False").lower() == "true",
                             "source_level": int(row.attrib["MinLevel"])}
    elite = definitions["elite"]
    part_key = f"{elite['id']}_horn"
    npc_id, part_id = registry[part_key]["source_id"].split(":")
    part = read_source(system / "bpart_reward.xml").find(f".//NPC[@id='{npc_id}']/BPART[@id='{part_id}']")
    meshes = read_source(system / "mesh_info.xml")
    mesh = meshes.find(f".//MeshInfo[@MeshName='{elite['mesh_path'].split('/')[-1]}']")
    if npc_id != elite["source_id"] or part is None or mesh is None or not mesh.findall(f".//Capsule[@LinkedBPart='{part_id}']"):
        raise ValueError("精英部位、奖励或碰撞引用缺失")
    elite.update({"part": part_key, "part_pool": part.attrib["loot"]})
    source_config = json.loads(Path(__file__).with_name("probe_config.json").read_text(encoding="utf-8"))
    units = source_config["source_units_per_meter"]
    for role, definition in definitions.items():
        row = next(node for node in npc.iter("NPC") if node.get("id") == definition["source_id"] and node.get("Mode", "0") == "0")
        mesh_name = definition["mesh_path"].split("/")[-1]
        group = meshes.find(f".//MeshInfo[@MeshName='{mesh_name}']/HitInfo/Group[@ID='{row.attrib['HitTestIndex']}']")
        if group is None or not group.findall("Capsule"):
            raise ValueError(f"缺少原命中体：{role}/{mesh_name}")
        scale = float(row.get("Scale", "1")) / units
        capsules = []
        for capsule in group.findall("Capsule"):
            x, y, z, xx, yy, zz, radius = map(float, capsule.text.split())
            capsules.append({"a": [x * scale, z * scale, -y * scale],
                             "b": [xx * scale, zz * scale, -yy * scale], "radius": radius * scale,
                             "horn": role == "elite" and capsule.get("LinkedBPart") == part_id})
        definition["capsules"] = capsules
        definition["rig_scale"] = float(row.get("Scale", "1"))
        definition["size_tier"] = "boss" if definition["huge"] else role
        if role == "elite":
            horn = next(capsule for capsule in group.findall("Capsule") if capsule.get("LinkedBPart") == part_id)
            # ColIndex 指向客户端命中特效胶囊，和服务端伤害胶囊用途不同。
            effect = mesh.find(f"./HitEffectInfo/Capsule[@ID='{horn.attrib['ColIndex']}']")
            if effect is None:
                raise ValueError("缺少原角命中特效胶囊")
            coordinates = list(map(float, effect.text.split()))
            definition["horn_effect"] = {"top_bone": effect.attrib["TopBone"], "bottom_bone": effect.attrib["BottomBone"],
                                         "top": coordinates[:3], "bottom": coordinates[3:6], "radius": coordinates[6]}
    loot_rows = {row.attrib["id"]: row for row in read_source(system / "loot.xml").iter("LOOT")}
    if {elite["part_pool"], elite["death_pool"], definitions["normal"]["death_pool"]} - loot_rows.keys():
        raise ValueError("怪物奖励池引用缺失")
    rewards = reward_config(system, values, registry, definitions, loot_rows)
    rewards["growth"] = {
        "weapon_id": registry["W_0001"]["id"],
        "skill_id": registry["S_0001"]["id"],
        "book_id": registry["I_90000001"]["id"],
        "intro_id": registry["I_90000004"]["id"],
        "source_pool": definitions["normal"]["death_pool"],
        "mastery_required": test_integer(values, "growth_sword_rank1_mastery"),
        "mastery_per_hit": test_integer(values, "growth_weapon_mastery_per_hit"),
        "common_xp_required": test_integer(values, "growth_common_xp_required"),
        "common_xp_per_kill": test_integer(values, "growth_common_xp_per_kill"),
        "live_progression": {
            "common_xp_required": formal_integer(values, "growth_live_common_xp_required"),
            "weapon_mastery_per_rank": formal_integer(values, "growth_live_weapon_mastery_per_rank"),
            "kill_points_per_monster_level": formal_integer(values, "growth_live_kill_points_per_monster_level"),
            "kill_points_cap": formal_integer(values, "growth_live_kill_points_cap"),
            "book_rates": {
                quality: {
                    kind: float(values[f"growth_live_{kind}_book_drop_max"]["formal_value"])
                    * float(values["growth_live_book_quality_decay"]["formal_value"]) ** index
                    for kind in ("weapon", "common")
                }
                for index, quality in enumerate(("white", "green", "blue", "purple", "orange"))
            },
        },
        "attack_bonus": test_integer(values, "growth_sword_rank1_attack"),
        "flow": {
            "sword_rank_step": float(values["growth_flow_sword_rank_step"]["test_value"]),
            "bow_rank_step": float(values["growth_flow_bow_rank_step"]["test_value"]),
            "hp_base": formal_integer(values, "growth_base_hp"),
            "attribute_base": formal_integer(values, "growth_base_attribute"),
            "attribute_per_level": formal_integer(values, "growth_attribute_per_level"),
            "first_attribute_level": formal_integer(values, "growth_first_attribute_level"),
            "hp_per_level": formal_integer(values, "growth_flow_hp_per_level"),
            "hp_per_breakthrough": formal_integer(values, "growth_flow_hp_per_breakthrough"),
            "toughness_per_rank": float(values["growth_flow_toughness_per_rank"]["test_value"]),
        },
        "skill_ratio": float(values["growth_sword_rank1_ratio"]["test_value"]),
        "cooldown_seconds": test_integer(values, "growth_sword_rank1_cooldown"),
        "bow": {
            "weapon_id": registry["W_0002"]["id"],
            "skill_id": registry["S_0002"]["id"],
            "book_id": registry["I_90000003"]["id"],
            "intro_id": registry["I_90000002"]["id"],
            "mastery_required": test_integer(values, "growth_bow_rank1_mastery"),
            "reach": test_integer(values, "growth_bow_reach"),
            "speed": test_integer(values, "growth_bow_speed"),
            "skill_ratio": float(values["growth_bow_skill_ratio"]["test_value"]),
            "shot_gap": float(values["growth_bow_skill_gap"]["test_value"]),
            "cooldown_seconds": test_integer(values, "growth_bow_skill_cooldown"),
            "switch_seconds": test_integer(values, "growth_weapon_switch_cooldown"),
        },
    }
    trial = {
        "quest_id": registry["Q_0002"]["id"],
        # 高阶试炼先复用已验证的遭遇模板。正式任务内容、奖励和对手另行配置。
        "breakthroughs": {
            str(level): {"quest_id": registry[f"Q_{quest:04d}"]["id"], "stage": stage}
            for level, quest, stage in zip(
                range(10, 80, 10), (2, 4, 5, 6, 7, 8, 9),
                ("铭骨", "铸躯", "凝核", "燃魂", "蜕形", "真魔", "渊魔"), strict=True
            )
        },
        "attack_bonus": test_integer(values, "growth_trial_breakthrough_attack"),
        "passive_id": registry["S_0003"]["id"],
        "passive_defense": test_integer(values, "growth_trial_passive_defense"),
        "inventory_slots": test_integer(values, "growth_trial_inventory_slots"),
        "rank_ratio_step": float(values["growth_trial_rank_ratio_step"]["test_value"]),
        "ranks": [],
    }
    mastery = test_integer(values, "growth_trial_extra_mastery")
    for first_book, count, first_rank, skill, weapon in (
        (11, 3, 1, "S_0003", None),
        (5, 3, 2, "S_0001", "W_0001"),
        (8, 3, 2, "S_0002", "W_0002"),
    ):
        for offset in range(count):
            trial["ranks"].append({
                "book_id": registry[f"I_{90000000 + first_book + offset:08d}"]["id"],
                "skill_id": registry[skill]["id"],
                "weapon_id": registry[weapon]["id"] if weapon else "",
                "rank": first_rank + offset,
                "mastery_required": mastery if weapon else 0,
            })
    rewards["growth"]["trial"] = trial
    rewards["growth"]["books"] = {
        "fragment_id": registry["I_90000014"]["id"],
        "recycle_yield": test_integer(values, "growth_book_recycle_yield"),
        "compose_cost": test_integer(values, "growth_book_compose_cost"),
        "compose_only_sample": registry["I_90000010"]["id"],
    }
    if not 0 < rewards["growth"]["books"]["recycle_yield"] < rewards["growth"]["books"]["compose_cost"]:
        raise ValueError("阶书分解产量必须大于零且小于合成成本")
    target = args.project / "b2_combat_config.json"
    hit_table = read_source(system / "talent_hit_info.xml")
    talent_table = read_source(system / "talent.xml")
    skill_rules = source_skill_rules(talent_table)
    sword_attacks = {}
    for source_id, clip in (("101001", "attack"), ("101002", "attack_second"), ("101003", "attack_third"),
                            ("101004", "attack_fourth"), ("101005", "attack_fifth")):
        hits = hit_table.findall(f".//TALENT_HIT[@id='{source_id}']/HitSegment")
        if len(hits) != 1:
            raise ValueError(f"单手剑普攻必须有一条原命中记录：{source_id}")
        talents = talent_table.findall(f".//TALENT[@id='{source_id}']")
        if len(talents) != 1:
            raise ValueError(f"单手剑普攻必须有一条服务端技能记录：{source_id}")
        ratio = float(talents[0].attrib["ApplyRate"])
        if not math.isfinite(ratio) or ratio <= 0:
            raise ValueError(f"单手剑普攻倍率无效：{source_id}")
        sword_attacks[source_id] = {"source_action_id": source_id, "clip": clip,
                                    "hit_seconds": float(hits[0].attrib["CheckTime"]), "apply_ratio": ratio}
    ext_table = read_source(system / "talent_ext.xml")
    massive_strike = massive_strike_profile(args.game_server, registry, talent_table, ext_table, hit_table, units)
    magic_probe = magic_probe_profile(system, registry, talent_table, ext_table, units)
    flow_kits = json.loads((Path(__file__).with_name("flow_kits.json")).read_text(encoding="utf-8"))["kits"]
    flow_item_data = re.sub(rb"<!--.*?-->", b"", (system / "xitem.xml").read_bytes(), flags=re.S)
    wear_conditions = read_source(system / "conditions_item.xml")
    wear_levels = {row.attrib["id"]: max(int(condition.attrib["param1"]) for condition in row.findall("./CONDITION[@type='level']"))
                   for row in wear_conditions.findall("CONDITIONS") if row.find("./CONDITION[@type='level']") is not None}
    rewards["growth"]["equipment_level_by_item"] = {
        f"I_{int(source_id):08d}": wear_levels[condition.decode()]
        for source_id, condition in re.findall(rb'<ITEM\s+id="(\d+)"[^>\r\n]*?\bcondition="(\d+)"', flow_item_data)
        if condition.decode() in wear_levels
    }
    (rewards["growth"]["shared_skill_wear"],
     rewards["growth"]["source_skill_prerequisites"]) = defender_learning_rules(talent_table, registry, skill_rules)
    rewards["growth"]["source_growth_catalog"] = source_growth_catalog(talent_table, skill_rules, registry)
    rewards["growth"]["staged_book_plan"] = staged_book_plan(rewards["growth"]["source_growth_catalog"])
    rewards["growth"]["staged_book_ranks"] = staged_book_ranks(
        rewards["growth"]["source_growth_catalog"], registry, rewards["growth"]["mastery_required"])
    growth_catalog = rewards["growth"]["source_growth_catalog"]
    early_lines = (("12100", "10901", "12000", "10701", "12600", "10601")
                   + HEAVY_MELEE_LINES + SORCERER_BOOK_LINES + DUAL_PIERCE_LINES + DUAL_PIERCE_PASSIVES)
    early_ranks = staged_book_ranks(growth_catalog, registry, rewards["growth"]["mastery_required"], early_lines)
    bow_projects, bow_books = project_bow_skills(talent_table, values, registry, rewards["growth"]["mastery_required"])
    early_ranks.update(bow_books)
    rewards["growth"]["project_bow_skills"] = bow_projects
    by_action = {variants[0]["source_id"]: (growth_catalog[line]["skill_id"], int(rank), variants[0])
                 for line in early_lines for rank, variants in growth_catalog[line]["ranks"].items()}
    for skill, rank, variant in by_action.values():
        required = variant["prerequisite_source_id"]
        if required:
            required_skill, required_rank, _ = by_action[required]
            rewards["growth"]["source_skill_prerequisites"].setdefault(skill, {})[str(rank)] = {
                "skill_id": required_skill, "rank": required_rank}
    rewards["growth"]["early_book_ranks"] = early_ranks
    rewards["growth"]["dual_pierce_passives"] = {}
    for line, keys in (("31400", ("ModSTAMax", "ModPhysicAtkAmpForMe", "ModMagicAtkAmpForMe")),
                       ("31700", ("ModCriticalPhysic", "ModCriticalMagic"))):
        rows = talent_table.findall(f"./TALENT[@TalentLine='{line}']")
        rewards["growth"]["dual_pierce_passives"]["S_" + line] = {
            row.attrib["Rank"]: {key: float(row.attrib[key]) for key in keys} for row in rows}
    affinity = talent_table.findall("./TALENT[@TalentLine='53700']")
    rewards["growth"]["magic_affinity"] = {row.attrib["Rank"]: float(row.attrib["ModMagicAtkAmp"]) for row in affinity}
    for skill, ranks in rewards["growth"]["staged_book_ranks"].items():
        rewards["growth"]["shared_skill_wear"][skill] = {rank: info["weapon_ids"] for rank, info in ranks.items()}
    rewards["growth"]["staged_book_sources"] = {
        "107003": {"min_level": 0, "max_level": 0, "mode": "guarantee", "title": "苔蜘蛛",
                   "books": ["I_91011601", "I_91010801"]},
        "111034": {"min_level": 11, "max_level": 0, "mode": "random", "title": "克拉瑟斯",
                   "books": ["I_91011602", "I_91010802"]},
        "118640": {"min_level": 31, "max_level": 0, "mode": "random", "title": "克里普战士",
                   "books": ["I_91011602", "I_91010802"]},
        "119104": {"min_level": 31, "max_level": 0, "mode": "random", "title": "黑克里普",
                   "books": ["I_91011603", "I_91010803"]},
    }
    rewards["growth"]["wear_test_armor"] = [
        [row["id"], row["slot"], *[int(row.get(key, "0")) for key in
          ("ModSTR", "ModDEX", "ModINT", "ModCON", "ModHPMax", "AP")]]
        for row in (item_record(flow_item_data, str(source_id)).attrib for source_id in range(9800195, 9800199))
    ]
    rewards["growth"]["flow"]["energy_by_item"] = {
        "I_" + row[0]: int(item_record(flow_item_data, row[0]).get("ModENMax", "0"))
        for kit in flow_kits for row in kit["items"]
    }
    rewards["growth"]["flow"]["magic_armor_by_item"] = {
        "I_" + row[0]: int(item_record(flow_item_data, row[0]).get("MagicAP", "0"))
        for kit in flow_kits for row in kit["items"]
    }
    resources = resource_profile(args.game_server, system, flow_item_data)
    guard_probe = guard_probe_profile(system, registry, flow_item_data, talent_table)
    equipment_effects, effect_fixtures = equipment_effect_profile(system, flow_item_data, registry)
    rewards["growth"]["flow"]["equipment_effects"] = equipment_effects
    rewards["growth"]["flow"]["equipment_upgrade"] = equipment_upgrade_profile(
        system, flow_item_data, registry, effect_fixtures)
    rewards["growth"]["flow"]["resource_modifiers_by_item"] = {
        "I_" + row[0]: resource_modifiers(item_record(flow_item_data, row[0]).attrib)
        for kit in flow_kits for row in kit["items"]
    }
    base_bow = talent_table.find(".//TALENT[@id='106001']")
    base_arrow = ext_table.findall(".//TALENT[@id='106001']/Events/Act/Event[@type='projectile']")
    if base_bow is None or len(base_arrow) != 1 or base_arrow[0].get("ProjectileType") != "missile":
        raise ValueError("原版弓普攻缺少单枚直线箭证据")
    arrow = base_arrow[0].attrib
    bow_source_probe = {
        "source_id": base_bow.attrib["id"], "motion": base_bow.attrib["CastingAni"],
        "launch_after_act": float(arrow["time"]), "reach": float(arrow["ProjectileRange"]),
        "speed": float(arrow["ProjectileSpeed"]) / units,
    }
    guardian = npc.find(".//NPC[@id='116613']")
    if guardian is None or guardian.get("MinLevel") != "40" or guardian.get("MaxLevel") != "40":
        raise ValueError("40 级承伤对照缺少原火之守护者")
    armor_source_probe = {"source_id": guardian.attrib["id"], "source_level": int(guardian.attrib["MinLevel"]),
                         "damage": int(guardian.attrib["MinDamage"])}
    # 同档头部位置，避免用整套件数及套装效果放大甲种差异。
    item_data = re.sub(rb"<!--.*?-->", b"", (system / "xitem.xml").read_bytes(), flags=re.S)
    source_items = {item_id: item_record(item_data, item_id).attrib
                    for item_id in ("64043100", "64043600", "64044100", "64044600", "9900022")}
    armor_source_probe["heads"] = [
        {"id": item_id, "armor_type": fields["armor_type"], "ap": int(fields["AP"]),
         "magic_ap": int(fields["MagicAP"])}
        for item_id, fields in source_items.items() if fields.get("condition") == "40" and fields.get("tier") == "Legendary"
    ]
    if len(armor_source_probe["heads"]) != 4:
        raise ValueError("护甲对照需要四件同为原 40 级 Legendary 的头部装备")
    fire = read_source(system / "buff.xml").find(".//BUFF[@ID='40322']")
    if fire is None or fire.get("ResistType") != "FR" or fire.get("ResistMethod") != "binary":
        raise ValueError("火抗对照缺少原二元抵抗记录")
    armor_source_probe["fire_resist"] = {"item_id": "9900022", "points": int(source_items["9900022"]["ModFR"]),
                                        "buff_id": fire.attrib["ID"], "difficulty": int(fire.attrib["ResistDifficulty"])}
    bow_id = registry["S_190540"]["source_id"]
    talent = talent_table.find(f".//TALENT[@id='{bow_id}']")
    extension = ext_table.find(f".//TALENT[@id='{bow_id}']")
    if talent is None or extension is None or talent.get("TargetType") != "oneclick" or talent.get("WeaponAllowed") != "bow":
        raise ValueError("缺少原弓附带技或目标类型有变")
    release = extension.findall("./Events/Act/Event[@type='projectile']")
    act = extension.find("./ActAniTime")
    if len(release) != 1 or act is None or release[0].get("ProjectileType") != "guided":
        raise ValueError("原弓附带技必须有一个锁定弹道事件")
    event = release[0].attrib
    bow_trial = {
        "skill_id": registry["S_190540"]["id"], "source_action_id": bow_id, "weapon_id": registry["W_0002"]["id"],
        "reach": float(talent.attrib["Range"]), "stamina": int(talent.attrib["STACost"]),
        "cooldown_seconds": float(talent.attrib["CoolTime"]), "cast_seconds": float(talent.attrib["CastingTime"]),
        "act_seconds": float(act.attrib["act_animation_time"]), "release_seconds": float(event["time"]),
        "speed": float(event["ProjectileSpeed"]) / units, "flight_reach": float(event["ProjectileRange"]),
        "height": float(event["start_z"]) / units, "apply_ratio": float(talent.attrib["ApplyRate"]),
    }
    extra_weapons = extra_weapon_basics(registry, talent_table, ext_table, hit_table, flow_item_data, units)
    extra_weapons["W_0003"]["intro_id"] = registry["I_90000018"]["id"]
    extra_weapons["W_0005"]["intro_id"] = registry["I_90000019"]["id"]
    extra_weapons["W_0007"]["intro_id"] = registry["I_90000020"]["id"]
    extra_weapons["W_0006"]["intro_id"] = registry["I_90000021"]["id"]
    extra_weapons["W_0008"]["intro_id"] = registry["I_90000022"]["id"]
    rewards["growth"]["extra_weapons"] = extra_weapons
    plains = plains_source_config(args.game_server, registry, meshes, units, values, talent_table)
    early_trials = early_trial_profiles(args.game_server, registry, npc, plains["monster"], talent_table, hit_table, units)
    staged_monsters = staged_book_monsters(npc, definitions["normal"], registry, units)
    source_profiles = {}
    for role, ident in {"normal": definitions["normal"]["source_id"], "elite": elite["source_id"],
                        "spider03": registry["M_107003"]["source_id"],
                        **{role: row["source_id"] for role, row in staged_monsters.items()}}.items():
        row = next(row for row in npc.findall("NPC") if row.get("id") == ident and row.get("Mode", "0") == "0")
        source_profiles[role] = monster_combat_stats(row, units)
        if min(source_profiles[role][key] for key in ("hp", "source_level", "damage", "speed")) <= 0:
            raise ValueError(f"怪物数值缺项：{ident}")
    numeric_catalog = {}
    for row in npc.findall("NPC"):
        if row.get("Type", "").lower() != "monster":
            continue
        key = row.attrib["id"]
        numeric_catalog.setdefault(key, []).append({"mode": row.get("Mode", "0"),
            "mesh": row.get("MeshName", ""), "fields": dict(row.attrib)})
    (args.project / "source_monster_catalog.json").write_text(json.dumps(numeric_catalog, ensure_ascii=False,
                                                                          separators=(",", ":")), encoding="utf-8")
    hunters = additional_hunters(npc, meshes, registry, units)
    target.write_text(json.dumps({"params": params, "definitions": definitions, "sword_attacks": sword_attacks,
                                  "staged_book_monsters": staged_monsters, "source_monster_profiles": source_profiles,
                                  "plains_source_quest": plains, "early_trials": early_trials,
                                  "additional_hunters": hunters, "starter_hunters": starter_hunters(hunters, registry, values),
                                  "hunt_size_by_tier": {tier: float(values[f"hunt_size_{tier}"]["formal_value"])
                                                    for tier in ("normal", "elite", "boss")},
                                  "hunt_regional_aggro_radius": float(values["hunt_regional_aggro_radius"]["formal_value"]),
                                  "copper_route": copper_route(args.game_server, registry, units, values),
                                  "bow_trial": bow_trial, "bow_source_probe": bow_source_probe,
                                  "armor_source_probe": armor_source_probe, "massive_strike": massive_strike,
                                  "magic_probe": magic_probe,
                                  "source_spell_ranks": source_spell_ranks(talent_table, ext_table, units),
                                  "source_area_spell_ranks": source_area_spells(
                                      talent_table, ext_table, read_source(system / "talent_hit_info.xml"),
                                      read_source(system / "buff.xml"), units),
                                  "resources": resources, "guard_probe": guard_probe,
                                  "equipment_effect_fixtures": effect_fixtures,
                                  "source_skill_rules": skill_rules,
                                  "defender_combo_fixture": defender_combo_fixture(talent_table, ext_table, hit_table),
                                  "defender_combo_ranks": defender_combo_ranks(
                                      registry, talent_table, ext_table, hit_table, units, read_source(system / "buff.xml"))},
                                 ensure_ascii=False), encoding="utf-8")
    (args.project / "c1_reward_config.json").write_text(json.dumps(rewards, ensure_ascii=False), encoding="utf-8")
    print(json.dumps(definitions, ensure_ascii=False))


if __name__ == "__main__":
    main()
