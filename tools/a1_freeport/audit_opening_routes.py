"""核查开局三地的入口、任务依赖和泰雷斯首段坐标。"""

import argparse
import csv
import json
import math
from pathlib import Path
import re
from xml.etree import ElementTree as XML


WORKSPACE = Path(__file__).resolve().parents[2]
OPENING_FIELDS = ("3", "109", "109001", "107")
QUESTS = ("109051", "107081", "107082", "107083", "107051", "107054", "107055", "107057", "107044", "107047")


def read_xml(path):
    raw = path.read_bytes()
    encoding = "cp949" if b"euc-kr" in raw[:120].lower() else "utf-8-sig"
    # 原包个别注释含 XML 禁用字符。仅移除注释，数据节点严格解析。
    source = re.sub(r"<!--.*?-->", "", raw.decode(encoding), flags=re.S)
    return XML.fromstring(source)


def unique(root, selector):
    matches = root.findall(selector)
    if len(matches) != 1:
        raise ValueError(f"{selector} 应为单条记录，找到 {len(matches)} 条")
    return matches[0]


def marker(root, key):
    return unique(root, f".//MARKER[@id='{key}']")


def coordinates(node):
    return [float(node.attrib[axis]) for axis in "xyz"]


def marker_offsets(anchor, position, units):
    dx, dy = (float(anchor.attrib[key]) for key in ("dir_x", "dir_y"))
    length = math.hypot(dx, dy)
    dx, dy = dx / length, dy / length
    x, y, _ = ((value - origin) / units for value, origin in zip(position, coordinates(anchor)))
    return {"east_m": round(x * dy - y * dx, 6), "inland_m": round(x * dx + y * dy, 6)}


def condition_tree(node):
    return {"tag": node.tag, **{k: v for k, v in node.attrib.items() if k != "comment"},
            "children": [condition_tree(child) for child in node]}


def quest_record(root, key):
    quest = unique(root, f"./QUEST[@id='{key}']")
    reward = unique(quest, "./REWARDS")
    return {"source_id": key, "display_level": int(quest.attrib["level"]), "condition": quest.get("condition"),
            "field_group": quest.get("field_group"), "rewarder": reward.attrib["rewarder"],
            "objectives": [{k: v for k, v in step.attrib.items() if k != "desc"}
                           for step in quest.findall("./OBJECTIVES/OBJECTIVE")],
            "rewards": [item.attrib for item in reward.findall("./REWARD")],
            "destroy_item": quest.get("destroy_item")}


def audit(source):
    system = source / "system"
    zones = read_xml(system / "zonelist.xml")
    field_list = read_xml(system / "fieldlist.xml")
    conditions = read_xml(system / "conditions.xml")
    quest_data = read_xml(system / "quest.xml")
    with (WORKSPACE / "共享/ids/registry.csv").open(encoding="utf-8-sig", newline="") as file:
        entries = list(csv.DictReader(file))
    registry = {row["id"]: row for row in entries}
    if len(registry) != len(entries):
        raise ValueError("注册表含重复 ID")

    def field(field_id):
        return read_xml(source / "field" / f"{field_id}.field.xml")

    opening = []
    links = []
    for field_id in OPENING_FIELDS:
        data = field(field_id)
        zone_id = unique(data, "./FIELDINFO").attrib["zone"]
        zone = unique(zones, f".//ZONE[@id='{zone_id}']")
        entries = [row["id"] for row in registry.values()
                   if row["type"] == "field" and row["source_id"] == field_id]
        if len(entries) != 1:
            raise ValueError(f"场地 {field_id} 应使用唯一项目 ID")
        declarations = field_list.findall(f"./FIELDLIST/FIELD[@id='{field_id}']")
        if not declarations:
            raise ValueError(f"主场地表未登记 {field_id}")
        opening.append({"id": entries[0], "field": field_id, "zone": zone_id, "resource": zone.attrib["file"],
                        "field_declarations": [node.attrib for node in declarations]})
        for sensor in data.iter("SENSOR"):
            for index, warp in enumerate(sensor.findall("./WARP"), 1):
                item = {"from_field": field_id, "sensor": sensor.attrib["id"], "branch": index,
                        "source_xyz": coordinates(sensor), "source_radius": float(sensor.attrib["radius"]),
                        "condition": warp.get("condition"), "warp_type": warp.get("warp_type"),
                        "gate_type": warp.get("gate_type"), "quest": warp.get("quest")}
                destination, landing = warp.get("field"), warp.get("marker")
                group_id = warp.get("field_group")
                if group_id:
                    group = unique(field_list, f".//FIELDGROUP[@id='{group_id}']")
                    destination, landing = group.attrib["start_field"], group.attrib["start_marker"]
                    if group.find(f"./FIELD[@id='{destination}']") is None:
                        raise ValueError(f"组 {group_id} 未登记起始场地 {destination}")
                    item["field_group"] = group_id
                if destination:
                    item.update({"to_field": destination, "to_marker": landing})
                    try:
                        item["landing_xyz"] = coordinates(marker(field(destination), landing))
                    except (FileNotFoundError, ValueError) as error:
                        item["unresolved"] = str(error)
                condition_id = item["condition"]
                if condition_id and condition_id not in ("0", "1"):
                    item["conditions"] = condition_tree(unique(conditions, f"./CONDITIONS[@id='{condition_id}']"))
                links.append(item)

    key = lambda link: (link["from_field"], link.get("to_field"), link.get("to_marker"))
    resolved = {key(link) for link in links if "landing_xyz" in link}
    required = {("3", "107", "2"), ("107", "3", "2"), ("3", "109", "2"), ("3", "109001", "2"),
                ("109", "3", "5"), ("109001", "3", "5"), ("109", "109001", "109059"),
                ("107", "1070460", "1"), ("107", "1070461", "1")}
    if missing := required - resolved:
        raise ValueError(f"开局关键入口缺少明确落点：{sorted(missing)}")

    quests = {quest_id: quest_record(quest_data, quest_id) for quest_id in QUESTS}
    app_quests = read_xml(source.parent / "AppServer/system/quest.xml")
    differing_quests = [quest_id for quest_id, record in quests.items()
                        if quest_record(app_quests, quest_id) != record]
    for record in quests.values():
        if condition_id := record["condition"]:
            record["conditions"] = condition_tree(unique(conditions, f"./CONDITIONS[@id='{condition_id}']"))

    plains = field("107")
    npc_id = registry["N_107206"]["source_id"]
    monster_id = registry["M_107003"]["source_id"]
    item_id = registry["I_00010019"]["source_id"]
    quest_id = registry["Q_107081"]["source_id"]
    first = quests[quest_id]
    npc_data = read_xml(system / "npc.xml")
    npc = unique(npc_data, f".//NPC[@id='{npc_id}']")
    if first["rewarder"] != f"107,{npc_id}" or npc.get("IType1") != "quest_begin" or npc.get("IAct1") != quest_id:
        raise ValueError("泰雷斯首段的接取和交付 NPC 必须与源表一致")
    objective, = first["objectives"]
    if objective["type"] != "COLLECT" or objective["param1"] != item_id or objective["field"] != "107":
        raise ValueError("泰雷斯首段的采集目标与注册表不符")
    npc_modes = [entry for entry in npc_data.findall(f".//NPC[@id='{monster_id}']")
                 if entry.get("Mode", "0") == "0"]
    spawn = [item for item in plains.iter("SPAWN") if item.find(f"./NPC[@id='{monster_id}']") is not None]
    monster, = npc_modes
    loot = unique(read_xml(system / "loot.xml"), f".//LOOT[@id='{monster.attrib['Item_Loot']}']")
    item = unique(loot, f"./ITEM[@id='{item_id}'][@quest='{quest_id}']")
    collect_count = int(objective["param2"])
    drop_quantity = tuple(int(item.get(key, "1")) for key in ("min", "max"))
    drop_rate = float(item.attrib["rate"])
    if first["destroy_item"] != item_id or collect_count <= 0 or not 0 < drop_rate <= 100 or drop_quantity != (1, 1):
        raise ValueError("泰雷斯首段收集、掉落或交付消耗规则与已核实版本不同")
    raw = (system / "xitem.xml").read_bytes()
    if not re.search(rb'<ITEM\s+id="' + item_id.encode() + rb'"\s', raw) or not spawn:
        raise ValueError("缺少任务物品或猎物出生点")

    units = float(json.loads(Path(__file__).with_name("probe_config.json").read_text(encoding="utf-8"))["source_units_per_meter"])
    anchor = marker(plains, "2")
    points = {}
    for name, marker_id in (("quest_npc", npc_id), ("objective", objective["marker"])):
        point = coordinates(marker(plains, marker_id))
        points[name] = {"marker": marker_id, "source_xyz": point, **marker_offsets(anchor, point, units)}
    points["spawns"] = [{"id": node.attrib["id"], "source_xyz": coordinates(node),
                         **marker_offsets(anchor, coordinates(node), units)} for node in spawn]
    cave_exits = []
    cave_landing = coordinates(marker(plains, "107046"))
    for cave in ("1070460", "1070461"):
        cave_field = field(cave)
        warp = unique(cave_field, ".//SENSOR[@id='1']/WARP[@field='107'][@marker='107046']")
        cave_exits.append({"field": cave, "sensor": "1", "condition": warp.get("condition"), "to_field": "107",
                           "to_marker": "107046", "landing_xyz": cave_landing})
    plains_expansion_links = []
    for link in links:
        destination = link.get("to_field")
        if link["from_field"] != "107" or destination not in ("108", "110", "113"):
            continue
        reverse = [(sensor, warp) for sensor in field(destination).iter("SENSOR")
                   for warp in sensor.findall("WARP") if warp.get("field") == "107"]
        if len(reverse) != 1 or "landing_xyz" not in link:
            raise ValueError(f"泰雷斯与 {destination} 缺少可核查的双向落点")
        sensor, warp = reverse[0]
        landing = coordinates(marker(plains, warp.attrib["marker"]))
        plains_expansion_links.append({
            "to_field": destination, "outgoing_sensor": link["sensor"],
            "outgoing_condition": link["condition"], "entry_marker": link["to_marker"],
            "source_xyz": link["source_xyz"], **marker_offsets(anchor, link["source_xyz"], units),
            "return_sensor": sensor.attrib["id"], "return_condition": warp.get("condition"),
            "return_marker": warp.attrib["marker"], "return_source_xyz": landing,
        })
    if {row["to_field"] for row in plains_expansion_links} != {"108", "110", "113"}:
        raise ValueError("泰雷斯公共扩展入口清点不全")
    return {"opening": opening, "links": links, "quests": quests, "app_quest_differences": differing_quests,
            "first_plains_route": {"quest_id": "Q_107081", "source_id": quest_id,
                                   "units_per_meter": units, "anchor_xyz": coordinates(anchor), "points": points,
                                   "loot_id": loot.attrib["id"], "loot_entry": item.attrib,
                                   "collection": {"required": collect_count, "rate": drop_rate, "quantity": drop_quantity[0],
                                                  "destroy_item": item_id}},
            "plains_expansion_links": plains_expansion_links, "cave_exits": cave_exits}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("game_server", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    result = audit(args.game_server)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"OPENING ROUTES PASS fields={len(result['opening'])} links={len(result['links'])} "
          f"quests={len(result['quests'])} plains_expansion_links={len(result['plains_expansion_links'])} "
          f"cave_exits={len(result['cave_exits'])}")
