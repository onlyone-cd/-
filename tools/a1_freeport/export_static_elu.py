"""从自由港原场景层级生成 Godot A1 静态几何、原色材质与碰撞。"""

import argparse
import json
import os
import sys
from collections import defaultdict
from pathlib import Path
from xml.etree import ElementTree as XML

from PIL import Image


ELU_HIDDEN = 0x0080
ELU_COLLISION = 0x2000

ROOTS = {"gate": "ingen_freeport_gate01.scene.xml", "bridge": "ingen_rguild_bridge_gh01.scene.xml",
         "smith_shop": "ingen_smith.scene.xml", "city": "ingen_freeport.scene.xml"}
PLAINS_ROOTS = {name: name + ".scene.xml" for name in
                ("teress_fense_k11", "teress_fense_k12", "teress_lantern_k01", "teress_rock_k03")}
CAMP_ROOTS = {name: name + ".scene.xml" for name in
              ("teress_house_09", "rengot_firewood_k01", "rengot_fence_k01")}
EMBER_ROOTS = {"teress_watchtower_01": "teress_watchtower_01.scene.xml"}
SITE_ROOTS = {name: name + ".scene.xml" for name in (
    "grandwall_gate_01_wall", "teress_warehouse01", "teress_tent_02", "ingen_street_stall_wood1",
    "ingen_house_k05", "teress_house_09", "rengot_cavern_k01", "teress_lantern_k01",
    "rengot_fence_k01", "rengot_firewood_k01")}
RIFT_ROOTS = {name: name + ".scene.xml" for name in ("teress_rock_k01", "teress_rock_k02", "article_bush01")}


def source_transform(common, point):
    if common is None:
        return point

    def read_vector(field, default):
        return list(map(float, common.findtext(field, default).split()))

    position = read_vector("POSITION", "0 0 0")
    forward = read_vector("DIRECTION", "0 1 0")
    up = read_vector("UP", "0 0 1")
    scale = read_vector("SCALE", "1 1 1")
    right = [forward[(i + 1) % 3] * up[(i + 2) % 3] - forward[(i + 2) % 3] * up[(i + 1) % 3]
             for i in range(3)]
    return [position[i] + sum(axis[i] * size * value for axis, size, value
                              in zip((right, forward, up), scale, point))
            for i in range(3)]


def read_mesh(path):
    from elumesh import FEluMesh

    mesh = FEluMesh(str(path))
    with mesh.EluFileStream as stream:
        if mesh.EluHeader.Signature != 0x0107F060 or mesh.EluHeader.Version != 0x5013:
            raise ValueError(f"此探针只支持已核验的 0x5013 格式：{path}")
        if stream.tell() != path.stat().st_size:
            raise ValueError(f"ELU 存在未读取的数据：{path}")
    return mesh.EluMeshNodes


def assemble(scene_path, files, project, units, mesh_cache, written_textures, include_opacity=False):
    materials = defaultdict(list)
    collision = []
    instances = 0

    def add_mesh(path, transforms):
        nonlocal instances
        instances += 1
        if path not in mesh_cache:
            definition = XML.parse(path.with_name(path.name + ".xml"))
            textures = [(node.findtext(".//DIFFUSEMAP"),
                         node.findtext(".//OPACITYMAP") if include_opacity else None)
                        for node in definition.findall("./MATERIALLIST/MATERIAL")]
            mesh_cache[path] = (read_mesh(path), textures)
        nodes, textures = mesh_cache[path]
        for node in nodes:
            hidden = bool(node.dwFlag & ELU_HIDDEN)
            collision_only = hidden and bool(node.dwFlag & ELU_COLLISION)
            if hidden and not collision_only:
                continue
            if node.ParentNodeID != -1:
                raise ValueError(f"此静态探针不处理 ELU 节点层级：{node.NodeName}")
            matrix = node.LocalMatrix

            def convert(point):
                # ELU 局部矩阵用行向量。子场景递归回到根后再换 Godot 坐标。
                location = [
                    point.X * getattr(matrix, f"_0{i}") + point.Y * getattr(matrix, f"_1{i}")
                    + point.Z * getattr(matrix, f"_2{i}") + getattr(matrix, f"_3{i}")
                    for i in range(3)
                ]
                for common in reversed(transforms):
                    location = source_transform(common, location)
                x, y, z = location
                return [round(x / units, 6), round(z / units, 6), round(-y / units, 6)]

            points = [convert(point) for point in node.PointsTable]
            for polygon in node.PolygonTable:
                if len(polygon.FaceSubDatas) != 3:
                    raise ValueError(f"非三角面：{node.NodeName}")
                a, b, c = polygon.FaceSubDatas
                corners = (a, c, b)
                if collision_only:
                    collision.extend(points[corner.p] for corner in corners)
                    continue
                material_id = node.MaterialID if node.MaterialID >= 0 else polygon.MaterialID
                texture = textures[material_id] if 0 <= material_id < len(textures) else (None, None)
                for corner in corners:
                    uv = node.TexCoordTable[corner.uv] if node.TexCoordTable else None
                    materials[texture].append([points[corner.p], [uv.X, uv.Y] if uv else [0, 0]])

    def visit_container(container, transforms, ancestry):
        for child in container:
            if child.tag not in ("ACTOR", "SCENEINSTANCE"):
                continue
            stack = (*transforms, child.find("COMMON"))
            filename = child.findtext("PROPERTY/FILENAME")
            if filename:
                path = files[filename.lower()]
                if filename.lower().endswith(".elu"):
                    add_mesh(path, stack)
                else:
                    visit_scene(path, stack, ancestry)
            nested = child.find("SCENE")
            if nested is not None:
                visit_container(nested, stack, ancestry)

    def visit_scene(path, transforms, ancestry):
        if path in ancestry:
            raise ValueError(f"场景存在循环依赖：{path}")
        visit_container(XML.parse(path).find("SCENE"), transforms, (*ancestry, path))

    visit_scene(scene_path, (), ())
    output = {"surfaces": [], "collision": collision, "instances": instances}
    for (texture, opacity), corners in materials.items():
        texture_path = ""
        if texture:
            relative = "source_textures/" + texture.lower() + (".cutout.png" if opacity else ".png")
            target = project / relative
            target.parent.mkdir(exist_ok=True)
            if target not in written_textures:
                with Image.open(files[texture.lower()]) as image:
                    if opacity:
                        with Image.open(files[opacity.lower()]) as mask:
                            color = image.convert("RGBA")
                            color.putalpha(mask.convert("L").resize(color.size, Image.Resampling.LANCZOS))
                            color.save(target)
                    else:
                        image.save(target)
                written_textures.add(target)
            texture_path = "res://" + relative
        surface = {"texture": texture_path, "corners": corners}
        if opacity:
            surface["alpha_cutout"] = True
            surface["alpha_threshold"] = 128
        output["surfaces"].append(surface)
    return output


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("parser", type=Path)
    args.add_argument("extracted", type=Path)
    args.add_argument("project", type=Path)
    selection = args.add_mutually_exclusive_group()
    selection.add_argument("--plains", action="store_true", help="导出泰雷斯首批摆件")
    selection.add_argument("--camp", action="store_true", help="导出伐木营的原木屋和柴堆")
    selection.add_argument("--ember", action="store_true", help="导出烬石首段哨塔")
    selection.add_argument("--ember-site", action="store_true", help="导出烬石城墙、街区建筑和街面")
    selection.add_argument("--rift", action="store_true", help="导出裂谷岩体和低灌木")
    cfg = args.parse_args()
    parser, extracted, project = [p.resolve() for p in (cfg.parser, cfg.extracted, cfg.project)]
    project.mkdir(parents=True, exist_ok=True)
    (parser.parent / "logs").mkdir(exist_ok=True)
    os.chdir(parser.parent)
    sys.path.insert(0, str(parser))
    probe = json.loads(Path(__file__).with_name("probe_config.json").read_text(encoding="utf-8-sig"))
    files = {}
    for file in extracted.rglob("*"):
        if file.is_file():
            key = file.name.lower()
            if key in files:
                raise ValueError(f"提取目录存在同名资源：{file} / {files[key]}")
            files[key] = file
    output, mesh_cache, written_textures = {}, {}, set()
    roots = SITE_ROOTS if cfg.ember_site else RIFT_ROOTS if cfg.rift else EMBER_ROOTS if cfg.ember else CAMP_ROOTS if cfg.camp else PLAINS_ROOTS if cfg.plains else ROOTS
    for key, name in roots.items():
        entry = assemble(files[name], files, project, probe["source_units_per_meter"], mesh_cache, written_textures, cfg.rift)
        faces = sum(len(surface["corners"]) for surface in entry["surfaces"]) // 3
        if not faces or (not (cfg.plains or cfg.camp or cfg.rift or cfg.ember_site) and not entry["collision"]):
            raise ValueError(f"缺少场景可见面或原碰撞：{name}")
        output[key] = entry
        print(key, entry["instances"], faces, len(entry["collision"]) // 3,
              "textured surfaces", sum(bool(surface["texture"]) for surface in entry["surfaces"]))
    if cfg.ember_site:
        for name in ("ingen_floor_stone_k05.tga.dds", "ingen_floor_stone_k05_nm.tga.dds"):
            with Image.open(files[name]) as image:
                image.save(project / (name + ".png"))
    target = "site_meshes.json" if cfg.ember_site else "rift_meshes.json" if cfg.rift else "ember_meshes.json" if cfg.ember else "camp_meshes.json" if cfg.camp else "plains_meshes.json" if cfg.plains else "a1_meshes.json"
    (project / target).write_text(json.dumps(output, separators=(",", ":")), encoding="utf-8")


if __name__ == "__main__":
    main()
