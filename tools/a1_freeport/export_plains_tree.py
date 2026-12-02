"""把已解出的泰雷斯树木 LOD0 和原纹理转换为本地 Godot 试玩资源。"""

import argparse
import json
import math
from pathlib import Path

from PIL import Image

BUCKEYE = "k_teress_californiabuckeye_rt"
ELMS = ("k_teress_elmstocky_rt", "k_teress_elmstocky_rt_2")
FIR = "rengot_douglasfir"


def indexed_surface(data, units):
    points, uv = data["points"], data["uv"]
    indexes = data["indices"]
    corners = []
    for i in range(0, len(indexes), 3):
        for index in (indexes[i], indexes[i + 2], indexes[i + 1]):
            x, y, z = points[index * 3:index * 3 + 3]
            corners.append([[x / units, z / units, -y / units], uv[index * 2:index * 2 + 2]])
    return corners


def leaf_surface(leaves, units):
    corners = []
    for leaf in leaves:
        if leaf["mesh"] is not None:
            raise ValueError("当前植被样板只支持源叶片卡")
        x, y, z = leaf["center"]
        w, h = leaf["size"]
        px, py = leaf["pivot"]
        quad = []
        # 保存原卡片中心、尺寸和轴心。渲染时把平面朝向相机。
        for index, (sx, sy) in enumerate(((0.5, 0.5), (-0.5, 0.5), (-0.5, -0.5), (0.5, -0.5))):
            ox, oy = (sx + px - 0.5) * w / units, (sy + py - 0.5) * h / units
            quad.append([[x / units + ox, z / units + oy, -y / units], leaf["uv"][index * 2:index * 2 + 2], [ox, oy]])
        corners.extend(quad[i] for i in (0, 2, 1, 0, 3, 2))
    return corners


def collision_samples(shape):
    radius, height, _ = shape["dimensions"]
    if shape["kind"] == 0:
        base = [(radius * math.cos(a) * math.cos(b), radius * math.cos(a) * math.sin(b), radius * math.sin(a))
                for a in (math.pi * (i / 8 - 0.5) for i in range(9)) for b in (math.tau * j / 8 for j in range(8))]
        expected = 128
    elif shape["kind"] == 1:
        base = [(abs(radius) * math.sin(b), abs(radius) * math.cos(b), z)
                for b in (math.tau * j / 9 for j in range(9)) for z in (0, height)]
        expected = 18
    else:
        raise ValueError("植被样板遇到了未核验的碰撞体")
    ax, ay, az = map(math.radians, shape["euler"])
    px, py, pz = shape["position"]
    points = []
    for x, y, z in base:
        y, z = y * math.cos(ax) - z * math.sin(ax), y * math.sin(ax) + z * math.cos(ax)
        x, z = x * math.cos(ay) + z * math.sin(ay), z * math.cos(ay) - x * math.sin(ay)
        x, y = x * math.cos(az) - y * math.sin(az), x * math.sin(az) + y * math.cos(az)
        points.append((x + px, y + py, z + pz))
    return points, expected


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("geometry", type=Path)
    args.add_argument("textures", type=Path)
    args.add_argument("project", type=Path)
    args.add_argument("--kind", choices=(BUCKEYE, *ELMS, FIR), default=BUCKEYE)
    paths = args.parse_args()
    source = json.loads(paths.geometry.read_text(encoding="utf-8-sig"))
    config = json.loads(Path(__file__).with_name("probe_config.json").read_text(encoding="utf-8-sig"))
    units = config["source_units_per_meter"]
    available = {path.name.lower(): path for path in paths.textures.iterdir() if path.is_file()}
    surfaces = []
    written_textures = set()
    for key, texture_key in (("branches", "branch_texture"), ("fronds", "composite_texture"), ("leaves", "composite_texture")):
        if not source[key]:
            continue
        name = source[texture_key].replace("\\", "/").split("/")[-1].lower()
        dds = name if name.endswith(".dds") else name + ".dds"
        image = available[dds]
        relative = f"source_textures/{dds}.png"
        output = paths.project / relative
        output.parent.mkdir(parents=True, exist_ok=True)
        # 同一复合贴图供多个树种及其枝叶面共用。
        if output not in written_textures:
            with Image.open(image) as texture:
                texture.save(output)
            written_textures.add(output)
        is_leaf = key == "leaves"
        corners = leaf_surface(source[key], units) if is_leaf else indexed_surface(source[key], units)
        surfaces.append({"texture": "res://" + relative, "leaf_card": is_leaf,
                         "alpha_cutout": key == "fronds", "corners": corners})
        print(f"{key}: {len(corners) // 3} 三角面")
    target = "plains_buckeye_mesh.json" if paths.kind == BUCKEYE else f"plains_{paths.kind}_mesh.json"
    (paths.project / target).write_text(json.dumps({paths.kind: {"surfaces": surfaces}},
                                                  separators=(",", ":")), encoding="utf-8")


if __name__ == "__main__":
    main()
