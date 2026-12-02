"""从美服源目录和客户端归档准备技能树与装备图标。"""

import argparse
import csv
import json
import re
import subprocess
from pathlib import Path

from PIL import Image


ITEM_SLOTS = dict(zip(
    "head body feet hands leg lweapon rweapon finger neck charm face belt talisman title back face_deco".split(),
    "头盔 胸甲 靴子 手套 护腿 副手 武器 戒指 项链 饰品 面饰 腰带 护符 称号 背饰 脸部装饰".split(),
))
WEAPONS = dict(zip("1hs 1hb 1hp 2hd 2hb sta arc bow dwp".split(),
                   "单手剑 单手钝器 单手刺击武器 双手剑 双手钝器 法杖 弓 弓 双匕首".split()))
ARMORS = {"cloth": "布甲", "light": "轻甲", "medium": "中甲", "heavy": "板甲"}
TIERS = {"Common": "普通", "Rare": "稀有", "Treasure": "珍宝", "Legendary": "传奇", "Epic": "史诗"}
ITEM_NAMES = {
    "9": "训练剑", "73000": "海盗剑", "62134900": "龙骑兵板甲手套",
    "32524000": "冷气集中宝石一阶", "32524001": "冷气集中宝石二阶", "39999004": "宝石镶嵌辅助剂",
    "51500": "火焰原石", "51501": "冰霜原石", "51502": "剧毒原石",
    "51503": "雷电原石", "51504": "神圣原石", "51505": "暗影原石",
}
CRAFT_MATERIAL_NAMES = {
    "50011": "铜矿石", "50012": "铁矿石", "50013": "钢铁碎片",
    "50112": "韧皮", "50113": "厚皮", "50151": "榆木木材", "50152": "白蜡木木材",
    "50566": "引导石碎片", "50568": "坚韧蛛丝", "50576": "蜘蛛壳", "58101": "蜘蛛腿",
}


def guide_item_names():
    registry = Path(__file__).resolve().parents[2] / "共享" / "ids" / "registry.csv"
    with registry.open(encoding="utf-8-sig", newline="") as source:
        names = {row["id"]: row["purpose"] for row in csv.DictReader(source) if row["type"] == "item"}
    names.update({f"I_{int(source_id):08d}": name for source_id, name in CRAFT_MATERIAL_NAMES.items()})
    return names


def item_name(fields):
    source_id = fields["id"]
    if source_id in ITEM_NAMES:
        return ITEM_NAMES[source_id]
    slot = fields.get("slot", "").removeprefix("look_")
    kind = fields.get("type", "").lower()
    tier = TIERS.get(fields.get("tier"), "")
    category = {
        "weapon": WEAPONS.get(fields.get("weapon_type"), "武器"),
        "armor": ("盾牌" if fields.get("armor_type") == "shield" else
                  ARMORS.get(fields.get("armor_type"), "") + ITEM_SLOTS.get(slot, "防具")),
        "look": ITEM_SLOTS.get(slot, "外观") + "外观" if slot in ITEM_SLOTS else "外观",
        "enchant": "强化材料", "gemenchant": "镶嵌宝石",
        "gemextract": "宝石提取材料", "gemremove": "宝石移除材料",
    }.get(kind, "装备")
    return f"{tier}{category}（{source_id}）"


def run(client, conversion, catalog):
    probe = conversion / "a0_probe"
    stage = conversion / "skill_catalog_ui"
    target = conversion / "a1_map" / "hunt_interface"
    output_icons = target / "catalog_icons"
    output_icons.mkdir(parents=True, exist_ok=True)
    stage.mkdir(exist_ok=True)
    archive = {}
    for line in (probe / "fileindex.txt").read_text(encoding="utf-8-sig").splitlines():
        match = re.fullmatch(r"(\S+) (.+) \d+ -?\d+", line)
        if match and match[1].lower() == "data/interface.mrf":
            archive[match[2].lower()] = f"{match[1]}/{match[2]}"

    skills = json.loads((catalog / "skills.json").read_text(encoding="utf-8"))
    equipment = json.loads((catalog / "equipment.json").read_text(encoding="utf-8"))
    requests = set()

    def icon_key(field):
        path = field.lower().replace("\\", "/").removeprefix("data/interface/")
        entry = archive.get(path)
        if not entry or not path.startswith("icon/") or not re.fullmatch(r"[a-z0-9_.-]+", Path(path).name):
            return ""
        requests.add(entry)
        return Path(path).stem

    items = {}
    item_names = guide_item_names()
    for row in equipment["items"] + equipment["upgrade_items"]:
        fields = row["fields"]
        raw_id = fields["id"]
        if raw_id.isdecimal():
            project_id = f"I_{int(raw_id):08d}"
            item_names[project_id] = item_name(fields)
            key = icon_key(fields.get("icon", ""))
            if key:
                items[project_id] = key

    skill_names = dict(line.split(maxsplit=1) for line in
                       Path(__file__).with_name("skill_names_zh_cn.txt").read_text(encoding="utf-8").splitlines() if line.strip())
    skill_ids = {row["fields"]["id"]: (line, row["fields"].get("Rank", "1"))
                 for lines in skills["trees"].values() for line, rows in lines.items() for row in rows}
    trees = {}
    for style, lines in skills["trees"].items():
        trees[style] = []
        for line, rows in lines.items():
            ranks = {}
            for row in rows:
                fields = row["fields"]
                rank = int(fields.get("Rank", "1"))
                prerequisite = fields.get("TNeed_Talent", "")
                prerequisite_line, prerequisite_rank = skill_ids.get(prerequisite, ("", ""))
                prerequisite_name = (f"{skill_names[prerequisite_line]} {prerequisite_rank} 阶"
                                     if prerequisite_line in skill_names else "")
                ranks.setdefault(rank, []).append({
                    "id": fields["id"], "icon": icon_key(fields.get("icon", "")),
                    "weapons": [form for form in fields.get("WeaponAllowed", "").split(",") if form],
                    "prerequisite": prerequisite, "prerequisite_name": prerequisite_name,
                    "prerequisite_line": prerequisite_line,
                    "cooldown": fields.get("CoolTime", ""),
                })
            if line not in skill_names:
                raise ValueError(f"技能线 {line} 缺少中文名称")
            entry = {"line": line, "name": skill_names[line],
                     "passive": rows[0]["fields"].get("SkillType") == "passive", "ranks": ranks}
            if style == "ranger" and all(
                    row["fields"].get("validation", "").lower() == "false"
                    and not any(row["fields"].get(key) for key in ("WeaponAllowed", "UseAni", "CastingAni"))
                    for row in rows):
                entry["reference_only"] = True
            trees[style].append(entry)
    bow_actions = []
    for source_id, name in (("106001", "弓普攻"), ("190540", "快速箭")):
        fields = skills["outside_tree_candidates"][source_id][0]["fields"]
        bow_actions.append({"line": source_id, "name": name, "passive": False, "ranks": {
            "1": [{"id": source_id, "icon": icon_key(fields.get("icon", "")),
                   "weapons": ["bow"], "prerequisite": "", "cooldown": fields.get("CoolTime", "")}]
        }})
    shortcut = {
        "S_0001": icon_key("icon/T_10601.png"),
        "S_0002": icon_key("icon/T_40000.png"),
    }
    pending = sorted(entry for entry in requests if not (stage / entry).is_file())
    if pending:
        listing = stage / "archive_requests.txt"
        listing.write_text("\n".join(pending) + "\n", encoding="utf-8")
        helper = Path(__file__).with_name("ExtractRaiderz.java").resolve()
        subprocess.run(["java", "--enable-native-access=ALL-UNNAMED", f"-Djava.library.path={probe}",
                        "-cp", f"{probe / 'RZPacker.jar'};{probe / 'snappy-java-1.1.10.7.jar'}",
                        str(helper), str(client), str(stage), "--catalog-list", str(listing)],
                       cwd=client, check=True)
    for entry in sorted(requests):
        with Image.open(stage / entry) as image:
            image.convert("RGBA").save(output_icons / (Path(entry).stem.lower() + ".png"))
    (target / "skill_catalog.json").write_text(json.dumps(
        {"trees": trees, "bow_actions": bow_actions, "item_icons": items, "item_names": item_names,
         "shortcut_icons": shortcut},
        ensure_ascii=False), encoding="utf-8")
    print(f"SKILL CATALOG UI assets={len(requests)} item_ids={len(items)} "
          f"skill_lines={sum(map(len, trees.values()))}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("client", "conversion", "catalog"):
        parser.add_argument(name, type=lambda value: Path(value).resolve(strict=True))
    args = parser.parse_args()
    run(args.client, args.conversion, args.catalog)
