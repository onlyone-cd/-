"""提取泰雷斯地表源证据及本机 Godot 对照贴图。"""

import argparse
import struct
import subprocess
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[2]
CONVERSION = ROOT / ".local" / "raiderz_conversion"
TILES = (
    "Teress_ground_k11", "Teress_ground_k13", "Teress_ground_k12", "Teress_farmland_f01",
    "Teress_stone_g02", "Teress_stone_g02_nm", "Teress_ground_f06", "Teress_ground_f06_nm",
    "Teress_ground_f04", "Teress_ground_f04_nm", "Teress_stone_g01", "Teress_stone_g01_nm",
)


def run(client: Path) -> None:
    probe = CONVERSION / "a0_probe"
    target = CONVERSION / "ember_ground"
    target.mkdir(parents=True, exist_ok=True)
    tiles = [f"Tile/{name}.dds" for name in TILES]
    masks = [f"Teress_Plain/Teress_Plain_mask{index}.dds" for index in range(8)]
    subprocess.run([
        "java", "--enable-native-access=ALL-UNNAMED", f"-Djava.library.path={probe}",
        "-cp", f"{probe / 'RZPacker.jar'};{probe / 'snappy-java-1.1.10.7.jar'}",
        str(ROOT / "tools" / "raiderz" / "ExtractRaiderz.java"), str(client), str(target),
        *tiles, *masks, "Teress_Plain/Teress_Plain_baked.dds",
        "Teress_Plain/Teress_Plain_grass.dds", "Teress_Plain/Teress_Plain_grass.grs",
    ], cwd=client, check=True)
    for name in tiles:
        path = target / name
        with Image.open(path) as texture:
            texture.save(target / f"{path.stem.lower()}.png")
    with Image.open(target / "Teress_Plain" / "Teress_Plain_grass.dds") as grass:
        grass.save(target / "Teress_Plain_grass.png")
    for name in masks:
        path = target / name
        data = path.read_bytes()
        height, width = struct.unpack_from("<II", data, 12)
        fmt = struct.unpack_from("<8I", data, 76)
        if data[:4] != b"DDS " or fmt != (32, 2, 0, 8, 0, 0, 0, 255) or len(data) != 128 + width * height:
            raise ValueError(f"泰雷斯蒙版格式发生变化：{path.name}")
        Image.frombytes("L", (width, height), data[128:]).save(target / f"{path.stem.lower()}.png")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("client", type=Path, help="美服完整版中的 RaiderZ NA 目录")
    run(parser.parse_args().client.resolve(strict=True))
