"""以用户道路原图为底，对照烬石旧试制走面的位置。"""

import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw

from draw_world_plan import SIZE, font


# 图面缩至原图尺寸后，以烬石周边共同地物拟合到高清九块坐标。
# 仅作局部施工对照，用户的道路 PNG 是主线路径来源。
SOURCE_FROM_WORLD = (
    0.99325600, -0.00118832, 8.32703141,
    0.00235846, 0.99872603, -1.81868236,
)
ORIGIN = (610, 980)


def registered_crop(source, box, scale):
    x, y, right, bottom = box
    a, b, c, d, e, f = SOURCE_FROM_WORLD
    sx, sy = source.width / SIZE[0], source.height / SIZE[1]
    transform = (a * sx / scale, b * sx / scale, (a * x + b * y + c) * sx,
                 d * sy / scale, e * sy / scale, (d * x + e * y + f) * sy)
    return source.transform(((right - x) * scale, (bottom - y) * scale), Image.Transform.AFFINE,
                            transform, Image.Resampling.BICUBIC)


def comparison_panel(source, box, scale, data):
    x, y, _, _ = box
    image = registered_crop(source, box, scale)
    draw = ImageDraw.Draw(image)

    def pixel(u, v):
        return (u - x) * scale, (v - y) * scale

    ox, oy = ORIGIN
    draw.rectangle((*pixel(ox, oy), *pixel(ox + 50, oy + 50)), outline="#fff6e4", width=2)
    for index, road in enumerate(data["roads"]):
        points = [pixel(ox + px / 10, oy + pz / 10) for px, pz, *_ in road]
        draw.line(points, fill="#223842", width=5 if index == 0 else 4)
        draw.line(points, fill="#83deeb" if index == 0 else "#bd9df7", width=2)
    return image


def draw_site_study(source, output):
    # 从用户路网选取山脚与林地之间的陆地区段，坐标均为原图像素。
    box = (535, 961, 660, 1041)
    scale = 8
    reference = registered_crop(source, box, scale)
    draw = ImageDraw.Draw(reference)

    def pixel(x, y):
        return (x - box[0]) * scale, (y - box[1]) * scale

    draw.rectangle((*pixel(568, 982), *pixel(618, 1032)), outline="#fff5d9", width=3)
    sites = [
        ((589, 997), "城门接入口", (12, -28)),
        ((585, 1007), "工坊", (-64, -11)),
        ((578, 1005), "旧矿道候选", (-85, 12)),
        ((601, 1009), "裂谷候选", (13, -10)),
        ((608, 1002), "哨塔候选", (12, -25)),
    ]
    routes = [
        [(589, 997), (589, 1002), (585, 1007), (593, 1011), (601, 1009), (608, 1002)],
        [(589, 1002), (584, 1002), (578, 1005)],
    ]
    for route in routes:
        draw.line([pixel(*point) for point in route], fill="#183742", width=7, joint="curve")
        draw.line([pixel(*point) for point in route], fill="#91e5ef", width=3, joint="curve")
    for point, label, offset in sites:
        x, y = pixel(*point)
        draw.ellipse((x - 6, y - 6, x + 6, y + 6), fill="#91e5ef", outline="#183742", width=2)
        draw.text((x + offset[0], y + offset[1]), label, font=font(18), fill="#fff5d9",
                  stroke_width=2, stroke_fill="#243740")
    result = Image.new("RGB", (1040, 772), "#19242a")
    caption = ImageDraw.Draw(result)
    caption.text((20, 14), "烬石边城 · 山脚主路候选", font=font(28), fill="#fff2d8")
    caption.text((20, 54), "500 × 500 米首段候选 · 上为北", font=font(18), fill="#d7e2df")
    result.paste(reference, (20, 85))
    caption.text((20, 737), "金线 用户绘制的世界主路    青线 候选区内道路    白框 首段选址",
                 font=font(18), fill="#d7e2df")
    output.parent.mkdir(parents=True, exist_ok=True)
    result.save(output, quality=91)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("road_image", type=Path)
    parser.add_argument("alignment", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--site-study", type=Path, help="另存烬石首段新选址候选图")
    args = parser.parse_args()
    scene = json.loads(args.alignment.read_text(encoding="utf-8"))
    assert scene["size"] == 500 and len(scene["roads"]) == 5
    with Image.open(args.road_image) as source:
        if source.size != (2427, 1727):
            parser.error("道路原图尺寸有变，需重新配准")
        region = comparison_panel(source, (445, 925, 900, 1225), 2, scene)
        detail = comparison_panel(source, (585, 956, 689, 1060), 4, scene)
        if args.site_study:
            draw_site_study(source, args.site_study)
    output = Image.new("RGB", (1386, 734), "#19242a")
    draw = ImageDraw.Draw(output)
    draw.text((20, 15), "烬石边城 · 用户主路与现有 3D 走面对照", font=font(29), fill="#fff2d8")
    draw.text((20, 60), "区域道路 · 上为北", font=font(18), fill="#dbebe9")
    draw.text((950, 60), "烬石首段 · 白框 500 × 500 米", font=font(18), fill="#dbebe9")
    output.paste(region, (20, 90))
    output.paste(detail, (950, 90))
    draw.text((950, 529), "金线　用户绘制的世界主路", font=font(19), fill="#ffe29d")
    draw.text((950, 566), "青线　现有烬石区内环线", font=font(19), fill="#83deeb")
    draw.text((950, 603), "紫线　3D 试制主路与接头", font=font(19), fill="#bd9df7")
    draw.text((950, 640), "局部配准用于核对接路位置", font=font(16), fill="#dbebe9")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    output.save(args.output, quality=91)


if __name__ == "__main__":
    main()
