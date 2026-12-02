"""提取自由港样板的场景依赖，所有产物写入本地隔离目录。"""
import argparse
import re
import subprocess
from collections import defaultdict
from pathlib import Path
from xml.etree import ElementTree as XML

ROOT_SCENES = ("ingen_freeport_gate01.scene.xml", "ingen_rguild_bridge_gh01.scene.xml", "ingen_smith.scene.xml", "ingen_freeport.scene.xml")
PLAINS_SCENES = ("teress_fense_k11.scene.xml", "teress_fense_k12.scene.xml",
                 "teress_lantern_k01.scene.xml", "teress_rock_k03.scene.xml")
CAMP_SCENES = ("teress_house_09.scene.xml", "rengot_firewood_k01.scene.xml", "rengot_fence_k01.scene.xml")
EMBER_SCENES = ("teress_watchtower_01.scene.xml",)
SITE_SCENES = ("grandwall_gate_01_wall.scene.xml",
               "teress_warehouse01.scene.xml", "teress_tent_02.scene.xml",
               "ingen_street_stall_wood1.scene.xml", "ingen_house_k05.scene.xml",
               "teress_house_09.scene.xml", "rengot_cavern_k01.scene.xml",
               "teress_lantern_k01.scene.xml", "rengot_fence_k01.scene.xml",
               "rengot_firewood_k01.scene.xml")
SITE_TEXTURES = ("ingen_floor_stone_k05.tga.dds", "ingen_floor_stone_k05_nm.tga.dds")
RIFT_SCENES = ("teress_rock_k01.scene.xml", "teress_rock_k02.scene.xml", "article_bush01.scene.xml")
BUCKEYE_ASSETS = ("k_teress_CaliforniaBuckeye_RT.spt", "CaliforniaBuckeyeBark.dds", "teress_com_k01_diffuse.tga.dds")
ELM_ASSETS = ("k_teress_ElmStocky_RT.spt", "k_teress_ElmStocky_RT_2.spt", "ElmStockyBark.dds", "teress_com_k01_diffuse.tga.dds")
FIR_ASSETS = ("Rengot_DouglasFir.spt", "DouglasFirBark.dds", "Rengot_com_k01_Diffuse.tga.dds")


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("client", type=Path)
    args.add_argument("probe", type=Path)
    args.add_argument("output", type=Path)
    selection = args.add_mutually_exclusive_group()
    selection.add_argument("--plains", action="store_true", help="提取泰雷斯首批摆件")
    selection.add_argument("--camp", action="store_true", help="提取伐木营的原木屋和柴堆")
    selection.add_argument("--ember", action="store_true", help="提取烬石首段哨塔")
    selection.add_argument("--ember-site", action="store_true", help="提取烬石城墙、街区建筑和街面")
    selection.add_argument("--rift", action="store_true", help="提取裂谷岩体和低灌木")
    selection.add_argument("--buckeye", action="store_true", help="提取泰雷斯七叶树与原纹理")
    selection.add_argument("--elm", action="store_true", help="提取泰雷斯两种榆树与原纹理")
    selection.add_argument("--fir", action="store_true", help="提取伦戈特花旗松与原纹理")
    cfg = args.parse_args()
    client, probe, output = [p.resolve() for p in (cfg.client, cfg.probe, cfg.output)]
    output.mkdir(parents=True, exist_ok=True)
    by_name = defaultdict(set)
    for line in (probe / "fileindex.txt").read_text(encoding="utf-8-sig").splitlines()[1:]:
        match = re.fullmatch(r"\S+ (.+) \d+ -?\d+", line)
        if match:
            path = match.group(1)
            by_name[Path(path).name.lower()].add(path)

    def resolve(name, parent="MapObject/ingen-freeport"):
        options = by_name[Path(name).name.lower()]
        expected = f"{parent}/{name}".lower()
        local = [p for p in options if p.lower() == expected]
        if len(local) == 1:
            return local[0]
        if len(options) == 1:
            return next(iter(options))
        raise ValueError(f"归档依赖无法唯一定位：{name} ({sorted(options)})")

    def extract(paths):
        missing = sorted(p for p in set(paths) if not (output / p).is_file())
        if not missing:
            return
        tool = Path(__file__).with_name("ExtractRaiderz.java").resolve()
        subprocess.run([
            "java", "--enable-native-access=ALL-UNNAMED", f"-Djava.library.path={probe}",
            f"-XX:ErrorFile={probe / 'hs_err_pid%p.log'}", "-cp",
            f"{probe / 'RZPacker.jar'};{probe / 'snappy-java-1.1.10.7.jar'}",
            str(tool), str(client), str(output), *missing,
        ], cwd=client, check=True)

    if cfg.buckeye or cfg.elm or cfg.fir:
        assets = BUCKEYE_ASSETS if cfg.buckeye else ELM_ASSETS if cfg.elm else FIR_ASSETS
        extract(resolve(name, "SpeedTree") for name in assets)
        print("原 SPT 与贴图已提取")
        return
    roots = SITE_SCENES if cfg.ember_site else RIFT_SCENES if cfg.rift else EMBER_SCENES if cfg.ember else CAMP_SCENES if cfg.camp else PLAINS_SCENES if cfg.plains else ROOT_SCENES
    folder = "MapObject/teress-plain" if cfg.plains or cfg.ember or cfg.rift else "MapObject/ingen-freeport"
    pending = {resolve(name, folder) for name in roots}
    scenes, meshes = set(), set()
    while pending:
        extract(pending)
        next_scenes = set()
        for path in pending:
            for node in XML.parse(output / path).iter():
                if node.tag not in ("ACTOR", "SCENEINSTANCE"):
                    continue
                reference = node.findtext("PROPERTY/FILENAME")
                if not reference:
                    continue
                name = reference.strip()
                dependency = resolve(name, Path(path).parent.as_posix())
                if dependency.lower().endswith(".scene.xml"):
                    next_scenes.add(dependency)
                elif dependency.lower().endswith(".elu"):
                    meshes.add(dependency)
                else:
                    raise ValueError(f"场景依赖类型未知：{dependency}")
        scenes.update(pending)
        pending = next_scenes - scenes

    materials = {resolve(Path(p).name + ".xml", Path(p).parent.as_posix()) for p in meshes}
    extract(meshes | materials)
    textures = set()
    if cfg.ember_site:
        textures.update(resolve(name, "Map") for name in SITE_TEXTURES)
    for path in materials:
        definition = XML.parse(output / path)
        for map_kind in (("DIFFUSEMAP", "OPACITYMAP") if cfg.rift else ("DIFFUSEMAP",)):
            for node in definition.iter(map_kind):
                if node.text and node.text.strip():
                    textures.add(resolve(node.text.strip()))
    extract(textures)
    print(f"场景 {len(scenes)}，网格 {len(meshes)}，材质表 {len(materials)}，原色贴图 {len(textures)}")


if __name__ == "__main__":
    main()

