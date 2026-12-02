"""绘制烬石首段建筑占地、门向和点缀位置。"""

import argparse
from pathlib import Path

from PIL import Image, ImageDraw

from compare_user_world_roads import registered_crop
from draw_ember_first_area_plan import LOCAL_ROADS, MONSTERS, NPCS, ORIGIN, WORLD_ROADS
from draw_world_plan import font


# 相对白框西北角的 X／Z 米数。建筑包络供二维碰撞和通行复核。
BUILDINGS = [
    ("1", "城门与门卫", [(194, 166, 203, 175), (217, 166, 226, 175)], (210, 166), (210, 155)),
    ("2", "锻造工坊", [(124, 227, 147, 250)], (147, 240), (160, 240)),
    ("3", "材料仓", [(96, 245, 118, 254)], (110, 245), (110, 239)),
    ("4", "加工棚", [(172, 275, 190, 289)], (184, 275), (185, 267)),
    ("5", "补给铺", [(243, 198, 270, 220)], (243, 207), (231, 207)),
    ("6", "旅店候选", [(274, 202, 303, 227)], (281, 202), (281, 193)),
    ("7", "矿道口", [(80, 227, 91, 239)], (91, 231), (100, 230)),
    ("8", "哨塔", [(407, 177, 423, 192)], (410, 192), (400, 200)),
]
PROPS = [
    ("A", "告示板和门灯", (237, 181)),
    ("B", "水槽和炭堆", (135, 257)),
    ("C", "矿料堆和短木栏", (99, 242)),
    ("D", "猎场路标", (314, 280)),
    ("E", "补给铺外货箱", (249, 226)),
]
PLAZA = (220, 174, 241, 195)
BOX = (573, 995, 618, 1017)
SCALE = 23


def world_point(point):
    return ORIGIN[0] + point[0] / 10, ORIGIN[1] + point[1] / 10


def pixel(point):
    return tuple((value - edge) * SCALE for value, edge in zip(point, BOX[:2]))


def local_pixel(point):
    return pixel(world_point(point))


def badge(draw, point, label, color):
    x, y = point
    draw.ellipse((x - 10, y - 10, x + 10, y + 10), fill="#233236", outline=color, width=2)
    draw.text((x, y - 1), label, anchor="mm", font=font(14), fill="#fff5dc")


def draw_plan(source):
    base = registered_crop(source, BOX, SCALE).convert("RGBA")
    overlay = Image.new("RGBA", base.size)
    draw = ImageDraw.Draw(overlay)
    for _, _, polygon, _ in MONSTERS:
        draw.polygon([pixel(point) for point in polygon], fill="#db715360", outline="#fbac92", width=2)
    x0, z0, x1, z1 = PLAZA
    draw.rectangle((*local_pixel((x0, z0)), *local_pixel((x1, z1))), fill="#eebf6656", outline="#ead39f", width=2)
    base = Image.alpha_composite(base, overlay)
    draw = ImageDraw.Draw(base)
    for roads, color in [(WORLD_ROADS, "#ffda8a"), (LOCAL_ROADS, "#8ce8ef")]:
        for road in roads:
            points = [pixel(point) for point in road]
            draw.line(points, fill="#23383b", width=8, joint="curve")
            draw.line(points, fill=color, width=3, joint="curve")
    for token, _, bounds, door, approach in BUILDINGS:
        draw.line([local_pixel(door), local_pixel(approach)], fill="#edf2ce", width=3)
        for x0, z0, x1, z1 in bounds:
            draw.rectangle((*local_pixel((x0, z0)), *local_pixel((x1, z1))), fill="#f1c984", outline="#383127", width=2)
        x0, z0, x1, z1 = bounds[0]
        badge(draw, local_pixel(((x0 + x1) / 2, (z0 + z1) / 2)), token, "#f9d184")
    for token, _, point in NPCS:
        badge(draw, pixel(point), "N" + token, "#91eff0")
    for token, _, point in PROPS:
        badge(draw, local_pixel(point), token, "#ebd7f1")
    return base.convert("RGB")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("road_image", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    with Image.open(args.road_image) as source:
        if source.size != (2427, 1727):
            parser.error("道路原图尺寸有变，需重新配准")
        plan = draw_plan(source)

    result = Image.new("RGB", (1390, 666), "#19242a")
    draw = ImageDraw.Draw(result)
    draw.text((20, 14), "烬石边城 · 建筑与场景点缀", font=font(30), fill="#fff4dc")
    draw.text((20, 57), "城门至哨塔局部放大 · 上为北", font=font(17), fill="#dae6e2")
    result.paste(plan, (20, 86))
    for index, (token, name, *_rest) in enumerate(BUILDINGS):
        draw.text((1075, 89 + 26 * index), f"{token}  {name}", font=font(17), fill="#f9d184")
    for index, (token, name, _) in enumerate(PROPS):
        draw.text((1075, 313 + 25 * index), f"{token}  {name}", font=font(16), fill="#ebd7f1")
    for index, (token, name, _) in enumerate(NPCS):
        draw.text((1075, 454 + 24 * index), f"N{token}  {name}", font=font(16), fill="#91eff0")
    draw.text((1075, 540), "浅金块 建筑 · 浅金区 门内空地", font=font(15), fill="#dae6e2")
    draw.text((1075, 563), "白短线 门向 · 橙区 怪物活动", font=font(15), fill="#dae6e2")
    draw.line((20, 624, 135, 624), fill="#f5ecd5", width=3)
    draw.text((150, 613), "50 米    金线 手绘世界主路    青线 区内道路", font=font(17), fill="#fff4dc")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    result.save(args.output, quality=92)


if __name__ == "__main__":
    main()
