"""读取自由港原版 CL2 地图碰撞，采样或导出样板裁片。"""

import argparse
import json
import struct
from collections import Counter
from pathlib import Path

from probe_navmesh import project_height

HEADER = struct.Struct("<4I")
NODE = struct.Struct("<6fB")
TRIANGLE = struct.Struct("<9f2I")
LAND_FLAGS = 0x02 | 0x04 | 0x08


def read_cl2(path):
    # 结构来自 RCollisionTreeImpl_v1，树按先序保存，叶节点内为 44 字节三角形。
    raw = path.read_bytes()
    signature, version, triangle_count, node_count = HEADER.unpack_from(raw)
    if (signature, version) != (0x59249834, 1):
        raise ValueError("此探针只支持自由港 CL2 v1")
    offset = HEADER.size
    remaining = 1
    nodes = triangles = 0
    while remaining:
        *_, leaf = NODE.unpack_from(raw, offset)
        offset += NODE.size
        nodes += 1
        remaining -= 1
        if leaf == 0:
            remaining += 2
            continue
        if leaf != 1:
            raise ValueError(f"无效 CL2 叶节点标记，偏移 {offset - 1}")
        count, = struct.unpack_from("<I", raw, offset)
        offset += 4
        for _ in range(count):
            *coords, attribute, material = TRIANGLE.unpack_from(raw, offset)
            offset += TRIANGLE.size
            triangles += 1
            yield tuple(zip(coords[::3], coords[1::3], coords[2::3])), attribute, material
    if (offset, nodes, triangles) != (len(raw), node_count, triangle_count):
        raise ValueError("CL2 数据长度、节点数或三角面数不一致")


def crop_face(face, origin, units, bounds):
    ox, oy, oz = origin
    x0, z0, x1, z1 = bounds
    converted = [((x - ox) / units, (z - oz) / units, (oy - y) / units) for x, y, z in face]
    xs, _, zs = zip(*converted)
    if max(xs) >= x0 and min(xs) <= x1 and max(zs) >= z0 and min(zs) <= z1:
        return converted
    return []


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cl2", type=Path)
    parser.add_argument("points", type=float, nargs="*", help="成对的样板 X、Z")
    parser.add_argument("--export", type=Path)
    parser.add_argument("--bounds", nargs=4, type=float, metavar=("X_MIN", "Z_MIN", "X_MAX", "Z_MAX"))
    args = parser.parse_args()
    if len(args.points) % 2 or bool(args.export) != bool(args.bounds):
        parser.error("采样坐标必须成对，裁片导出必须提供 --export 和 --bounds")
    config = json.loads(Path(__file__).with_name("probe_config.json").read_text(encoding="utf-8-sig"))
    units = config["source_units_per_meter"]
    ox, oy, oz = config["origin_source"]
    points = list(zip(args.points[::2], args.points[1::2]))
    hits = [set() for _ in points]
    counts = Counter()
    crop = []
    for face, attribute, material in read_cl2(args.cl2):
        counts[attribute] += 1
        # 原角色地形移动查询陆地碰撞，水面有独立处理流程。
        if not attribute & LAND_FLAGS:
            continue
        for (gx, gz), found in zip(points, hits):
            height = project_height(face, ox + gx * units, oy - gz * units)
            if height is not None:
                found.add((round((height - oz) / units, 4), attribute, material))
        if args.bounds:
            crop.extend(crop_face(face, (ox, oy, oz), units, args.bounds))
    print(f"A1 CL2 {args.cl2.name}: {sum(counts.values())} faces, flags {dict(counts)}")
    for (gx, gz), found in zip(points, hits):
        print(f"A1 CL2 X={gx:.4f} Z={gz:.4f}: {sorted(found, reverse=True)}")
    if args.export:
        if not crop:
            raise ValueError("裁片范围没有陆地三角形")
        # XDef.h 的 MOVE_ALLOWED_HEIGHT 为 50 源单位，仅用于原动作策略对照。
        args.export.write_text(json.dumps({"triangles": crop, "source_step_height": 50 / units},
                                          separators=(",", ":")), encoding="utf-8")
        print(f"A1 CL2 exported {len(crop) // 3} faces")


if __name__ == "__main__":
    main()
