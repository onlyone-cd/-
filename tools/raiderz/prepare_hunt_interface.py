"""生成本机 Godot 试玩使用的奇兵界面图集和源地图定位配置。"""

import argparse
import json
import math
import shutil
import subprocess
from pathlib import Path
from xml.etree import ElementTree

from PIL import Image


def run(client, server, conversion):
    probe = conversion / "a0_probe"
    stage = conversion / "hunt_interface"
    target = conversion / "a1_map" / "hunt_interface"
    stage.mkdir(exist_ok=True)
    target.mkdir(exist_ok=True)
    icons = {
        "I_00073000": "icon/ex_1hs_0013.png",
        "I_00050011": "icon/item_stone11.png",
        "I_00058170": "icon/B_40005.png",
        "I_00050850": "icon/item_claw04.png",
        "I_62134900": "icon/ex_plate_glove_002.png",
    }
    interface_images = {
        "inventory_icon": "game/resource/icon_inventory.tga",
        "craft_icon": "game/resource/icon_crafting.tga",
        "craft_paper": "game/resource/img_scrollpaper.tga",
    }
    entries = {
        "game/game_palette.xml", "game/game_template.xml", "game/game_minimap.xml",
        "game/game_map.xml", "game/resource/img_paletteslot.tga", "game/resource/img_talentslot.tga",
        "game/game_dialog_npc.xml", "game/game_journal.xml", "game/game_quest.xml",
        "game/resource/img_dialogbox.tga", "common/def_frame.tga", "common/img_contentbkgrnd.tga",
        "game/resource/img_palettesidedeco.tga", "game/resource/icon_weapon_sword.tga",
        "game/resource/img_fieldmap.tga",
        "icon/item_arrowhead01.png", "minimap/map00003.jpg", "minimap/map00107.jpg",
        "common/com_template.xml", "game/game_inventory.xml", "game/game_crafting.xml",
        *icons.values(), *interface_images.values(),
    }
    missing = sorted(entry for entry in entries if not (stage / entry).is_file())
    if missing:
        helper = Path(__file__).with_name("ExtractRaiderz.java").resolve()
        subprocess.run(["java", "--enable-native-access=ALL-UNNAMED", f"-Djava.library.path={probe}",
                        "-cp", f"{probe / 'RZPacker.jar'};{probe / 'snappy-java-1.1.10.7.jar'}",
                        str(helper), str(client), str(stage), *missing], cwd=client, check=True)
    source = ElementTree.parse(stage / "game/game_palette.xml")
    bar = source.find(".//Panel[@name='pnlPaletteSlots']")
    slots = []
    for node in bar.findall(".//PaletteSlot"):
        layout = node.find("Layout")
        slots.append([int(node.findtext("SlotIndex")), int(layout.find("Location").get("x")),
                      int(layout.find("Size").get("w"))])
    if [slot[0] for slot in slots] != list(range(10)):
        raise ValueError("奇兵原快捷栏主槽位顺序异常")
    template = ElementTree.parse(stage / "game/game_template.xml")
    common = ElementTree.parse(stage / "common/com_template.xml")
    panels = {}
    for key, xml, frame_name, looks, texture in (
        ("dialog", "game_dialog_npc", "frmDialogNpc", template, "game/resource/img_dialogbox.tga"),
        ("journal", "game_journal", "frmJournal", template, "common/def_frame.tga"),
        ("inventory", "game_inventory", "frmInventory", common, "common/def_frame.tga"),
        ("craft", "game_crafting", "frmCrafting", template, "common/def_frame.tga"),
    ):
        frame = ElementTree.parse(stage / f"game/{xml}.xml").find(f".//Frame[@name='{frame_name}']")
        size = frame.find("Layout/Size")
        look_name = frame.findtext("Look")
        regions = looks.findall(f".//FrameLook[@name='{look_name}']/Parts[@part='border']/States[@state='normal']/Assign")
        rects = {int(r.get("type")): [int(r.get(k)) for k in ("x", "y", "w", "h")] for r in regions}
        left, top = rects[1][:2]
        right, bottom = (rects[8][i] + rects[8][i + 2] for i in range(2))
        with Image.open(stage / texture) as atlas:
            atlas.crop((left, top, right, bottom)).save(target / f"{key}_frame.png")
        panels[key] = {"size": [int(size.get(k)) for k in ("w", "h")],
                       "margin": [rects[1][2], rects[1][3], rects[8][2], rects[8][3]]}
    quest = ElementTree.parse(stage / "game/game_quest.xml").find(".//CategoryCtrl[@name='ctvQuestList']/Layout/Size")
    panels["journal"]["list_width"] = int(quest.get("w"))
    craft = ElementTree.parse(stage / "game/game_crafting.xml")
    paper = next(picture for picture in craft.findall(".//Picture") if picture.findtext("Image") == "bmpScrollPaper")
    panels["craft"]["details_width"] = int(paper.find("Layout/Size").get("w"))
    for key, entry in (interface_images | icons).items():
        with Image.open(stage / entry) as texture:
            texture.convert("RGBA").save(target / f"{key}.png")
    with Image.open(stage / "common/img_contentbkgrnd.tga") as texture:
        texture.save(target / "quest_content.png")
    look = template.find(".//PaletteSlotLook[@name='lookDefPaletteSlot']")
    with Image.open(stage / "game/resource/img_paletteslot.tga") as atlas:
        for state in ("normal", "focus", "disable"):
            region = look.find(f".//States[@state='{state}']/Assign")
            left, top, width, height = (int(region.get(key)) for key in ("x", "y", "w", "h"))
            atlas.crop((left, top, left + width, top + height)).save(target / f"slot_{state}.png")
    map_look = template.find(".//MiniMapLook[@name='lookDefMiniMap']")
    talent_look = template.find(".//TalentSlotLook[@name='lookDefTalentSlot']")
    with Image.open(stage / "game/resource/img_talentslot.tga") as atlas:
        for state in ("normal", "focus", "down", "disable"):
            region = talent_look.find(f"./Parts[@part='border']/States[@state='{state}']/Assign")
            x, y, width, height = (int(region.get(key)) for key in ("x", "y", "w", "h"))
            atlas.crop((x, y, x + width, y + height)).convert("RGBA").save(target / f"talent_slot_{state}.png")
    with Image.open(stage / "game/resource/img_fieldmap.tga") as atlas:
        for part in ("border", "player"):
            region = map_look.find(f".//Parts[@part='{part}']/States[@state='normal']/Assign")
            left, top, width, height = (int(region.get(key)) for key in ("x", "y", "w", "h"))
            atlas.crop((left, top, left + width, top + height)).save(target / f"minimap_{part}.png")
    for entry, filename in (("game/resource/img_palettesidedeco.tga", "wings.png"),
                            ("game/resource/icon_weapon_sword.tga", "sword.png"),
                            ("icon/item_arrowhead01.png", "bow.png")):
        with Image.open(stage / entry) as image:
            image.save(target / filename)
    for entry, filename in (("minimap/map00003.jpg", "freeport.jpg"), ("minimap/map00107.jpg", "teress.jpg")):
        shutil.copyfile(stage / entry, target / filename)

    def read_field(number):
        path = server / "field" / f"{number}.field.xml"
        return ElementTree.fromstring(path.read_bytes().decode("utf-8-sig", errors="replace"))

    maps = {}
    for name, field in (("freeport", read_field(3)), ("teress", read_field(107))):
        info = field.find(".//FIELDINFO")
        maps[name] = [float(info.get(key)) for key in ("min_x", "min_y", "max_x", "max_y")]
    marker_id = read_field(3).find(".//WARP[@warp_type='field'][@field='107']").get("marker")
    entry = read_field(107).find(f".//MARKER[@id='{marker_id}']")
    x, y, dx, dy = (float(entry.get(key)) for key in ("x", "y", "dir_x", "dir_y"))
    length = math.hypot(dx, dy)
    probe_config = json.loads((Path(__file__).parents[1] / "a1_freeport" / "probe_config.json").read_text(encoding="utf-8-sig"))
    data = {"slots": slots, "maps": maps, "panels": panels, "origin": probe_config["origin_source"][:2],
            "units": probe_config["source_units_per_meter"], "entry": [x, y, dx / length, dy / length]}
    (target / "layout.json").write_text(json.dumps(data), encoding="utf-8")
    print("RAIDERZ INTERFACE PASS slots=10 maps=2")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("client", "server", "conversion"):
        parser.add_argument(name, type=lambda value: Path(value).resolve(strict=True))
    parser.add_argument("--catalog", type=lambda value: Path(value).resolve(strict=True))
    args = parser.parse_args()
    run(args.client, args.server, args.conversion)
    if args.catalog is not None:
        from prepare_skill_catalog_ui import run as prepare_catalog
        prepare_catalog(args.client, args.conversion, args.catalog)
