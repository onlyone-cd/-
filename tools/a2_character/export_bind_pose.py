"""生成男女同源角色的绑定姿势和训练剑挂点探针。"""

import argparse
import json
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "a1_freeport"))
from export_static_elu import read_mesh


def transform(point, matrix):
    return [sum(point[row] * getattr(matrix, f"_{row}{column}") for row in range(3))
            + getattr(matrix, f"_3{column}") for column in range(3)]


def godot_point(point, units):
    x, y, z = point
    return [round(x / units, 6), round(z / units, 6), round(-y / units, 6)]


def triangles(nodes, units, follow_mount=None):
    result = []
    for node in nodes:
        if not node.PointsCount or node.dwFlag & 0x0080:
            continue
        if node.ParentNodeID != -1:
            raise ValueError(f"绑定姿势网格含未处理的父节点：{node.NodeName}")
        points = []
        for point in node.PointsTable:
            position = transform((point.X, point.Y, point.Z), node.LocalMatrix)
            if follow_mount:
                position = follow_mount(position)
            points.append(godot_point(position, units))
        corners = []
        for polygon in node.PolygonTable:
            a, b, c = polygon.FaceSubDatas
            corners.extend(points[index.p] for index in (a, c, b))
        if corners:
            result.append({"name": node.NodeName, "corners": corners})
    return result


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("parser", type=Path)
    args.add_argument("extracted", type=Path)
    args.add_argument("project", type=Path)
    cfg = args.parse_args()
    parser, extracted, project = (p.resolve() for p in (cfg.parser, cfg.extracted, cfg.project))
    sys.path.insert(0, str(parser))
    (parser.parent / "logs").mkdir(exist_ok=True)
    os.chdir(parser.parent)
    shared_cfg = Path(__file__).resolve().parents[1] / "a1_freeport" / "probe_config.json"
    units = json.loads(shared_cfg.read_text(encoding="utf-8-sig"))["source_units_per_meter"]
    sword = read_mesh(extracted / "weapons" / "1hd_01.elu")
    renders = []
    for code, hair, face in (("hm", "hm_hair_16", "hm_face_12"), ("hf", "hf_hair_01", "hf_face_17")):
        folder = extracted / "Player" / code
        body = read_mesh(folder / f"{code}.elu")
        # 绑定姿势组合基础身体、覆盖断面的分件以及默认头发和脸件。
        parts = [node for node in body if node.NodeName in ("legs", "feet", "hands", "chest", "legs_item", "chest_item")]
        parts += read_mesh(folder / f"{hair}.elu") + read_mesh(folder / f"{face}.elu")
        meshes = triangles(parts, units)
        mount = next(i for i, node in enumerate(body) if node.NodeName == "dummy_1hs_r")
        chain = []
        while mount != -1:
            if mount in chain or not 0 <= mount < len(body):
                raise ValueError(f"挂点层级无效：{code}")
            chain.append(mount)
            mount = body[mount].ParentNodeID

        def mount_position(point):
            for i in chain:
                point = transform(point, body[i].LocalMatrix)
            return point

        weapon = triangles(sword, units, mount_position)
        body_y = [point[1] for mesh in meshes for point in mesh["corners"]]
        height = max(body_y) - min(body_y)
        if not 1.4 <= height <= 2.2:
            raise ValueError(f"角色与地图候选尺度不匹配：{code} 高 {height:.3f}")
        # 静态导出只通过骨骼层级定位挂点。蒙皮与动作另行验收。
        print(code, "nodes", len(body), "bind height", round(height, 3), "mount", godot_point(mount_position([0, 0, 0]), units))
        renders.append({"code": code, "parts": meshes, "sword": weapon, "min_y": min(body_y)})
    (project / "character_probe.json").write_text(json.dumps(renders, separators=(",", ":")), encoding="utf-8")


if __name__ == "__main__":
    main()
