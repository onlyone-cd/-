"""从手绘世界道路生成烬石首段的内容与植被分布图。"""

import argparse
from pathlib import Path

from PIL import Image, ImageDraw

from compare_user_world_roads import registered_crop
from draw_world_plan import font


ORIGIN = (568, 982)
CROP = (560, 975, 626, 1040)
SCALE = 10
NORTH_ROAD = [(560, 1002), (568, 998), (576, 997), (583, 995), (589, 997),
              (598, 998), (608, 997), (618, 997), (626, 996)]
SOUTH_ROAD = [(560, 1019), (565, 1016), (568, 1017), (575, 1021), (584, 1023),
              (590, 1020), (599, 1022), (606, 1018), (613, 1017), (618, 1020), (626, 1024)]
STREET = [(589, 997), (589, 1002), (585, 1007), (593, 1011), (601, 1009)]
MINE_ROAD = [(589, 1002), (584, 1002), (578, 1005)]
TOWER_ROAD = [(601, 1009), (604, 1006), (608, 1002)]
WORLD_ROADS = [NORTH_ROAD, SOUTH_ROAD]
LOCAL_ROADS = [STREET, MINE_ROAD, TOWER_ROAD]
MONSTERS = [
    ("甲", "普通甲虫", [(572, 1011), (576, 1008), (581, 1009), (582, 1013), (577, 1016), (572, 1015)], (577, 1012)),
    ("犬", "普通裂谷猎犬", [(584, 1016), (589, 1013), (595, 1014), (597, 1018), (593, 1018), (586, 1019)], (590, 1016)),
    ("精", "甲壳精英候选", [(602, 1012), (609, 1008), (614, 1009), (615, 1013), (610, 1014), (604, 1015)], (610, 1011)),
]
NPCS = [
    ("1", "向导", (591, 1001)),
    ("2", "锻造工匠", (584, 1006)),
    ("3", "加工 NPC", (586.5, 1008.7)),
]
PLANTS = [
    ("杉", "北侧坡脚及南部林缘 · 花旗松", "#81c89d", [
        [(568, 982), (618, 982), (618, 990), (601, 992), (586, 990), (568, 992)],
        [(574, 1026), (583, 1022), (599, 1026), (610, 1023), (618, 1027), (618, 1032), (574, 1032)],
    ], (575, 986)),
    ("榆", "街外与矿道外缘 · 稀疏榆树", "#b5d78c", [
        [(569, 1000), (578, 999), (583, 1003), (579, 1008), (570, 1010)],
        [(593, 999), (601, 999), (605, 1003), (599, 1007), (593, 1005)],
    ], (573, 1004)),
    ("灌", "岩脚及裂谷外围 · 低灌木", "#d7aa6c", [
        [(604, 1009), (609, 1006), (618, 1008), (618, 1016), (613, 1013)],
        [(597, 1022), (602, 1019), (606, 1022), (602, 1026), (595, 1025)],
    ], (613, 1009)),
    ("草", "谷底和空地 · 短草、稀疏高草花簇", "#c8db81", [
        [(581, 1011), (596, 1008), (603, 1011), (598, 1022), (585, 1022), (578, 1018)],
        [(602, 1013), (610, 1012), (617, 1016), (614, 1023), (604, 1023)],
    ], (593, 1018)),
]


def pixel(point):
    return tuple((value - edge) * SCALE for value, edge in zip(point, CROP[:2]))


def mark(draw, point, label, color):
    x, y = pixel(point)
    draw.ellipse((x - 11, y - 11, x + 11, y + 11), fill="#202b2e", outline=color, width=2)
    draw.text((x, y - 1), label, anchor="mm", fill="#fff7e4", font=font(14))


def draw_roads(draw, vegetation=False):
    draw.rectangle((*pixel(ORIGIN), *pixel((618, 1032))), outline="#f5ecd5", width=2)
    for roads, color in [(WORLD_ROADS, "#ffdc91"), (LOCAL_ROADS, "#89e4ef")]:
        for road in roads:
            points = list(map(pixel, road))
            draw.line(points, fill="#253738", width=7, joint="curve")
            draw.line(points, fill=color, width=3, joint="curve")
    if not vegetation:
        for text, point, offset in [("主路接入口", STREET[0], (-18, -32)),
                                    ("旧矿道", MINE_ROAD[-1], (-54, -22)),
                                    ("哨塔方向", TOWER_ROAD[-1], (8, -23))]:
            x, y = pixel(point)
            draw.text((x + offset[0], y + offset[1]), text, font=font(16), fill="#fff6e5",
                      stroke_width=2, stroke_fill="#253738")


def create_plan(source):
    base = registered_crop(source, CROP, SCALE).convert("RGBA")
    gameplay_overlay = Image.new("RGBA", base.size)
    draw = ImageDraw.Draw(gameplay_overlay)
    for _, _, polygon, _ in MONSTERS:
        draw.polygon(list(map(pixel, polygon)), fill="#c8634f65", outline="#f7a58d", width=2)
    gameplay = Image.alpha_composite(base, gameplay_overlay)
    draw = ImageDraw.Draw(gameplay)
    draw_roads(draw)
    for token, _, _, center in MONSTERS:
        mark(draw, center, token, "#f7a58d")
    for token, _, point in NPCS:
        mark(draw, point, token, "#91eff0")

    plant_overlay = Image.new("RGBA", base.size)
    draw = ImageDraw.Draw(plant_overlay)
    for _, _, color, polygons, _ in PLANTS:
        for polygon in polygons:
            draw.polygon(list(map(pixel, polygon)), fill=color + "65", outline=color, width=2)
    # 道路及交互点留空，实地宽度与地表碰撞随灰盒校核。
    for road in WORLD_ROADS + LOCAL_ROADS:
        draw.line(list(map(pixel, road)), fill=(0, 0, 0, 0), width=14, joint="curve")
    for _, _, point in NPCS:
        x, y = pixel(point)
        draw.ellipse((x - 12, y - 12, x + 12, y + 12), fill=(0, 0, 0, 0))
    plants = Image.alpha_composite(base, plant_overlay)
    draw = ImageDraw.Draw(plants)
    draw_roads(draw, vegetation=True)
    for token, _, color, _, point in PLANTS:
        mark(draw, point, token, color)

    image = Image.new("RGB", (1380, 881), "#19242a")
    draw = ImageDraw.Draw(image)
    draw.text((20, 14), "烬石边城 · 首段分布草案", font=font(30), fill="#fff4dc")
    draw.text((20, 62), "怪物、NPC 与道路", font=font(20), fill="#e4eeeb")
    draw.text((700, 62), "植被种类与分布", font=font(20), fill="#e4eeeb")
    image.paste(gameplay.convert("RGB"), (20, 96))
    image.paste(plants.convert("RGB"), (700, 96))
    draw.text((20, 761), "甲 普通甲虫    犬 普通裂谷猎犬    精 甲壳精英候选", font=font(17), fill="#f7a58d")
    draw.text((20, 791), "1 向导    2 锻造工匠    3 加工 NPC", font=font(17), fill="#91eff0")
    draw.text((20, 821), "金线 世界主路    青线 区内道路    白框 500×500 米", font=font(17), fill="#fff4dc")
    draw.line((20, 855, 120, 855), fill="#f5ecd5", width=3)
    draw.text((130, 845), "100 米 · 上为北", font=font(16), fill="#fff4dc")
    for index, (token, label, color, _, _) in enumerate(PLANTS):
        draw.text((700, 760 + index * 27), f"{token}  {label}", font=font(16), fill=color)
    return image


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("road_image", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    with Image.open(args.road_image) as source:
        if source.size != (2427, 1727):
            parser.error("道路原图尺寸有变，需重新配准")
        image = create_plan(source)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    image.save(args.output, quality=93)


if __name__ == "__main__":
    main()
