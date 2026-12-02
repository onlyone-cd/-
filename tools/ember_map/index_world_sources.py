"""按七区生产需求盘点完整版客户端归档。"""

import csv
import re
from pathlib import Path, PurePosixPath


ROOT = Path(__file__).resolve().parents[2]
CONVERSION = ROOT / ".local" / "raiderz_conversion"
AREAS = {
    "烬石边城": ("ingen-freeport", "rengot-village"),
    "幽杉林": ("rengot-village", "teress-plain", "the_forbidden_shrine"),
    "鸦桥关": ("grand wall of the silent", "rinden_hills", "riode"),
    "风鬃原": ("teress-plain", "rinden_hills", "limos_desert"),
    "灰盐泽": ("marsh_kowen", "swamp_of_the_silence"),
    "断冠岭": ("mt-eda", "rinden_hills"),
    "赤渊火原": ("aranvas_volcano", "grand wall of the silent"),
}


def asset_kind(path: str) -> str:
    lowered = path.lower()
    for suffix, label in (
        (".scene.xml", "场景"), (".elu.lod.xml", "LOD 定义"), (".elu.xml", "材质定义"),
        (".elu", "网格"), (".spt", "植被源"), (".grs", "草层"), (".dds", "纹理"),
        (".obstacle", "障碍"), (".cl2", "碰撞"), (".zone.env.xml", "环境配置"),
        (".zone.xml", "区域配置"),
    ):
        if lowered.endswith(suffix):
            return label
    return "其他依赖"


def main() -> None:
    index = CONVERSION / "a0_probe" / "fileindex.txt"
    destination = ROOT / ".local" / "ember_map" / "world_source_inventory.csv"
    destination.parent.mkdir(parents=True, exist_ok=True)
    with destination.open("w", encoding="utf-8-sig", newline="") as output:
        writer = csv.writer(output)
        writer.writerow(("区域候选", "归档", "条目路径", "类型", "字节", "索引校验"))
        for line in index.read_text(encoding="utf-8-sig").splitlines()[1:]:
            match = re.fullmatch(r"(\S+) (.+) (\d+) (-?\d+)", line)
            if match is None:
                raise ValueError(f"无法读取归档索引项：{line}")
            volume, path, size, checksum = match.groups()
            parts = PurePosixPath(path.lower()).parts
            kind = asset_kind(path)
            if parts[0] == "mapobject":
                regions = "、".join(area for area, folders in AREAS.items() if parts[1] in folders)
                writer.writerow((regions or "通用库待筛选", volume, path, kind, size, checksum))
            elif parts[0] == "speedtree" or volume.lower().startswith("data/zone"):
                writer.writerow(("全区待配对", volume, path, kind, size, checksum))
    print(destination)


if __name__ == "__main__":
    main()
