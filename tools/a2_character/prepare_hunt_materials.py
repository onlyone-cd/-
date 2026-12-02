"""从已提供的本地网格和材质表补齐统一试玩的动态材质。"""

import argparse
import json
import os
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path
from xml.etree import ElementTree

from PIL import Image

from export_bind_pose import read_mesh


def extract(client, probe, staging, entries):
    missing = sorted({entry for entry in entries if not (staging / entry).is_file()})
    if missing:
        tool = Path(__file__).resolve().parents[1] / "raiderz" / "ExtractRaiderz.java"
        subprocess.run(["java", "--enable-native-access=ALL-UNNAMED", f"-Djava.library.path={probe}",
                        "-cp", f"{probe / 'RZPacker.jar'};{probe / 'snappy-java-1.1.10.7.jar'}",
                        str(tool), str(client), str(staging), *missing], cwd=client, check=True)


def bind_parts(parts, mesh_path, materials):
    nodes = {node.NodeName: node for node in read_mesh(mesh_path)}
    for part in parts:
        node = nodes[part["name"]]
        groups = defaultdict(list)
        for polygon in node.PolygonTable:
            a, b, c = polygon.FaceSubDatas
            material_id = node.MaterialID if node.MaterialID >= 0 else polygon.MaterialID
            if not 0 <= material_id < len(materials):
                raise ValueError(f"{mesh_path.name}/{part['name']} 无对应材质 {material_id}")
            for corner in (a, c, b):
                uv = node.TexCoordTable[corner.uv]
                groups[material_id].append([corner.p, uv.X, uv.Y])
        if sum(len(group) for group in groups.values()) != len(part["faces"]):
            raise ValueError(f"{mesh_path.name}/{part['name']} 的导出面数不一致")
        part["surfaces"] = [{"corners": corners, **materials[index]} for index, corners in groups.items()]


def run(client, conversion, project):
    probe = conversion / "a0_probe"
    staging = conversion / "hunt_materials"
    staging.mkdir(exist_ok=True)
    by_name = defaultdict(list)
    for line in (probe / "fileindex.txt").read_text(encoding="utf-8-sig").splitlines():
        match = re.fullmatch(r"\S+ (.+) \d+ -?\d+", line)
        if match:
            entry = match.group(1)
            by_name[Path(entry).name.casefold()].append(entry)

    def find(name):
        candidates = by_name[Path(name).name.casefold()]
        if len(candidates) != 1:
            raise ValueError(f"材质依赖无法唯一定位：{name} {candidates}")
        return candidates[0]

    character = conversion / "a2_character" / "extracted"
    monster = conversion / "b2_monsters" / "extracted"
    weapon_sets = [("rig_probe.json", "hm", "16", "12"),
                   ("rig_female.json", "hf", "01", "17")]
    jobs = {}
    for filename, code, hair, face in weapon_sets:
        directory = character / "Player" / code
        jobs[filename] = [
            ("parts", directory / f"{code}.elu", {"chest", "legs", "feet", "hands", "legs_item", "chest_item"}),
            ("parts", directory / f"{code}_hair_{hair}.elu", {"hair"}),
            ("parts", directory / f"{code}_face_{face}.elu", {"face", "eye"}),
            ("armor", directory / f"{code}_heavy_scale.elu", None),
            ("sword", character / "weapons" / "1hd_01.elu", None),
        ]
    for kind in ("creepwarrior", "darkbinder"):
        jobs[f"b2_{kind}_rig.json"] = [("parts", monster / "Monster" / kind / f"{kind}.elu", None)]
    bow = character / "weapons" / "bow_goblin_arc.elu"
    meshes = {mesh for entries in jobs.values() for _, mesh, _ in entries} | {bow}
    definitions = {mesh: mesh.with_name(mesh.name + ".xml") for mesh in meshes}
    missing = {mesh: find(path.name) for mesh, path in definitions.items() if not path.is_file()}
    extract(client, probe, staging, missing.values())
    definitions.update({mesh: staging / entry for mesh, entry in missing.items()})
    tables = {}
    for mesh, definition in definitions.items():
        table = []
        for material in ElementTree.parse(definition).findall("./MATERIALLIST/MATERIAL"):
            diffuse = material.findtext(".//DIFFUSEMAP", "").strip()
            opacity = material.findtext(".//OPACITYMAP", "").strip()
            table.append({
                "texture": find(diffuse) if diffuse else "",
                "opacity": find(opacity) if opacity else "",
                "cutout": int(material.findtext(".//ALPHATESTVALUE", "0")) / 255.0,
            })
        tables[mesh] = table
    textures = {material[key] for table in tables.values() for material in table
                for key in ("texture", "opacity") if material[key]}
    landscape = {find("Teress_ground_k11.dds"): "field_grass.png",
                 find("Teress_ground_f06.dds"): "field_path.png",
                 find("Teress_stone_g01.dds"): "field_stone.png"}
    extract(client, probe, staging, textures | set(landscape))
    target = project / "hunt_textures"
    target.mkdir(exist_ok=True)
    for entry, filename in landscape.items():
        with Image.open(staging / entry) as image:
            image.convert("RGB").save(target / filename)
    written = set()
    for table in tables.values():
        for material in table:
            diffuse, opacity = material["texture"], material.pop("opacity")
            if not diffuse:
                continue
            filename = Path(diffuse).name.casefold()
            if material["cutout"] and opacity:
                filename += "__" + Path(opacity).name.casefold()
            filename += ".png"
            if filename not in written:
                with Image.open(staging / diffuse) as source:
                    image = source.convert("RGBA")
                if material["cutout"] and opacity:
                    with Image.open(staging / opacity) as mask:
                        image.putalpha(mask.convert("RGBA").getchannel("A").resize(image.size, Image.Resampling.BILINEAR))
                image.save(target / filename)
                written.add(filename)
            material["texture"] = "res://hunt_textures/" + filename
    for filename, entries in jobs.items():
        path = project / filename
        data = json.loads(path.read_text(encoding="utf-8-sig"))
        for key, mesh, selected in entries:
            bind_parts([part for part in data[key] if selected is None or part["name"] in selected], mesh, tables[mesh])
        if filename in {item[0] for item in weapon_sets}:
            sex = "male" if filename == "rig_probe.json" else "female"
            bow_rig = conversion / "a2_character" / f"bow_{sex}" / "rig_probe.json"
            data["textured_bow"] = json.loads(bow_rig.read_text(encoding="utf-8-sig"))["sword"]
            bind_parts(data["textured_bow"], bow, tables[bow])
        path.write_text(json.dumps(data, separators=(",", ":"), allow_nan=False), encoding="utf-8")
    print(f"HUNT MATERIALS PASS models={len(meshes)} textures={len(textures)}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("client", "conversion", "project"):
        parser.add_argument(name, type=lambda value: Path(value).resolve(strict=True))
    args = parser.parse_args()
    library = args.conversion / "elu_parser" / "EluLibrary"
    sys.path.insert(0, str(library))
    os.chdir(library.parent)
    run(args.client, args.conversion, args.project)
