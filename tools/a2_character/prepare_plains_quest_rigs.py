"""将泰雷斯原任务的人物与蜘蛛资源生成到本机试玩工程。"""

import argparse
import json
import os
import re
import sys
from pathlib import Path
from xml.etree import ElementTree

from PIL import Image

from export_ani_probe import MONSTER_CLIPS, export_clip, make_bones, mesh_parts, read_mesh
from prepare_hunt_materials import bind_parts, extract


def prepare(client, conversion):
    source = conversion / "plains_107081_source"
    source.mkdir(exist_ok=True)
    project = conversion / "a1_map"
    parser = conversion / "elu_parser"
    sys.path.insert(0, str(parser / "EluLibrary"))
    os.chdir(parser)
    probe = conversion / "a0_probe"
    spider = "Monster/spider03/spider03"
    randy = "NPC/hm_fighter/hm_fighter"
    sword = "weapons/1hd_07"
    ore = "NPC/gathering_ore/gathering_ore"
    idle = "Player/hm/ani/hm_none_idle_npc10.elu.ani"
    outfit = {
        "Player/hm/hm_face_01": {"face", "eye"},
        "Player/hm/hm_hair_01": {"hair"},
        "Player/hm/hm_cloth_armor_novice_01": {"legs_item", "feet_item"},
        "Player/hm/hm_cloth_armor_novice_02": {"chest_item"},
    }
    jobs = [spider, randy, sword, ore, *outfit]
    requests = {mesh + suffix for mesh in jobs for suffix in (".elu", ".elu.xml")}
    requests.update(f"{spider}_{clip}.elu.ani" for clip in MONSTER_CLIPS["spider03"].values())
    extract(client, probe, source, requests | {idle})
    texture_paths = {}
    for line in (probe / "fileindex.txt").read_text(encoding="utf-8-sig").splitlines():
        if match := re.fullmatch(r"\S+ (.+\.dds) \d+ -?\d+", line, re.IGNORECASE):
            entry = match.group(1)
            texture_paths.setdefault(Path(entry).name.casefold(), set()).add(entry)
    tables = {}
    for mesh in jobs:
        table = []
        for material in ElementTree.parse(source / (mesh + ".elu.xml")).findall("./MATERIALLIST/MATERIAL"):
            diffuse = material.findtext(".//DIFFUSEMAP", "").strip()
            matches = texture_paths.get(Path(diffuse).name.casefold(), set()) if diffuse else set()
            if diffuse and len(matches) != 1:
                raise ValueError(f"泰雷斯材质无法唯一定位：{mesh}/{diffuse} {matches}")
            if not matches:
                table.append({"cutout": 0.0})
                continue
            entry = next(iter(matches))
            extract(client, probe, source, [entry])
            filename = "plains_" + Path(entry).name.casefold() + ".png"
            target = project / "hunt_textures" / filename
            target.parent.mkdir(exist_ok=True)
            with Image.open(source / entry) as image:
                image.convert("RGBA").save(target)
            table.append({"texture": "res://hunt_textures/" + filename,
                          "cutout": int(material.findtext(".//ALPHATESTVALUE", "0")) / 255.0})
        tables[mesh] = table

    for mesh, filename in ((sword, "pirate_sword_mesh.json"), (ore, "copper_vein_mesh.json")):
        path = source / (mesh + ".elu")
        nodes = read_mesh(path)
        if mesh == ore:
            # 矿脉渲染使用绑定姿态，将分件父链烘入静态顶点。
            ids, _ = make_bones(nodes)
            parts = mesh_parts(nodes, ids, rigid_parts=True)
        else:
            parts = mesh_parts(nodes)
        bind_parts(parts, path, tables[mesh])
        (project / filename).write_text(json.dumps(parts, allow_nan=False, separators=(",", ":")), encoding="utf-8")

    for mesh, output, clips, extra in (
        (spider, "b2_spider03_rig.json", {name: f"{spider}_{value}.elu.ani" for name, value in MONSTER_CLIPS["spider03"].items()},
         {"monster": "spider03"}),
        (randy, "plains_randy_rig.json", {"idle": idle}, {}),
    ):
        nodes = read_mesh(source / (mesh + ".elu"))
        ids, bones = make_bones(nodes)
        parts = mesh_parts(nodes, ids, None if mesh == spider else {"hands"}, rigid_parts=True)
        bind_parts(parts, source / (mesh + ".elu"), tables[mesh])
        if mesh == randy:
            for garment, names in outfit.items():
                path = source / (garment + ".elu")
                pieces = mesh_parts(read_mesh(path), ids, names)
                if not pieces:
                    raise ValueError(f"兰迪外观分件未导出：{garment}")
                bind_parts(pieces, path, tables[garment])
                parts.extend(pieces)
        result = {"units": 100, "bones": bones, "parts": parts, "clips": {
            key: export_clip(source / path, ids) for key, path in clips.items()}, **extra}
        (project / output).write_text(json.dumps(result, allow_nan=False, separators=(",", ":")), encoding="utf-8")
        print("PLAINS RIG", output, "parts", len(parts), "clips", len(clips))


if __name__ == "__main__":
    arguments = argparse.ArgumentParser(description=__doc__)
    arguments.add_argument("client", type=lambda path: Path(path).resolve(strict=True))
    arguments.add_argument("conversion", type=lambda path: Path(path).resolve(strict=True))
    cfg = arguments.parse_args()
    prepare(cfg.client, cfg.conversion)
