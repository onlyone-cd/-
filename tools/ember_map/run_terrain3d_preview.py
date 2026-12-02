"""从换机交接工程复用插件，在隔离项目中运行烬石对照。"""

import argparse
import json
import shutil
import subprocess
from pathlib import Path
from xml.etree import ElementTree
from zipfile import ZipFile


def prepare_site_samples(preview):
    folder = Path("D:/下载/资源包")
    target = preview / "site_samples"
    groups = [
        ("*Medieval Gatehouse*.zip", "gatehouse.dae", "gatehouse", {".dae", ".jpg", ".png"}),
        ("*Small old house*.zip", "House.obj", "house", {".obj", ".mtl", ".jpg", ".png"}),
    ]
    for pattern, model, key, extensions in groups:
        archive, = folder.glob(pattern)
        with ZipFile(archive) as assets:
            source, = (p for p in assets.namelist() if Path(p).name == model)
            prefix = source.rsplit("/", 1)[0] + "/"
            for name in assets.namelist():
                if not name.startswith(prefix) or Path(name).suffix.lower() not in extensions:
                    continue
                rel = Path(name[len(prefix):])
                if rel.is_absolute() or ".." in rel.parts or rel.drive:
                    raise ValueError(f"素材路径无效：{name}")
                destination = target / key / rel
                destination.parent.mkdir(parents=True, exist_ok=True)
                payload = assets.read(name)
                if rel.name == "gatehouse.dae":
                    # 原场景自带预览摄像机和灯光，试玩沿用烬石的机位和照明。
                    root = ElementTree.fromstring(payload)
                    for node in root.iter():
                        for child in list(node):
                            if child.tag.rsplit("}", 1)[-1] in {"instance_camera", "instance_light"}:
                                node.remove(child)
                    ElementTree.register_namespace("", "http://www.collada.org/2005/11/COLLADASchema")
                    payload = ElementTree.tostring(root, encoding="utf-8", xml_declaration=True)
                destination.write_bytes(payload)
    sample_scene = Path(__file__).with_name("ember_site_samples.tscn.txt")
    shutil.copyfile(sample_scene, preview / "ember_site_samples.tscn")


def write_site_layout(preview):
    from draw_ember_building_plan import BUILDINGS, PROPS, PLAZA
    from draw_ember_first_area_plan import LOCAL_ROADS, MONSTERS, NPCS, ORIGIN, WORLD_ROADS

    def meters(point):
        return [round((value - start) * 10, 3) for value, start in zip(point, ORIGIN, strict=True)]

    layout = {
        "roads": [[meters(point) for point in road] for road in WORLD_ROADS + LOCAL_ROADS],
        "buildings": BUILDINGS,
        "props": PROPS,
        "plaza": PLAZA,
        "npcs": [[label, meters(point)] for _, label, point in NPCS],
        "hunts": [[label, meters(center)] for _, label, _, center in MONSTERS],
    }
    (preview / "site_layout.json").write_text(json.dumps(layout, ensure_ascii=False), encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--headless", action="store_true")
    parser.add_argument("--test-route", action="store_true")
    parser.add_argument("--test-rift-walk", action="store_true")
    parser.add_argument("--baseline", action="store_true")
    parser.add_argument("--shots", action="store_true")
    parser.add_argument("--fill", action="store_true", help="启用裂谷原模型填充")
    parser.add_argument("--art", action="store_true", help="启用烬石裂谷美术试制")
    parser.add_argument("--fill-shots", action="store_true", help="保存填充前后同机位证据")
    parser.add_argument("--map-alignment-shot", action="store_true", help="保存正北俯视图及地标投影")
    parser.add_argument("--world-map-roads", action="store_true", help="使用按世界底图绘制的首段道路")
    parser.add_argument("--test-map-roads", action="store_true", help="实测底图道路的两个接头")
    parser.add_argument("--site-graybox", action="store_true", help="打开烬石新址建筑灰盒")
    parser.add_argument("--test-site", action="store_true", help="实测新址往返和建筑进出")
    parser.add_argument("--site-shots", action="store_true", help="保存烬石新址实机截图")
    parser.add_argument("--site-samples", action="store_true", help="查看门房与小老房试摆")
    parser.add_argument("--site-editor", action="store_true", help="在 Godot 编辑器打开试摆场景")
    parser.add_argument("--lighting", choices=("current", "tuned", "forward", "forward-ao"),
                        help="在隔离样段比较光照和渲染方式")
    args = parser.parse_args()
    samples = args.site_samples or args.site_editor
    site = args.site_graybox or args.test_site or args.site_shots or samples
    if args.site_shots and (args.headless or args.test_site):
        parser.error("新址截图请用图形模式单独运行")
    map_roads = args.world_map_roads or args.test_map_roads
    if map_roads and args.baseline:
        parser.error("底图道路试制需要 Terrain3D")
    source = Path(__file__).resolve().parent
    workspace = source.parents[1]
    preview = workspace / ".local" / "ember_terrain3d"
    addon = Path("D:/换机交接_2026-11-25/D盘/分光剑影/地图试玩/环海大陆_Terrain3D全域/addons/terrain_3d")
    godot = Path("D:/Godot/Godot_v4.7.2-stable_win64_console.exe")
    if not (addon / "terrain.gdextension").is_file():
        parser.error(f"缺少交接工程中的 Terrain3D：{addon}")
    shutil.copytree(source, preview, dirs_exist_ok=True, ignore=shutil.ignore_patterns(".godot", "__pycache__"))
    plugin = preview / "addons" / "terrain_3d"
    if not (plugin / "terrain.gdextension").exists():
        shutil.copytree(addon, plugin, dirs_exist_ok=True)
    base = [str(godot), "--path", str(preview)]
    if site:
        write_site_layout(preview)
    if samples:
        prepare_site_samples(preview)
    subprocess.run(base + ["--headless", "--import"], check=True)
    if site:
        scene = "res://ember_site_samples.tscn" if samples else "res://ember_site_graybox.tscn"
        if args.site_editor:
            return subprocess.call(base + ["--editor", scene])
        engine_args = ["--headless", "--fixed-fps", "60"] if args.headless else []
        flags = ["--test-site"] if args.test_site else []
        if args.site_shots:
            flags.append("--site-shots")
        return subprocess.call(base + engine_args + [scene, "--", *flags])
    if not map_roads:
        subprocess.run(base + ["--headless", "--", "--bake-river"], check=True)
    engine_args = ["--headless", "--fixed-fps", "60"] if args.headless else []
    flags = ["--raiderz-visual", "--rift-entry"]
    if args.lighting:
        if args.lighting.startswith("forward"):
            engine_args.extend(["--rendering-method", "forward_plus", "--rendering-driver", "vulkan"])
        flags.append(f"--rift-lighting={args.lighting}")
    if not args.baseline:
        flags.append("--terrain3d-preview")
    if args.fill or args.art:
        flags.append("--rift-fill")
    if args.art:
        flags.append("--rift-art")
    if args.test_route:
        flags.append("--test-route")
    if args.test_rift_walk:
        flags.append("--test-rift-walk")
    if args.shots or args.fill_shots:
        flags.append("--rift-shots")
    if args.fill_shots:
        flags.append("--rift-fill-shots")
    if args.map_alignment_shot:
        flags.append("--map-alignment-shot")
    if map_roads:
        flags.append("--world-map-roads")
    if args.test_map_roads:
        flags.append("--test-map-roads")
    return subprocess.call(base + engine_args + ["--", *flags])


if __name__ == "__main__":
    raise SystemExit(main())
