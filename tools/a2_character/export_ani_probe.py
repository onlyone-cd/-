"""把奇兵男基体、原蒙皮和单手剑动作导出到 A2 本地探针。"""

import argparse
import json
import os
import struct
import sys
from pathlib import Path

from export_bind_pose import read_mesh, transform

CLIPS = {
    "idle": "idle",
    "run": "run_f",
    "attack": "atk1",
    "attack_recovery": "atk1_r",
    "attack_second": "atk2",
    "attack_second_recovery": "atk2_r",
    "attack_third": "atk3",
    "attack_third_recovery": "atk3_r",
    "attack_fourth": "atk4",
    "attack_fourth_recovery": "atk4_r",
    "attack_fifth": "atk5",
    "attack_fifth_recovery": "atk5_r",
    "guard": "guard_block",
    "dodge": "dodge_f",
    "hit": "MF_KB1",
    "death": "die",
}
BODY_PARTS = {"legs", "feet", "hands", "chest", "legs_item", "chest_item"}
ARMOR_PARTS = {f"{slot}_item" for slot in ("hat", "chest", "legs", "hands", "feet")}
MONSTER_CLIPS = {
    "darkbinder": {"idle": "idle", "attack": "atk_1", "death": "die"},
    "creepwarrior": {"idle": "idle", "attack": "atk_1", "death": "die"},
    "spider03": {"idle": "idle", "walk": "walk", "run": "run", "attack": "atk1",
                 "attack_second": "atk2", "death": "die"},
}
# 源动作以每 160 个键值刻度一帧记录。探针以 30 帧播放。
KEY_TICKS_PER_SECOND = 160 * 30


def xyz(v):
    return [v.X, v.Y, v.Z]


def quat(q):
    return xyz(q) + [q.W]


def mesh_parts(nodes, bone_ids=None, allowed=None, reduce_influences=False, rigid_parts=False,
               repair_unweighted_mesh=None):
    parts = []
    for node in nodes:
        if not node.PointsCount or node.dwFlag & 0x0080 or (allowed is not None and node.NodeName not in allowed):
            continue
        if node.ParentNodeID != -1 and not rigid_parts:
            raise ValueError(f"网格父节点待支持：{node.NodeName}")
        points = []
        unweighted = []
        for i, point in enumerate(node.PointsTable):
            position = transform(xyz(point), node.LocalMatrix)
            indices, weights = [], []
            if bone_ids is not None:
                if node.PhysiqueTable:
                    for item in node.PhysiqueTable[i].PhysiqueSubDatas:
                        # 原表的零权重占位不参与蒙皮。
                        if item.weight == 0:
                            continue
                        name = nodes[node.BoneTableIndices[item.cid]].NodeName
                        indices.append(bone_ids[name])
                        weights.append(item.weight)
                elif rigid_parts:
                    # 无蒙皮部件由自己的骨节点刚性驱动，绑定位置沿父链累加。
                    parent = node.ParentNodeID
                    while parent != -1:
                        position = transform(position, nodes[parent].LocalMatrix)
                        parent = nodes[parent].ParentNodeID
                    indices, weights = [bone_ids[node.NodeName]], [1.0]
                total = sum(weights)
                if reduce_influences and len(weights) > 4:
                    # 预览使用已验证的四权重路径，保留权重最高的四根骨骼。
                    indices, weights = map(list, zip(*sorted(zip(indices, weights), key=lambda item: -item[1])[:4]))
                    total = sum(weights)
                if not weights and node.NodeName == repair_unweighted_mesh and node.PhysiqueTable:
                    unweighted.append(i)
                    points.append([position, [], []])
                    continue
                if not 1 <= len(weights) <= 4 or total <= 0:
                    raise ValueError(f"顶点权重无法转换：{node.NodeName}/{i}")
                weights = [w / total for w in weights] + [0.0] * (4 - len(weights))
                indices += [0] * (4 - len(indices))
            points.append([position, indices, weights])
        if unweighted:
            # 狼王有三个在用顶点缺少权重，沿用各自最近的已蒙皮顶点权重。
            skinned_points = [point for point in points if point[2]]
            for i in unweighted:
                position = points[i][0]
                nearest = min(skinned_points,
                              key=lambda point: sum((a - b)**2 for a, b in zip(position, point[0])))
                points[i][1:] = nearest[1:]
        faces = []
        for polygon in node.PolygonTable:
            a, b, c = polygon.FaceSubDatas
            faces.extend((a.p, c.p, b.p))
        parts.append({"name": node.NodeName, "points": points, "faces": faces})
    return parts


def tracks(keys, attr, convert):
    # 读库会追加末帧重复项。归并后保留每个源刻度的唯一关键帧。
    unique = {key.Frame: convert(getattr(key, attr)) for key in keys}
    return [[tick / KEY_TICKS_PER_SECOND, unique[tick]] for tick in sorted(unique)]


def base_scale(node, version):
    if node.BaseScale is None:
        return [1, 1, 1]
    values = xyz(node.BaseScale)
    if version == 0x1011:
        # 上游读取器把此版本的 float32 缩放读成有符号整数，恢复其原始位模式。
        return list(struct.unpack("<3f", struct.pack("<3i", *values)))
    return values


def export_clip(path, ids):
    from animesh import FAniMesh

    source = FAniMesh(str(path))
    source.load_and_parse_ani_file()
    header = source._ani_header
    if not source.is_loaded() or header.signature != 0x0107F060 or header.ani_type.value != 2:
        raise ValueError(f"动作格式无法读取：{path}")
    result = {}
    for node in source._ani_mesh_nodes:
        if node.Name not in ids:
            continue
        result[str(ids[node.Name])] = {
            "position": tracks(node.PositionKeyTrack.Data, "Vector", xyz) or [[0, xyz(node.BaseTranslation)]],
            "rotation": tracks(node.RotationKeyTrack.Data, "Quat", quat) or [[0, quat(node.BaseRotation)]],
            "scale": tracks(node.ScaleKeyTrack.Data, "Vector", xyz) or [[0, base_scale(node, header.version)]],
        }
    print(path.name, "source tracks", header.model_num, "mapped", len(result))
    return {"duration": header.max_frame / 30, "bones": result}


def make_bones(nodes):
    ids = {node.NodeName: index for index, node in enumerate(nodes)}
    if len(ids) != len(nodes) or any(node.ParentNodeID >= i for i, node in enumerate(nodes)):
        raise ValueError("源骨骼名重复或父节点顺序异常")
    bones = [{
        "name": node.NodeName, "parent": node.ParentNodeID,
        "rest": [[getattr(node.LocalMatrix, f"_{row}{column}") for column in range(3)] for row in range(4)],
    } for node in nodes]
    return ids, bones


def main():
    args = argparse.ArgumentParser(description=__doc__)
    for name in ("parser", "extracted", "project"):
        args.add_argument(name, type=Path)
    args.add_argument("--monster", choices=MONSTER_CLIPS)
    args.add_argument("--female", action="store_true", help="导出女基体及其专用动作")
    args.add_argument("--bow-preview", action="store_true", help="导出武器附带弓技的隔离预览")
    cfg = args.parse_args()
    parser, extracted, project = [p.resolve() for p in (cfg.parser, cfg.extracted, cfg.project)]
    sys.path.insert(0, str(parser))
    (parser.parent / "logs").mkdir(exist_ok=True)
    os.chdir(parser.parent)

    config = Path(__file__).resolve().parents[1] / "a1_freeport" / "probe_config.json"
    units = json.loads(config.read_text(encoding="utf-8-sig"))["source_units_per_meter"]
    if cfg.monster:
        name = cfg.monster
        monster_dir = extracted / "Monster" / name
        nodes = read_mesh(monster_dir / f"{name}.elu")
        ids, bones = make_bones(nodes)
        parts = mesh_parts(nodes, ids, reduce_influences=name == "creepwarrior", rigid_parts=True)
        clips = {clip: export_clip(monster_dir / f"{name}_{source}.elu.ani", ids)
                 for clip, source in MONSTER_CLIPS[name].items()}
        output = {"units": units, "bones": bones, "parts": parts, "clips": clips, "monster": name}
        (project / f"b2_{name}_rig.json").write_text(json.dumps(output, separators=(",", ":"), allow_nan=False), encoding="utf-8")
        return

    code, hair, face = ("hf", "01", "17") if cfg.female else ("hm", "16", "12")
    body_dir = extracted / "Player" / code
    body = read_mesh(body_dir / f"{code}.elu")
    ids, bones = make_bones(body)
    parts = mesh_parts(body, ids, BODY_PARTS)
    for name in (f"{code}_hair_{hair}", f"{code}_face_{face}"):
        parts += mesh_parts(read_mesh(body_dir / f"{name}.elu"), ids)
    # 源物品 62134600 至 62135000 共用 heavy_scale，按各自 node_name 选择分件。
    armor = mesh_parts(read_mesh(body_dir / f"{code}_heavy_scale.elu"), ids, ARMOR_PARTS)
    if len(armor) != len(ARMOR_PARTS) or {part["name"] for part in armor} != ARMOR_PARTS:
        raise ValueError("龙骑兵板甲分件缺失或重复")
    sword = mesh_parts(read_mesh(extracted / "weapons" / "1hd_01.elu"))
    clips = {name: export_clip(body_dir / "ani" / f"{code}_1hs_{source}.elu.ani", ids)
             for name, source in CLIPS.items()}
    output = {"units": units, "bones": bones, "parts": parts, "armor": armor, "sword": sword,
              "mount": ids["dummy_1hs_r"], "clips": clips}
    if cfg.bow_preview:
        bow = mesh_parts(read_mesh(extracted / "weapons" / "bow_goblin_arc.elu"))
        output.update(sword=bow, mount=ids["dummy_arc"])
        for stage in ("cast", "idle", "fire"):
            clips[f"bow_{stage}"] = export_clip(body_dir / "ani" / f"{code}_arc_bow_{stage}.elu.ani", ids)
    (project / "rig_probe.json").write_text(json.dumps(output, separators=(",", ":"), allow_nan=False), encoding="utf-8")


if __name__ == "__main__":
    main()
