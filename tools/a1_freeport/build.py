"""从自由港散装文件生成本地 A1 验证场景的数据。"""

import argparse
import hashlib
import json
import math
import shutil
import struct
from pathlib import Path
from xml.etree import ElementTree

from PIL import Image

from probe_cl2 import LAND_FLAGS, crop_face, read_cl2
from export_static_elu import PLAINS_ROOTS, source_transform
from export_plains_tree import BUCKEYE, ELMS, collision_samples
from audit_opening_routes import audit


TEMPLATE = Path(__file__).parent
WORKSPACE = TEMPLATE.parents[1]
OUTPUT = WORKSPACE / ".local" / "raiderz_conversion" / "a1_map"


def read_heightmap(path, width, height):
    data = path.read_bytes()
    if (
        len(data) != 128 + width * height * 4
        or data[:4] != b"DDS "
        or struct.unpack_from("<II", data, 12) != (height, width)
        or struct.unpack_from("<I", data, 84)[0] != 114
    ):
        raise ValueError(f"地形尺寸或 R32F 格式不符：{path}")
    heights = struct.unpack_from(f"<{width * height}f", data, 128)
    if not all(map(math.isfinite, heights)):
        raise ValueError(f"地形含无效高度：{path}")
    return heights


def write_shared_collision(game_server, height_path, data, cfg, tree_sources, quest_route=False, west_preflight=False):
    zones = game_server / "zone"
    cl2 = zones / Path(cfg["source_scene"]).name.replace(".zone.xml", ".cl2")
    bounds = cfg["shared_collision_bounds"]
    units = cfg["source_units_per_meter"]
    points = []
    for face, attribute, _ in read_cl2(cl2):
        if attribute & LAND_FLAGS:
            points.extend(crop_face(face, cfg["origin_source"], units, bounds))
    if not points:
        raise ValueError("共用碰撞裁片没有陆地三角形")
    payload = {
        "schema": 1, "terrain": data, "triangles": points, "cl2_bounds": bounds,
        "coordinate_probe": {"origin_source": cfg["origin_source"], "source_units_per_meter": units},
        "sources": {path.name: hashlib.sha256(path.read_bytes()).hexdigest() for path in (cl2, height_path)},
        # 原客户端台阶参考，仅用于 A1 对照，尚未定为正式数值。
        "source_step_height": 50 / units,
    }
    write_collision_bundle(payload, "shared_collision.json")
    plains = read_plains(game_server, data, units, tree_sources)
    payload["terrain"] = dict(data, plains=plains)
    for name in ("Teress_Plain_dis.dds", "Teress_Plain.cl2", "Teress_Plain.zone.xml"):
        payload["sources"][name] = hashlib.sha256((zones / name).read_bytes()).hexdigest()
    write_collision_bundle(payload, "shared_collision_plains.json")
    if quest_route:
        route = audit(game_server)["first_plains_route"]
        plains = read_plains(game_server, data, units, tree_sources, rows=96, columns=40, quest_route=route)
        payload["terrain"] = dict(data, plains=plains)
        for name in ("3.field.xml", "107.field.xml"):
            payload["sources"][name] = hashlib.sha256((game_server / "field" / name).read_bytes()).hexdigest()
        write_collision_bundle(payload, "shared_collision_plains_quest.json")
        inland = read_plains(game_server, data, units, tree_sources, rows=128, columns=40, quest_route=route)
        payload["terrain"] = dict(data, plains=inland)
        write_collision_bundle(payload, "shared_collision_plains_inland.json")
        if west_preflight:
            west = read_plains(game_server, data, units, tree_sources, rows=160, columns=60, quest_route=route)
            payload["terrain"] = dict(data, plains=west)
            write_collision_bundle(payload, "shared_collision_plains_west_probe.json")


def write_collision_bundle(payload, filename):
    encoded = json.dumps(payload, ensure_ascii=False, separators=(",", ":"), allow_nan=False)
    digest = hashlib.sha256(encoded.encode("utf-8")).hexdigest()
    target = OUTPUT / filename
    temporary = target.with_suffix(".tmp")
    temporary.write_text(json.dumps({"sha256": digest, "payload": encoded}, ensure_ascii=False), encoding="utf-8")
    temporary.replace(target)
    print(f"{filename}: {len(payload['triangles']) // 3} CL2 faces, SHA-256 {digest}")


def clip_plains_face(face, half_width, depth):
    # 在旋转后的裁片坐标内裁剪，防止边缘三角面伸进下一块地形。
    for axis, border, sign in ((0, -half_width, 1), (0, half_width, -1), (1, 0.0, 1), (1, depth, -1)):
        points = []
        for index, point in enumerate(face):
            previous = face[index - 1]
            gap = sign * (point[axis] - border)
            previous_gap = sign * (previous[axis] - border)
            if (gap >= 0) != (previous_gap >= 0):
                ratio = previous_gap / (previous_gap - gap)
                points.append(tuple(a + (b - a) * ratio for a, b in zip(previous, point)))
            if gap >= 0:
                points.append(point)
        face = points
        if len(face) < 3:
            return []
    return face


def match_tree_collision(tree_faces, placements, tree_sources, units):
    selected = []
    claimed = set()
    tolerance = units * 0.002
    for kind, common in placements:
        for shape in tree_sources[kind]["collisions"]:
            samples, expected = collision_samples(shape)
            vertices = [source_transform(common, point) for point in samples]
            # 大树的原始缩放可能让碰撞超出固定搜索半径。用变换后形状的包围盒筛选。
            low = tuple(min(vertex[axis] for vertex in vertices) - tolerance for axis in range(3))
            high = tuple(max(vertex[axis] for vertex in vertices) + tolerance for axis in range(3))
            matched = []
            for index, face in enumerate(tree_faces):
                if index in claimed or not all(
                    all(low[axis] <= point[axis] <= high[axis] for axis in range(3)) for point in face
                ):
                    continue
                if all(any(math.dist(point, vertex) <= tolerance for vertex in vertices) for point in face):
                    matched.append((index, face))
            if len(matched) != expected:
                raise ValueError(f"{common.attrib['name']} 碰撞形状 {shape['kind']} 匹配 {len(matched)}，预期 {expected}")
            claimed.update(index for index, _ in matched)
            if shape["kind"] == 1:
                selected.extend(face for _, face in matched)
    print(f"树木：匹配 {len(claimed)} 个源碰撞面，接入 {len(selected)} 个树干及粗枝碰撞面")
    return selected


def read_plains(game_server, terrain, units, tree_sources, *, rows=45, columns=20, quest_route=None):
    zones = game_server / "zone"
    # 该源文件在 ROOT 闭合后另附 Umbra 同步记录，地形声明属于首个根节点。
    root_xml, end, _ = (zones / "Teress_Plain.zone.xml").read_bytes().partition(b"</ROOT>")
    scene = ElementTree.fromstring(root_xml + end).find("SCENE")
    prop = scene.find("./RTERRAIN/PROPERTY")
    width = int(prop.findtext("MAP_WIDTH/int"))
    height = int(prop.findtext("MAP_HEIGHT/int"))
    size_x, size_y, _ = map(float, prop.findtext("MAP_SIZE/vec3").split())
    freeport = ElementTree.fromstring((game_server / "field/3.field.xml").read_bytes().decode("utf-8-sig", errors="replace"))
    warp = freeport.find(".//WARP[@warp_type='field'][@field='107']")
    plains = ElementTree.fromstring((game_server / "field/107.field.xml").read_bytes().decode("utf-8-sig", errors="replace"))
    marker = plains.find(f".//MARKER[@id='{warp.attrib['marker']}']")
    x, y, dx, dy = (float(marker.attrib[key]) for key in ("x", "y", "dir_x", "dir_y"))
    length = math.hypot(dx, dy)
    dx, dy = dx / length, dy / length
    heights = read_heightmap(zones / prop.findtext("MAP_NAME"), width + 1, height + 1)

    def sample(east, south):
        # 以自由港传送目标为基准，把原入口前方向映射为样板南向。
        col = (x + units * (south * dx + east * dy)) * width / size_x
        row = (size_y - y - units * (south * dy - east * dx)) * height / size_y
        left, top = math.floor(col), math.floor(row)
        if not (0 <= left < width and 0 <= top < height):
            raise ValueError("泰雷斯入口裁片超出源地形")
        start = top * (width + 1) + left
        upper = heights[start] + (heights[start + 1] - heights[start]) * (col - left)
        lower_start = start + width + 1
        lower = heights[lower_start] + (heights[lower_start + 1] - heights[lower_start]) * (col - left)
        return (upper + (lower - upper) * (row - top)) / units

    step_x, step_z = terrain["step_x"], terrain["step_z"]
    half_width, depth = columns * step_x, rows * step_z
    seam = terrain["z_offset"] - 25 * step_z
    walk_x = terrain["walk_x"]
    anchor = sample(0, 0)

    def rotate(sx, sy, sz):
        return ((sx * dy - sy * dx) / units, (sx * dx + sy * dy) / units, sz / units)

    def local_point(point):
        return rotate(point[0] - x, point[1] - y, point[2])

    def mapped(east, south, altitude):
        wx, wz = walk_x + east, seam - south
        shoulder = min(max((abs(east) - 2.5) / 7.5, 0.0), 1.0)
        shoulder = shoulder ** 2 * (3 - 2 * shoulder)
        rim = shoulder * (1.25 * math.sin(wx * 0.25 + seam * 0.19) + math.cos(wx * 0.51 - seam * 0.09))
        blend = min(max(south / (7 * step_z), 0.0), 1.0)
        blend = blend ** 2 * (3 - 2 * blend)
        correction = (1 - blend) * (rim - (sample(east, south) - anchor)) if blend < 1 else 0.0
        return [round(value, 6) for value in (wx, altitude + 23.0 - anchor + correction, wz)]

    placements = []
    tree_anchors = []
    for node in list(scene.findall("SCENEINSTANCE")) + list(scene.findall("TREE")):
        filename = node.findtext("PROPERTY/FILENAME", "").lower()
        kind = filename.removesuffix(".spt" if node.tag == "TREE" else ".scene.xml")
        if kind not in PLAINS_ROOTS and kind not in tree_sources:
            continue
        common = node.find("COMMON")
        east, south, altitude = local_point(tuple(map(float, common.findtext("POSITION").split())))
        if abs(east) > half_width or not 0 <= south <= depth:
            continue
        forward = tuple(map(float, common.findtext("DIRECTION").split()))
        up = tuple(map(float, common.findtext("UP").split()))
        scale = tuple(map(float, common.findtext("SCALE").split()))
        right = [forward[(i + 1) % 3] * up[(i + 2) % 3] - forward[(i + 2) % 3] * up[(i + 1) % 3] for i in range(3)]
        axes = []
        for axis, size in zip((right, up, tuple(-v for v in forward)), (scale[0], scale[2], scale[1])):
            e, s, h = rotate(*axis)
            axes.append([e * units * size, h * units * size, -s * units * size])
        placements.append({"name": common.attrib["name"], "kind": kind,
                           "position": mapped(east, south, altitude), "basis": axes})
        if kind in tree_sources:
            tree_anchors.append((kind, common))

    collision = []
    object_faces = []
    tree_faces = []
    for face, attribute, material in read_cl2(zones / "Teress_Plain.cl2"):
        # 1 是逐面配对的两块 k03 岩体，27 和 70 是路灯及栅栏。
        if attribute == 0x02 and material in (1, 27, 70):
            object_faces.append(face)
        elif attribute == 0x04 and tree_anchors:
            tree_faces.append(face)
    if tree_anchors:
        object_faces.extend(match_tree_collision(tree_faces, tree_anchors, tree_sources, units))
    for face in object_faces:
        points = list(map(local_point, face))
        polygon = clip_plains_face(points, half_width, depth)
        vertices = [mapped(*point) for point in polygon]
        for index in range(1, len(vertices) - 1):
            a, b, c = vertices[0], vertices[index], vertices[index + 1]
            ab, ac = [y - x for x, y in zip(a, b)], [y - x for x, y in zip(a, c)]
            if any(abs(ab[i - 1] * ac[i - 2] - ab[i - 2] * ac[i - 1]) > 1e-8 for i in range(3)):
                collision.extend((a, b, c))
    print(f"泰雷斯入口：{len(placements)} 个摆放点，{len(collision) // 3} 个物件碰撞面")
    result = {"rows": rows, "marker": int(warp.attrib["marker"]), "placements": placements, "object_collision": collision,
            "heights": [round(sample(col * step_x, row * step_z) - anchor, 5)
        for row in range(rows + 1) for col in range(-columns, columns + 1)
    ]}
    if quest_route is not None:
        result["columns_each_side"] = columns
        targets = {}
        for key in ("quest_npc", "objective"):
            point = quest_route["points"][key]
            east, inland = point["east_m"], point["inland_m"]
            if not abs(east) < half_width or not 0.0 < inland < depth:
                raise ValueError(f"泰雷斯任务地标超出扩区：{key}")
            targets[key] = {"marker": point["marker"], "source_xyz": point["source_xyz"],
                            "position": mapped(east, inland, sample(east, inland))}
        result["quest_markers"] = targets
        if rows > 96:
            spawns = []
            for node in quest_route["points"]["spawns"]:
                east, inland = node["east_m"], node["inland_m"]
                if abs(east) < half_width and 0 < inland < depth:
                    spawns.append({"source_id": node["id"], "position": mapped(east, inland, sample(east, inland))})
            result["source_hunt"] = {
                "quest_id": quest_route["quest_id"],
                "loot_id": quest_route["loot_id"],
                "collection": quest_route["collection"],
                "spawns": spawns,
            }
    return result


def build(game_server, tree_sources=None, quest_route=False, west_preflight=False):
    cfg = json.loads((TEMPLATE / "probe_config.json").read_text(encoding="utf-8-sig"))
    zones = game_server / "zone"
    scene = ElementTree.parse(zones / cfg["source_scene"])
    prop = scene.find("./SCENE/RTERRAIN/PROPERTY")
    grid_width = int(prop.findtext("MAP_WIDTH/int"))
    grid_height = int(prop.findtext("MAP_HEIGHT/int"))
    extent_x, extent_y, _ = map(float, prop.findtext("MAP_SIZE/vec3").split())
    width, height = grid_width + 1, grid_height + 1
    height_path = zones / prop.findtext("MAP_NAME")
    heights = read_heightmap(height_path, width, height)

    x0, row0, x1, row1 = cfg["grid_crop"]
    units = cfg["source_units_per_meter"]
    origin_x, origin_y, origin_z = cfg["origin_source"]
    step_x, step_y = extent_x / grid_width / units, extent_y / grid_height / units

    def point(x, y, z):
        # 源地形使用 XY 平面、Z 向上。DDS 行从源 Y 最大值开始。
        return [(x - origin_x) / units, (z - origin_z) / units, (origin_y - y) / units]

    markers = {}
    for label, name in (("gate", cfg["gate_name"]), ("bridge", cfg["bridge_name"]), ("smith_shop", "ingen_smith.max"), ("city", "ingen_freeport.scene_002")):
        source = [float(value) for value in scene.findtext(
            f"./SCENE/SCENEINSTANCE/COMMON[@name='{name}']/POSITION"
        ).split()]
        common = scene.find(f"./SCENE/SCENEINSTANCE/COMMON[@name='{name}']")
        scale = [float(value) for value in common.findtext("SCALE").split()]
        forward_x, forward_y, _ = map(float, common.findtext("DIRECTION").split())
        markers[label] = {"source": source, "position": point(*source),
                          "scale": [scale[0], scale[2], scale[1]],
                          "yaw": -math.atan2(forward_x, forward_y)}
    field_path = game_server / "field" / "3.field.xml"
    field = ElementTree.fromstring(field_path.read_bytes().decode("utf-8-sig", errors="replace"))
    smith = field.find(f".//SPAWN[@id='{cfg['smith_spawn']}']")
    source = [float(smith.attrib[axis]) for axis in "xyz"]
    markers["smith"] = {"source": source, "position": point(*source)}

    OUTPUT.mkdir(parents=True, exist_ok=True)
    x_offset, _, z_offset = point(x0 * extent_x / grid_width, extent_y - row0 * extent_y / grid_height, 0)
    data = {
        "zone_id": cfg["zone_id"], "field_id": cfg["field_id"],
        "width": x1 - x0 + 1, "height": row1 - row0 + 1,
        "step_x": step_x, "step_z": step_y, "x_offset": x_offset, "z_offset": z_offset,
        "heights": [round((heights[row * width + x] - origin_z) / units, 6)
                    for row in range(row0, row1 + 1) for x in range(x0, x1 + 1)],
        "markers": markers,
        "seam": cfg["seam_grid_row"] - row0,
        "walk_x": x_offset + (cfg["walk_grid_column"] - x0) * step_x,
        "walk_z": [z_offset + (row - row0) * step_y for row in cfg["walk_grid_rows"]],
    }
    for name in ("project.godot", "main.gd", "main.tscn", "b0_socket_probe.gd", "b1_stream_probe.gd",
                 "b2_combat_probe.gd", "b2_combat_test.gd", "b2_contact_test.gd", "b2_hit_volumes.gd", "b2_monster_ai.gd",
                 "c1_reward_probe.gd", "c2_asset_client.gd", "c3_asset_store.gd", "playable_client.gd", "playable_world.gd", "flow_kits.json",
                 "check_growth.gd", "check_bow.gd", "check_trial.gd", "check_mastery_timing.gd", "check_damage_balance.gd",
                 "b2_massive_strike.gd", "check_massive_strike.gd",
                 "b2_magic_probe.gd", "check_magic_attributes.gd",
                 "b2_resource_recovery.gd", "check_resources_speed.gd",
                 "b2_guard_probe.gd", "check_guard_attributes.gd",
                 "check_equipment_effects.gd", "check_source_combos.gd",
                 "check_skill_books.gd", "reed_hunt.gd",
                 "check_hunt_route.gd", "check_hunt_stream.gd", "bake_monster_rigs.gd", "check_monster_rigs.gd",
                 "plains_entry.gd", "check_plains_route.gd", "check_plains_quest_route.gd", "plains_leaves.gdshader",
                 "plains_chunk_layout.gd", "plains_chunk_stream.gd", "bake_plains_quest_chunks.gd",
                 "plains_render_profile.gd", "plains_prop_lod.gd", "monster_interest.gd", "check_monster_interest.gd", "check_monster_size.gd",
                 "check_plains_chunk_stream.gd", "plains_source_collection.gd", "check_plains_source_collection.gd",
                 "check_plains_source_quest.gd"):
        shutil.copyfile(TEMPLATE / name, OUTPUT / name)
    shutil.copyfile(TEMPLATE.parent / "a2_character" / "ani_probe.gd", OUTPUT / "b2_rig_view.gd")
    with Image.open(zones / prop.findtext("BASEMAP_NAME")) as texture:
        if texture.size != (grid_width * 2, grid_height * 2):
            raise ValueError("自由港烘焙图尺寸与地形网格不一致")
        texture.convert("RGB").crop((x0 * 2, row0 * 2, x1 * 2, row1 * 2)).save(OUTPUT / "terrain.png")
    (OUTPUT / "probe_data.json").write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    write_shared_collision(game_server, height_path, data, cfg, tree_sources or {}, quest_route, west_preflight)
    print(f"{cfg['zone_id']} {data['width']}x{data['height']} {markers}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("game_server", type=Path, help="包含 zone 和 field 的 GameServer 目录")
    parser.add_argument("--buckeye-geometry", type=Path, help="SpeedTree 离线探针导出的七叶树几何")
    parser.add_argument("--elm-geometry", type=Path, nargs=2, metavar=("RT", "RT_2"), help="两种榆树的离线探针输出")
    parser.add_argument("--quest-route", action="store_true", help="另生成泰雷斯首段任务走面验收包")
    parser.add_argument("--west-preflight", action="store_true", help="另生成泰雷斯西侧走面预检包")
    args = parser.parse_args()
    inputs = dict(zip(ELMS, args.elm_geometry or ()))
    if args.buckeye_geometry:
        inputs[BUCKEYE] = args.buckeye_geometry
    sources = {kind: json.loads(path.read_text(encoding="utf-8-sig")) for kind, path in inputs.items()}
    build(args.game_server, sources, args.quest_route or args.west_preflight, args.west_preflight)
