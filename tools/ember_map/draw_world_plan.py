"""使用用户提供的无字世界底图，生成同坐标的总图和分图。"""

import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


SIZE = (1888, 1344)
TILE_X = (0, 629, 1258, 1888)
TILE_Y = (0, 448, 896, 1344)
HD_SCALE = 3
# 下列描点以 720×512 对照图读取，绘制时换算回原图像素。
RIDGES = [
    [(35, 43), (61, 31), (80, 35), (99, 48), (84, 67)],
    [(222, 91), (242, 74), (268, 90), (290, 81), (320, 73), (346, 67), (370, 51)],
    [(478, 106), (505, 89), (525, 71), (544, 63), (573, 82), (602, 84), (630, 110)],
    [(274, 139), (291, 127), (310, 138), (328, 128), (345, 125), (367, 132), (385, 130)],
    [(398, 131), (410, 127), (421, 121)],
    [(295, 183), (315, 176), (335, 170), (358, 174), (383, 176), (412, 188), (438, 199)],
    [(130, 178), (146, 194), (153, 217), (165, 227), (185, 234)],
    [(198, 311), (208, 300), (219, 309), (228, 326), (242, 338), (250, 355)],
    [(154, 353), (168, 345), (178, 360), (193, 372)],
    [(576, 230), (602, 227), (624, 230), (643, 240), (666, 232)],
    [(580, 384), (598, 378), (613, 361), (630, 372), (643, 386)],
    [(363, 391), (382, 384), (400, 393), (420, 401)],
    [(286, 453), (297, 443), (309, 443), (321, 450)],
]

# 沿有字、无字两版可见通路对照描绘，断线处留给后续局部设计。
TRUNKS = [
    [(50, 155), (80, 155), (101, 162), (127, 163), (149, 166), (171, 173), (189, 172), (208, 173), (226, 159), (248, 160), (273, 165), (296, 157), (316, 147), (345, 146), (371, 151), (404, 155), (429, 163), (455, 166), (478, 176), (487, 194), (499, 210), (523, 219), (547, 229), (565, 227)],
    [(127, 163), (129, 177), (143, 193), (151, 207), (145, 226), (154, 241), (173, 244), (194, 245), (205, 257), (217, 265), (225, 273), (238, 277), (259, 272), (279, 273), (302, 260)],
    [(154, 241), (149, 258), (140, 275), (151, 292), (151, 305), (144, 323), (151, 336), (151, 349), (161, 365), (177, 375)],
    [(565, 227), (568, 244), (579, 257), (591, 273), (596, 293), (608, 308), (608, 325), (613, 337), (614, 355)],
    [(614, 355), (626, 356), (639, 365), (652, 382), (661, 401), (649, 417), (625, 423), (607, 426), (591, 421)],
]

REGIONS = [
    ("烬石边城", "#ffba64", [(627, 954), (654, 935), (705, 939), (731, 959), (730, 1002), (698, 1029), (649, 1020), (623, 993)], (252, 374), (-65, -52)),
    ("幽杉林", "#88df9e", [(171, 385), (197, 381), (212, 390), (208, 410), (194, 420), (170, 417), (163, 401)], (184, 401), (-96, 12)),
    ("鸦桥关", "#c7d6ff", [(299, 424), (322, 421), (337, 426), (339, 439), (332, 448), (320, 445), (303, 445), (296, 435)], (322, 434), (14, -28)),
    ("风鬃原", "#e5ef9a", [(259, 397), (279, 391), (299, 397), (311, 408), (304, 419), (288, 426), (266, 422), (255, 410)], (289, 414), (8, -42)),
    ("灰盐泽", "#9ae9ec", [(304, 447), (318, 446), (331, 450), (336, 449), (334, 456), (323, 460), (312, 463), (300, 466), (294, 458)], (321, 454), (15, 16)),
    ("断冠岭", "#e7d6ca", [(194, 316), (209, 303), (221, 307), (236, 320), (247, 330), (253, 348), (236, 356), (218, 349), (200, 340)], (227, 329), (-119, -44)),
]

# 首发区候选走廊，经过谷地或可设计山口。沿线桥位及坡度待灰盒核定。
LINKS = [
    ("烬石边城", "鸦桥关", [(252, 374), (259, 389), (271, 400), (274, 413), (291, 420), (308, 420), (319, 427), (322, 434)]),
    ("烬石边城", "幽杉林", [(252, 374), (236, 375), (219, 375), (205, 376), (194, 384), (184, 401)]),
    ("幽杉林", "鸦桥关", [(184, 401), (198, 398), (213, 402), (225, 407), (243, 415), (256, 429), (273, 434), (292, 430), (306, 433), (322, 434)]),
    ("鸦桥关", "风鬃原", [(322, 434), (319, 427), (308, 420), (291, 420), (289, 414)]),
    ("鸦桥关", "灰盐泽", [(322, 434), (332, 440), (330, 447), (321, 454)]),
    ("风鬃原", "灰盐泽", [(289, 414), (289, 426), (296, 435), (302, 440), (313, 444), (321, 454)]),
    ("鸦桥关", "断冠岭", [(322, 434), (319, 427), (308, 420), (291, 420), (274, 413), (271, 400), (259, 389), (251, 366), (235, 351), (231, 340), (227, 329)]),
]

CROPS = [
    ("02_西北", (0, 0, 1024, 760)), ("03_东北", (864, 0, 1888, 760)),
    ("04_西南", (0, 600, 1024, 1344)), ("05_东南", (864, 600, 1888, 1344)),
    ("06_首发区域近图", (310, 760, 920, 1290)),
]


def xy(point):
    return round(point[0] * SIZE[0] / 720), round(point[1] * SIZE[1] / 512)


def font(size):
    return ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", size)


def tile_boxes():
    for top, bottom in zip(TILE_Y, TILE_Y[1:]):
        for left, right in zip(TILE_X, TILE_X[1:]):
            yield left, top, right, bottom


def scaled_box(box, scale):
    return tuple(value * scale for value in box)


def load_tiles(folder):
    canvas = Image.new("RGBA", (SIZE[0] * HD_SCALE, SIZE[1] * HD_SCALE))
    for number, box in enumerate(tile_boxes(), start=1):
        x0, y0, x1, y1 = scaled_box(box, HD_SCALE)
        path = folder / f"{number}.png"
        with Image.open(path) as source:
            if source.size != SIZE:
                raise ValueError(f"{path} 需为 {SIZE[0]}×{SIZE[1]}，实际为 {source.size}")
            tile = source.convert("RGBA").resize((x1 - x0, y1 - y0), Image.Resampling.LANCZOS)
            canvas.paste(tile, (x0, y0))
    return canvas


def draw_map(base, scale=1):
    layers = [Image.new("RGBA", base.size) for _ in range(3)]
    areas, lines, labels = [ImageDraw.Draw(layer) for layer in layers]
    for name, color, points, _, _ in REGIONS:
        points = points if name == "烬石边城" else list(map(xy, points))
        points = [scaled_box(point, scale) for point in points]
        areas.polygon(points, fill=color + "42")
        areas.line(points + points[:1], fill=color, width=3 * scale, joint="curve")
    for ridge in RIDGES:
        lines.line([scaled_box(xy(point), scale) for point in ridge], fill="#f6ba73d8", width=4 * scale, joint="curve")
    for paths, color, width in [(TRUNKS, "#a3ddd4", 3), ([points for _, _, points in LINKS], "#65fff0", 5)]:
        for path in paths:
            points = [scaled_box(xy(point), scale) for point in path]
            lines.line(points, fill="#203837", width=(width + 4) * scale, joint="curve")
            lines.line(points, fill=color, width=width * scale, joint="curve")
    labels.rectangle(scaled_box((661, 956, 711, 1006), scale), outline="#fff8eb", width=2 * scale)
    for point in [(320.5, 430), (318.5, 434), (307.5, 442)]:
        x, y = xy(point)
        labels.rectangle(scaled_box((x - 3, y - 3, x + 3, y + 3), scale), fill="#ffe29d", outline="#253b3d", width=scale)
    for name, color, _, anchor, offset in REGIONS:
        x, y = xy(anchor)
        labels.ellipse(scaled_box((x - 4, y - 4, x + 4, y + 4), scale), fill=color, outline="#182228", width=scale)
        position = scaled_box((x + offset[0], y + offset[1]), scale)
        labels.text(position, name, font=font(19 * scale), fill=color, stroke_width=2 * scale, stroke_fill="#182228")
    for point, text in [((59, 22), "西北冰原"), ((294, 36), "北部雪山"), ((37, 273), "西部沙地"),
                        ((326, 249), "内海"), ((552, 158), "东部湖区"), ((626, 404), "东南丘陵"),
                        ((367, 470), "离岸火山区 · 赤渊参考，落位待定")]:
        labels.text(scaled_box(xy(point), scale), text, font=font(18 * scale), fill="#faf2d9", stroke_width=2 * scale, stroke_fill="#182228")
    for layer in layers:
        base = Image.alpha_composite(base, layer)
    return base.convert("RGB")


def panel(image, name, subtitle, output, scale=1):
    width, height = image.size
    canvas = Image.new("RGB", (width + 48, height + 161), "#182228")
    draw = ImageDraw.Draw(canvas)
    draw.text((24, 12), "《渊猎》" + name, fill="#fff5de", font=font(29))
    draw.text((24, 53), subtitle, fill="#d7e1df", font=font(17))
    canvas.paste(image, (24, 86))
    y = height + 102
    scale_end = 24 + 100 * scale
    draw.line((24, y + 10, scale_end, y + 10), fill="white", width=3)
    draw.text((scale_end + 10, y), "1 公里", fill="white", font=font(16))
    draw.text((scale_end + 100, y), "淡青 原图通路 · 亮青 首发走廊 · 金线 山脊", fill="#d7e1df", font=font(16))
    draw.text((24, y + 25), "色块 拟选分区 · 白框 试玩首段 · 黄点 桥涵候选", fill="#d7e1df", font=font(16))
    canvas.save(output)
    return canvas


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    scale = HD_SCALE if args.source.is_dir() else 1
    try:
        if args.source.is_dir():
            base = load_tiles(args.source)
        else:
            with Image.open(args.source) as source:
                if source.size != SIZE:
                    raise ValueError(f"底图需为 {SIZE[0]}×{SIZE[1]}，实际为 {source.size}")
                base = source.convert("RGBA")
    except (OSError, ValueError) as error:
        parser.error(str(error))
    marked = draw_map(base, scale)
    args.output.mkdir(parents=True, exist_ok=True)
    subtitle = "原图 1 像素＝10 米 · 范围 18.88×13.44 公里 · 分区及首发走廊为草案"
    full = panel(marked, "世界总图 · 地貌与首发区", subtitle, args.output / "01_世界总图.png", scale)
    preview = full
    preview.thumbnail((1150, 950), Image.Resampling.LANCZOS)
    preview.save(args.output / "世界总图预览.jpg", quality=88)
    crops = CROPS
    if scale > 1:
        crops = [(f"{i:02}_图块{i}", box) for i, box in enumerate(tile_boxes(), start=1)]
        panel(marked.crop(scaled_box(CROPS[-1][1], scale)), "首发区域近图", "原图范围 X 310–920、Y 760–1290", args.output / "首发区域近图.png", scale)
    folder = args.output / "九张标注分图" if scale > 1 else args.output
    folder.mkdir(exist_ok=True)
    for name, box in crops:
        x0, y0, x1, y1 = box
        panel(marked.crop(scaled_box(box, scale)), name[3:], f"原图范围 X {x0}–{x1}、Y {y0}–{y1} · 原图每像素 10 米", folder / f"{name}.png", scale)


if __name__ == "__main__":
    main()
