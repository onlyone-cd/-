"""按猎物配置导入同版模型、基础动作与贴图。"""

import argparse
import json
import re
import sys
from contextlib import chdir
from pathlib import Path
from xml.etree import ElementTree

from PIL import Image

from export_ani_probe import export_clip, make_bones, mesh_parts, read_mesh
from prepare_hunt_materials import bind_parts, extract


def prepare(client, conversion):
    stage = conversion / "additional_hunter_source"
    stage.mkdir(exist_ok=True)
    project = conversion / "a1_map"
    parser = conversion / "elu_parser"
    sys.path.insert(0, str(parser / "EluLibrary"))
    probe = conversion / "a0_probe"
    config = json.loads((project / "b2_combat_config.json").read_text(encoding="utf8"))
    archive = {}
    textures = {}
    for line in (probe / "fileindex.txt").read_text(encoding="utf-8-sig").splitlines():
        match = re.fullmatch(r"\S+ (.+) \d+ -?\d+", line)
        if match:
            path = match[1]
            archive[path.casefold()] = path
            if path.casefold().endswith(".dds"):
                textures.setdefault(Path(path).name.casefold(), set()).add(path)
    jobs = {}
    for value in config["additional_hunters"].values():
        rig = value["rig"]
        stem = f"{value['mesh_path']}/{rig}"
        mesh = archive[(stem + ".elu").casefold()]
        xml = archive[(stem + ".elu.xml").casefold()]
        actions = {}
        for label, names in {"idle": ("idle",), "walk": ("walk",), "run": ("run",),
                             "attack": ("atk1", "atk_1"), "death": ("die",)}.items():
            actions[label] = next(archive[key] for name in names
                                  if (key := f"{stem}_{name}.elu.ani".casefold()) in archive)
        jobs[rig] = (mesh, xml, actions)
    extract(client, probe, stage, sorted({part for mesh, xml, clips in jobs.values()
                                         for part in (mesh, xml, *clips.values())}))
    for rig, (mesh, xml, clips) in jobs.items():
        materials = []
        for material in ElementTree.parse(stage / xml).findall("./MATERIALLIST/MATERIAL"):
            diffuse = material.findtext(".//DIFFUSEMAP", "").strip()
            matches = textures.get(Path(diffuse).name.casefold(), set()) if diffuse else set()
            if diffuse and not matches:
                matches = textures.get(Path(diffuse).name.casefold() + ".dds", set())
            if diffuse and len(matches) != 1:
                raise ValueError(f"猎物贴图无法唯一定位：{rig}/{diffuse} {matches}")
            binding = {"cutout": int(material.findtext(".//ALPHATESTVALUE", "0")) / 255.0}
            if matches:
                entry = next(iter(matches))
                extract(client, probe, stage, [entry])
                path = f"hunt_textures/hunter_{Path(entry).name.lower()}.png"
                with Image.open(stage / entry) as image:
                    image.convert("RGBA").save(project / path)
                binding["texture"] = "res://" + path
            materials.append(binding)
        with chdir(parser):
            nodes = read_mesh(stage / mesh)
            ids, bones = make_bones(nodes)
            parts = mesh_parts(nodes, ids, rigid_parts=True,
                               repair_unweighted_mesh="wolf_boss" if rig == "wolf_boss" else None)
            motions = {key: export_clip(stage / path, ids) for key, path in clips.items()}
        bind_parts(parts, stage / mesh, materials)
        data = {"units": 100, "monster": rig, "bones": bones, "parts": parts, "clips": motions}
        (project / f"b2_{rig}_rig.json").write_text(
            json.dumps(data, allow_nan=False, separators=(",", ":")), encoding="utf8")
        print("猎物模型已导出", rig, len(parts), len(motions))


if __name__ == "__main__":
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("client", type=lambda path: Path(path).resolve(strict=True))
    args.add_argument("conversion", type=lambda path: Path(path).resolve(strict=True))
    options = args.parse_args()
    prepare(options.client, options.conversion)
