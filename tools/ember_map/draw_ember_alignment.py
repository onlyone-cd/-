"""将烬石 Terrain3D 俯拍和高清底图放到同一比例、同一朝向。"""

import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw

from draw_world_plan import HD_SCALE, font, load_tiles, scaled_box


# 单位为原图像素，沿用世界总图已标注的 500 米白框。
ORIGIN = (661, 956)
CROP = (651, 946, 721, 1016)
CANDIDATE_ORIGIN = (641, 986)
CANDIDATE_CROP = (620, 970, 730, 1080)
METERS_PER_PIXEL = 10
PANEL_SIZE = 630
SITES = ["城门", "旧矿道", "裂谷猎场", "哨塔", "工坊", "东侧河岸出口", "西侧林道出口"]


def world_pixel(x, z, origin=ORIGIN):
    return origin[0] + x / METERS_PER_PIXEL, origin[1] + z / METERS_PER_PIXEL


def mark(image, data, extensions, origin=ORIGIN, crop=CROP):
    def panel_point(x, z):
        u, v = world_pixel(x, z, origin)
        scale = PANEL_SIZE / (crop[2] - crop[0])
        return (u - crop[0]) * scale, (v - crop[1]) * scale

    draw = ImageDraw.Draw(image)
    draw.rectangle((*panel_point(0, 0), *panel_point(500, 500)), outline="#fff4da", width=2)
    for route in data["roads"]:
        if not extensions:
            route = [point for point in route if 0 <= point[0] <= 500 and 0 <= point[1] <= 500]
        points = [panel_point(point[0], point[1]) for point in route]
        draw.line(points, fill="#183c41", width=7, joint="curve")
        draw.line(points, fill="#74f4e3", width=3, joint="curve")
    for number, name in enumerate(SITES, 1):
        x, z, *_ = data["sites"][name]
        u, v = panel_point(x, z)
        draw.ellipse((u - 12, v - 12, u + 12, v + 12), fill="#192e36", outline="#ffe29d", width=2)
        draw.text((u, v - 1), str(number), anchor="mm", font=font(14), fill="#fff4da")


def terrain_panel(capture, data):
    (x0, z0, left, top), (x1, z1, right, bottom) = data["bounds"]
    assert (x0, z0, x1, z1) == (0, 0, 500, 500)
    assert right > left and bottom > top
    assert abs((right - left) / (bottom - top) - 1) < 0.001
    points = [*data["sites"].values(), *(point for road in data["roads"] for point in road)]
    for x, z, sx, sy, *_ in points:
        assert abs(sx - (left + (right - left) * x / 500)) < 0.1
        assert abs(sy - (top + (bottom - top) * z / 500)) < 0.1
    image = Image.new("RGB", (PANEL_SIZE, PANEL_SIZE), "#253138")
    with Image.open(capture) as shot:
        terrain = shot.convert("RGB").transform(
            (450, 450), Image.Transform.EXTENT, (left, top, right, bottom), Image.Resampling.BICUBIC
        )
    image.paste(terrain, (90, 90))
    return image


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tiles", type=Path)
    parser.add_argument("capture", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    data = json.loads((args.capture / "alignment.json").read_text(encoding="utf-8"))
    base = load_tiles(args.tiles)
    map_panel = base.crop(scaled_box(CROP, HD_SCALE)).convert("RGB")
    map_panel = map_panel.resize((PANEL_SIZE, PANEL_SIZE), Image.Resampling.LANCZOS)
    scene = terrain_panel(args.capture / "terrain_top.png", data)
    mark(map_panel, data, extensions=True)
    mark(scene, data, extensions=False)
    output = Image.new("RGB", (1320, 838), "#19242a")
    draw = ImageDraw.Draw(output)
    draw.text((20, 16), "烬石边城 · 500×500 米首段对照", font=font(30), fill="#fff2d8")
    draw.text((20, 64), "高清世界底图 · 现有走面投影", font=font(20), fill="#d7e2df")
    draw.text((670, 64), "Terrain3D 实机 · 正北俯视", font=font(20), fill="#d7e2df")
    output.paste(map_panel, (20, 100))
    output.paste(scene, (670, 100))
    draw.text((20, 749), "① 城门    ② 旧矿道    ③ 裂谷猎场    ④ 哨塔    ⑤ 工坊    ⑥ 东侧河岸出口    ⑦ 西侧林道出口",
              font=font(19), fill="#fff2d8")
    draw.line((20, 796, 110, 796), fill="#fff2d8", width=3)
    draw.text((122, 783), "100 米    |    上为北    |    白框为首段    |    青线为现有 3D 路心",
              font=font(18), fill="#d7e2df")
    args.output.mkdir(parents=True, exist_ok=True)
    output.save(args.output / "烬石首段总图与实景对照.png")
    candidate = base.crop(scaled_box(CANDIDATE_CROP, HD_SCALE)).convert("RGB")
    candidate = candidate.resize((PANEL_SIZE, PANEL_SIZE), Image.Resampling.LANCZOS)
    mark(candidate, data, True, CANDIDATE_ORIGIN, CANDIDATE_CROP)
    preview = Image.new("RGB", (670, 752), "#19242a")
    caption = ImageDraw.Draw(preview)
    caption.text((20, 12), "烬石首段 · 向西南平移候选", font=font(27), fill="#fff2d8")
    caption.text((20, 49), "向西 200 米、向南 300 米 · 保持比例和北向", font=font(17), fill="#d7e2df")
    preview.paste(candidate, (20, 78))
    caption.text((20, 720), "白框为 500 米首段 · 青线为现有 3D 路心 · 地标编号同主图",
                 font=font(16), fill="#d7e2df")
    preview.save(args.output / "烬石首段西南平移候选.png")
    print("EMBER PROJECTION PASS", f"sites={len(data['sites'])}")
    for name in SITES:
        x, z, _, _, y = data["sites"][name]
        u, v = world_pixel(x, z)
        print(f"{name}: X={x:g} Y={y:.2f} Z={z:g}, 原图=({u:.1f}, {v:.1f})")


if __name__ == "__main__":
    main()
