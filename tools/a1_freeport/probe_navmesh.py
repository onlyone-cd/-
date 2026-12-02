"""只读查询自由港 PathEngine TOK 5.14 原始导航三角形。"""

import argparse
import json
import struct
from collections import Counter, deque
from pathlib import Path


def read_tokens(raw):
    offset = 0

    def byte():
        nonlocal offset
        value = raw[offset]
        offset += 1
        return value

    def string():
        nonlocal offset
        end = raw.index(0, offset)
        value = raw[offset:end].decode("ascii")
        offset = end + 1
        return value

    elements = [None]
    while name := string():
        elements.append(name)
    attributes = [None]
    while kind := byte():
        attributes.append((string(), kind))

    stack = []
    while offset < len(raw):
        token = byte()
        if token == 0:
            stack.pop()
            continue
        values = {}
        while attribute := byte():
            key, kind = attributes[attribute]
            if kind == 1:
                values[key] = string()
            else:
                fmt = {2: "<i", 3: "<H", 4: "<b"}[kind]
                values[key] = struct.unpack_from(fmt, raw, offset)[0]
                offset += struct.calcsize(fmt)
        stack.append(elements[token])
        yield tuple(stack), values
    if stack:
        raise ValueError("TOK 文件结束时仍有未闭合元素")


def project_height(face, x, y):
    (ax, ay, az), (bx, by, bz), (cx, cy, cz) = face
    area = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
    if area == 0:
        return None
    a = ((by - cy) * (x - cx) + (cx - bx) * (y - cy)) / area
    b = ((cy - ay) * (x - cx) + (ax - cx) * (y - cy)) / area
    c = 1.0 - a - b
    if min(a, b, c) >= -1e-8:
        return a * az + b * bz + c * cz
    return None


def read_height(value):
    # 部分高度以 x 加八位十六进制存储，保留 float32 的原始位模式。
    if isinstance(value, str) and value.startswith("x"):
        return struct.unpack(">f", bytes.fromhex(value[1:]))[0]
    return float(value)


def face_path(adjacency, start, end):
    pending = deque([start])
    previous = {start: None}
    while pending and end not in previous:
        start_face = pending.popleft()
        for neighbor in sorted(adjacency[start_face]):
            if neighbor not in previous:
                previous[neighbor] = start_face
                pending.append(neighbor)
    path = []
    if end in previous:
        while end is not None:
            path.append(end)
            end = previous[end]
    return path[::-1]


def polygon_contains(polygon, x, y):
    inside = False
    ax, ay, _ = polygon[-1]
    for bx, by, _ in polygon:
        if (ay > y) != (by > y) and x < ax + (bx - ax) * (y - ay) / (by - ay):
            inside = not inside
        ax, ay = bx, by
    return inside


def build_adjacency(connections):
    adjacency = [set() for _ in connections]
    for index, neighbors in enumerate(connections):
        # 源边只需记录一次，静态连通查询按双向建立邻接。
        for neighbor in neighbors:
            adjacency[index].add(neighbor)
            adjacency[neighbor].add(index)
    return adjacency


def show_paths(label, connections, queries):
    adjacency = build_adjacency(connections)
    for start, end in queries:
        if not (0 <= start < len(adjacency) and 0 <= end < len(adjacency)):
            raise ValueError(f"{label} 序号超出原网格范围：{start} -> {end}")
        path = face_path(adjacency, start, end)
        print(f"A1 original {label} path {start} -> {end} ({len(path)} faces): {path}")


def export_walk(output, faces, walk, points, origin, units):
    ox, oy, oz = origin

    def to_godot(point):
        x, y, z = point
        return [(x - ox) / units, (z - oz) / units, (oy - y) / units]

    def endpoint(face, gx, gz):
        x, y = ox + gx * units, oy - gz * units
        z = project_height(faces[face], x, y)
        if z is None:
            raise ValueError(f"测试端点不在源面 {face} 上")
        return to_godot((x, y, z))

    waypoints = [endpoint(walk[0], *points[:2])]
    for current, following in zip(walk, walk[1:]):
        # 显式边必须共用同一段 3D 几何，水平重叠不能证明两层可走通。
        shared = sorted(set(faces[current]) & set(faces[following]))
        if len(shared) != 2:
            raise ValueError(f"源面的显式边没有共用 3D 几何：{current} -> {following}")
        waypoints.append(to_godot(tuple((a + b) / 2 for a, b in zip(*shared))))
    waypoints.append(endpoint(walk[-1], *points[2:]))
    triangles = [to_godot(point) for face in walk for point in faces[face]]
    output.write_text(json.dumps({"triangles": triangles, "waypoints": waypoints, "source_faces": walk}),
                      encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("navmesh", type=Path)
    parser.add_argument("points", type=float, nargs="+", help="样板 X、Z 对，按原样板配置换算")
    parser.add_argument("--face-path", type=int, nargs=2, action="append", default=[],
                        help="用源三角形序号查询显式连接，可多次指定")
    parser.add_argument("--poly-path", type=int, nargs=2, action="append", default=[],
                        help="查询 mappingTo2D 的显式连接，查询点显示全部重叠多边形")
    parser.add_argument("--export-walk", type=Path, help="用两个坐标及一对 --face-path 导出走面探针")
    args = parser.parse_args()
    if len(args.points) % 2:
        parser.error("points 必须是成对的样板 X、Z")
    if args.export_walk and (len(args.points) != 4 or len(args.face_path) != 1):
        parser.error("--export-walk 需要两个坐标和一对 --face-path")

    counts = Counter()
    vertices = []
    faces = []
    connections = []
    polygons = []
    polygon_connections = []
    for path, row in read_tokens(args.navmesh.read_bytes()):
        tag = path[-1]
        counts[tag] += 1
        if tag == "mesh" and (row["majorRelease"], row["minorRelease"]) != (5, 14):
            raise ValueError("仅验证了自由港 TOK 5.14")
        if path == ("mesh", "mesh3D", "verts", "vert"):
            vertices.append((row["x"], row["y"], read_height(row["z"])))
        if path == ("mesh", "mesh3D", "tris", "tri"):
            face = []
            for index in range(3):
                x, y, z = vertices[row[f"edge{index}StartVert"]]
                face.append((x, y, read_height(row.get(f"edge{index}StartZ", z))))
            faces.append(face)
            connections.append([row[f"edge{i}Connection"] for i in range(3) if f"edge{i}Connection" in row])
        if path == ("mesh", "mappingTo2D", "poly"):
            polygons.append([])
            polygon_connections.append([])
        if path == ("mesh", "mappingTo2D", "poly", "edge"):
            polygons[-1].append(vertices[row["startVert"]])
            if "connection" in row:
                polygon_connections[-1].append(row["connection"])
    if not vertices or not faces or counts["mesh"] != 1:
        raise ValueError("原导航缺少网格或三角形")
    config = json.loads(Path(__file__).with_name("probe_config.json").read_text(encoding="utf-8-sig"))
    units = config["source_units_per_meter"]
    ox, oy, oz = config["origin_source"]
    print("A1 original TOK:", dict(counts))
    for gx, gz in zip(args.points[::2], args.points[1::2]):
        x, y = ox + gx * units, oy - gz * units
        hits = []
        for index, face in enumerate(faces):
            height = project_height(face, x, y)
            if height is not None:
                hits.append((index, round((height - oz) / units, 4)))
        print(f"A1 original nav X={gx:.4f} Z={gz:.4f}: {hits}")
        if args.poly_path:
            candidates = [index for index, poly in enumerate(polygons) if polygon_contains(poly, x, y)]
            print(f"A1 original mappingTo2D X={gx:.4f} Z={gz:.4f}: {candidates}")
    if args.face_path:
        show_paths("face", connections, args.face_path)
    if args.poly_path:
        show_paths("mappingTo2D", polygon_connections, args.poly_path)
    if args.export_walk:
        walk = face_path(build_adjacency(connections), *args.face_path[0])
        if not walk:
            raise ValueError("源三角形间没有显式路径")
        export_walk(args.export_walk, faces, walk, args.points, (ox, oy, oz), units)


if __name__ == "__main__":
    main()
