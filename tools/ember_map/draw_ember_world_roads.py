"""用高清九块画出烬石周边可辨道路和待补接段。"""

import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw

from draw_ember_alignment import terrain_panel
from draw_world_plan import HD_SCALE, font, load_tiles, scaled_box


# 原图像素。亮线沿高清底图路面判读，短段缺口单独表示。
JUNCTION = (646, 989)
VISIBLE_ROADS = [
    [(569, 979), (573, 988), (585, 990), (602, 987), (613, 987), (622, 983), (634, 981), (643, 978), JUNCTION],
    [(450, 1052), (466, 1038), (479, 1031), (493, 1035), (505, 1035), (520, 1027), (535, 1021),
     (549, 1014), (567, 1012), (578, 1021), (593, 1016), (604, 1010), (617, 1007),
     (629, 1011), (636, 1017), (638, 1031), (639, 1043)],
    [(643, 978), (638, 965), (637, 953)],
    [JUNCTION, (650, 1000), (651, 1009), (657, 1019), (665, 1031), (676, 1040),
     (691, 1052), (704, 1057), (717, 1061), (725, 1068), (738, 1067), (753, 1063), (768, 1060)],
    [(704, 1121), (722, 1114), (739, 1109), (748, 1105), (763, 1105), (780, 1107),
     (796, 1107), (808, 1110), (818, 1107), (825, 1103), (839, 1104), (850, 1108), (862, 1105)],
]
GAPS = [
    [(639, 1043), (646, 1041), (651, 1032), (660, 1029), (665, 1031)],
    [(768, 1060), (761, 1073), (755, 1085), (749, 1097), (748, 1105)],
]
ORIGIN = (610, 980)
FRAME = (*ORIGIN, ORIGIN[0] + 50, ORIGIN[1] + 50)
LOCAL_CONNECTIONS = [
    [(610, 1008.6), (617, 1008), (621.2, 1012.8)],
    [(641.4, 1006.7), (645, 1008), (651, 1009)],
]


def panel(base, box, scale, loop, detail):
    x, y, right, bottom = box
    width, height = (right - x) * scale, (bottom - y) * scale
    image = base.crop(scaled_box(box, HD_SCALE)).convert("RGB").resize((width, height), Image.Resampling.LANCZOS)
    draw = ImageDraw.Draw(image)

    def pixel(point):
        return (point[0] - x) * scale, (point[1] - y) * scale

    def line(points, color, width):
        projected = list(map(pixel, points))
        draw.line(projected, fill="#223038", width=width + 4, joint="curve")
        draw.line(projected, fill=color, width=width, joint="curve")

    def dashed(points, color):
        for start, end in zip(points, points[1:]):
            a, b = pixel(start), pixel(end)
            length = max(1, int(((b[0] - a[0]) ** 2 + (b[1] - a[1]) ** 2) ** 0.5))
            for offset in range(0, length, 13):
                segment = [tuple(p + (q - p) * t / length for p, q in zip(a, b))
                           for t in (offset, min(length, offset + 7))]
                draw.line(segment, fill=color, width=4)

    draw.rectangle((*pixel(FRAME[:2]), *pixel(FRAME[2:])), outline="#fff5d8", width=2)
    for path in VISIBLE_ROADS:
        line(path, "#ffd784", 4)
    for path in GAPS:
        dashed(path, "#fff2bd")
    line(loop, "#70e4ec", 3)
    for path in LOCAL_CONNECTIONS:
        dashed(path, "#8cf3fa")

    labels = (
        [((643, 978), "底图岔口", (7, 9)), ((610, 1008.6), "西侧接入", (-35, 12)), ((651, 1009), "南向主路", (9, 4))]
        if detail else
        [((479, 1031), "幽杉林方向", (-43, -23)), (JUNCTION, "烬石候选", (11, -21)),
         ((754, 1084), "待核接段", (12, -5)), ((850, 1108), "鸦桥关方向", (-30, 13))]
    )
    for point, name, offset in labels:
        u, v = pixel(point)
        draw.ellipse((u - 4, v - 4, u + 4, v + 4), fill="#fff5d8", outline="#223038")
        draw.text((u + offset[0], v + offset[1]), name, font=font(17), fill="#fff5d8", stroke_width=2, stroke_fill="#223038")
    return image


def draw_terrain_comparison(base, data, folder, output):
    x, y = ORIGIN
    size = 450
    crop = scaled_box((x, y, x + 50, y + 50), HD_SCALE)
    reference = base.crop(crop).convert("RGB").resize((size, size), Image.Resampling.LANCZOS)
    terrain = terrain_panel(folder / "terrain_top.png", data).crop((90, 90, 540, 540))
    colors = ["#79ebef", "#ffda84", "#9df1f1", "#ffda84", "#9df1f1"]
    for image in [reference, terrain]:
        draw = ImageDraw.Draw(image)
        for road, color in zip(data["roads"], colors, strict=True):
            points = [(px * size / 500, pz * size / 500) for px, pz, *_ in road]
            draw.line(points, fill="#263638", width=6, joint="curve")
            draw.line(points, fill=color, width=3, joint="curve")

    result = Image.new("RGB", (960, 936), "#19242a")
    draw = ImageDraw.Draw(result)
    draw.text((20, 16), "烬石首段 · 底图道路与 3D 走面", font=font(27), fill="#fff2d8")
    draw.text((20, 60), "高清世界底图 · 原图起点 (610, 980)", font=font(18), fill="#dbebe9")
    draw.text((490, 60), "Terrain3D 实机俯视 · 上为北", font=font(18), fill="#dbebe9")
    result.paste(reference, (20, 90))
    result.paste(terrain, (490, 90))
    draw.text((20, 552), "图幅 500×500 米    金线 底图主路    青线 区内环线和接头", font=font(17), fill="#fff2d8")
    for index, (name, label) in enumerate([("west", "西侧林谷接头"), ("south", "南向主路接头")]):
        left = 20 + 470 * index
        draw.text((left, 601), label, font=font(18), fill="#dbebe9")
        with Image.open(folder / f"{name}.png") as shot:
            shot.thumbnail((450, 290), Image.Resampling.LANCZOS)
            result.paste(shot, (left, 631))
    result.save(output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tiles", type=Path)
    parser.add_argument("alignment", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--terrain-comparison", action="store_true", help="使用 3D 接头截图和场景路点生成对照")
    args = parser.parse_args()
    data = json.loads(args.alignment.read_text(encoding="utf-8"))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    base = load_tiles(args.tiles)
    if args.terrain_comparison:
        draw_terrain_comparison(base, data, args.alignment.parent, args.output)
        return
    loop = [(ORIGIN[0] + x / 10, ORIGIN[1] + z / 10) for x, z, *_ in data["roads"][0]]
    assert loop[0] == loop[-1]
    regional = panel(base, (425, 935, 900, 1150), 2, loop, False)
    local = panel(base, (598, 970, 678, 1050), 5, loop, True)
    image = Image.new("RGB", (regional.width + local.width + 60, 588), "#19242a")
    draw = ImageDraw.Draw(image)
    draw.text((20, 16), "烬石边城 · 按世界地图道路接入", font=font(30), fill="#fff2d8")
    draw.text((20, 63), "区域路网 · 上为北", font=font(18), fill="#dbebe9")
    draw.text((990, 63), "烬石首段近图 · 白框 500×500 米", font=font(18), fill="#dbebe9")
    image.paste(regional, (20, 94))
    image.paste(local, (990, 94))
    draw.text((20, 545), "金线 底图可见道路    浅金虚线 待核接段    青线 现有区内环线    青色虚线 建议接入口",
              font=font(18), fill="#fff2d8")
    image.save(args.output)


if __name__ == "__main__":
    main()
