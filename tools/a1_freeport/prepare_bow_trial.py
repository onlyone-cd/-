"""为芦石猎场合并隔离的男女原弓和单手剑动作。"""

import argparse
import json
from contextlib import chdir
from pathlib import Path
from shutil import copyfile
import sys
from xml.etree import ElementTree


def prepare_source_skill_motions(project, sex, base):
    code = {"male": "hm", "female": "hf"}[sex]
    source = project.parent / "sword_source_audit" / "Player" / code / "ani" / f"{code}_1hs_active1.elu.ani"
    if not source.is_file():
        return
    parser = project.parent / "elu_parser"
    sys.path[:0] = [str(parser / "EluLibrary"), str(Path(__file__).resolve().parents[1] / "a2_character")]
    from export_ani_probe import export_clip

    (parser / "logs").mkdir(exist_ok=True)
    bone_ids = {bone["name"]: index for index, bone in enumerate(base["bones"])}
    with chdir(parser):
        clip = export_clip(source, bone_ids)
    config = json.loads((project / "b2_combat_config.json").read_text(encoding="utf-8-sig"))
    durations = {rank["duration_by_weapon"]["1hs"] for rank in config["massive_strike"]["ranks"]}
    if durations != {clip["duration"]} or not all(str(bone_ids[name]) in clip["bones"]
                                                   for name in ("Bip01", "Bip01 Pelvis", "Bip01 R Hand")):
        raise ValueError(f"{sex} 原重击动作骨骼或 Act 时长与权威配置不符")
    base["clips"]["massive_strike"] = clip
    motions = {rank["motion"] for ranks in config.get("defender_combo_ranks", {}).values()
               for rank in ranks.values() if "1hs" in rank["duration_by_weapon"]}
    with chdir(parser):
        for motion in sorted(motions):
            path = source.with_name(f"{code}_1hs_{motion}.elu.ani")
            if path.is_file():
                base["clips"]["defender_" + motion] = export_clip(path, bone_ids)
        if config.get("source_spell_ranks"):
            for weapon, form in (("W_0001", "1hs"), ("W_0006", "sta")):
                for phase in ("cast", "fire", "fire3_fast"):
                    clip_name = phase.removesuffix("_fast")
                    path = source.with_name(f"{code}_{form}_spell_area_{clip_name}.elu.ani")
                    if path.is_file():
                        base["clips"][f"{weapon}_spell_{phase}"] = export_clip(path, bone_ids)


def prepare_guard(project, sex, base):
    code = {"male": "hm", "female": "hf"}[sex]
    stage = project.parent / "sword_source_audit"
    names = {f"{label}_{phase}": stage / "Player" / code / "ani" / f"{code}_1hs_{source}_{phase}.elu.ani"
             for label, source in (("weapon_guard", "guard"), ("shield_guard", "guards"))
             for phase in ("idle", "end", "block", "run_f")}
    if not all(path.is_file() for path in names.values()):
        return
    parser = project.parent / "elu_parser"
    sys.path[:0] = [str(parser / "EluLibrary"), str(Path(__file__).resolve().parents[1] / "a2_character")]
    from export_ani_probe import export_clip, mesh_parts, read_mesh
    from prepare_hunt_materials import bind_parts
    from PIL import Image

    (parser / "logs").mkdir(exist_ok=True)
    bone_ids = {bone["name"]: index for index, bone in enumerate(base["bones"])}
    mesh = stage / "weapons/shield_train.elu"
    with chdir(parser):
        clips = {name: export_clip(path, bone_ids) for name, path in names.items()}
        parts = mesh_parts(read_mesh(mesh), allowed={"shield"})
        texture = "hunt_textures/guard_shield.png"
        bind_parts(parts, mesh, [{"texture": "res://" + texture, "cutout": 0.0}])
    required = {str(bone_ids[name]) for name in ("Bip01 L Hand", "Bip01 R Hand")}
    if not all(required <= clip["bones"].keys() and clip["duration"] > 0 for clip in clips.values()):
        raise ValueError(f"{sex} 原格挡缺少手部骨骼或有效时长")
    if len(parts) != 1:
        raise ValueError("原补给盾缺少 shield 节点")
    (project / texture).parent.mkdir(exist_ok=True)
    with Image.open(stage / "Weapon/shield_train_pc.tga.dds") as image:
        image.save(project / texture)
    base["clips"].update(clips)
    base["training_shield"] = {"parts": parts, "mount": bone_ids["dummy_shield"]}


def prepare_extra_weapons(project, sex, base):
    code = {"male": "hm", "female": "hf"}[sex]
    stage = project.parent / "sword_source_audit"
    config = json.loads((project / "c1_reward_config.json").read_text(encoding="utf-8-sig"))
    definitions = config["growth"].get("extra_weapons", {})
    if not definitions or not stage.is_dir():
        return
    parser = project.parent / "elu_parser"
    sys.path[:0] = [str(parser / "EluLibrary"), str(Path(__file__).resolve().parents[1] / "a2_character")]
    from export_ani_probe import KEY_TICKS_PER_SECOND, export_clip, mesh_parts, read_mesh
    from prepare_hunt_materials import bind_parts
    from PIL import Image
    combat = json.loads((project / "b2_combat_config.json").read_text(encoding="utf-8-sig"))

    (parser / "logs").mkdir(exist_ok=True)
    (project / "hunt_textures").mkdir(exist_ok=True)
    bone_ids = {bone["name"]: index for index, bone in enumerate(base["bones"])}
    source = project.parent / "a0_probe" / "maintenance_xml" / "Data"
    event_path = source / "Model.003" / "Player" / code / f"{code}.elu.animationevent.xml"
    sounds_path = source / "Sound.mrf" / "sound.xml"
    events = ElementTree.parse(event_path) if event_path.is_file() else None
    sounds = ElementTree.parse(sounds_path) if sounds_path.is_file() else None
    weapons = {}
    with chdir(parser):
        for weapon, profile in definitions.items():
            form = profile["source_form"]
            mesh = stage / "weapons" / f"{profile['mesh']}.elu"
            folder = stage / "Player" / code / "ani"
            motions = {clip: folder / f"{code}_{form}_{clip}.elu.ani" for clip in ("atk1", "atk1_r")}
            if not mesh.is_file() or not all(path.is_file() for path in motions.values()):
                continue
            xml = ElementTree.parse(mesh.with_suffix(".elu.xml"))
            diffuse = xml.findtext(".//DIFFUSEMAP")
            texture = f"hunt_textures/weapon_{form}.png"
            with Image.open(stage / "Weapon" / diffuse) as image:
                image.save(project / texture)
            parts = mesh_parts(read_mesh(mesh))
            bind_parts(parts, mesh, [{"texture": "res://" + texture, "cutout": 0.0}])
            weapons[weapon] = [{"part": part, "mount": bone_ids["dummy_dwp_l" if part["name"] == "dwp_l"
                                                                else profile["mount"]]} for part in parts]
            for clip, path in motions.items():
                base["clips"][f"{weapon}_{clip}"] = export_clip(path, bone_ids)
            skill_motions = {rank["motion"] for ranks in combat.get("defender_combo_ranks", {}).values()
                             for rank in ranks.values() if form in rank["duration_by_weapon"]}
            for motion in sorted(skill_motions):
                skill_path = folder / f"{code}_{form}_{motion}.elu.ani"
                if skill_path.is_file():
                    base["clips"][f"{weapon}_{motion}"] = export_clip(skill_path, bone_ids)
            if events is not None and sounds is not None:
                swing = next((event for event in events.findall(f"./Animation[@name='{form}_atk1']/EVENT")
                              if event.get("name") == "sh_custom" and event.get("param1", "").startswith("swing")), None)
                if swing is not None:
                    sound = sounds.find(f"./SOUND[@name='{form}_{swing.get('param1')}']")
                    if sound is not None:
                        wav = stage / sound.attrib["filename"].removeprefix("Data/Sound/")
                        if wav.is_file():
                            (project / "hunt_audio").mkdir(exist_ok=True)
                            audio = f"hunt_audio/weapon_{form}_swing.wav"
                            copyfile(wav, project / audio)
                            base["clips"][f"{weapon}_atk1"]["swing"] = {
                                "path": "res://" + audio,
                                "seconds": int(swing.attrib["frame"]) / KEY_TICKS_PER_SECOND,
                                "volume": float(sound.attrib["volume"]),
                            }
    base["extra_weapons"] = weapons


def prepare_strike_feedback(project):
    stage = project.parent / "sword_source_audit"
    source_sound = stage / "Effect" / "ss" / "ss_slash_cri_2.wav"
    if source_sound.is_file():
        sound_folder = project / "hunt_audio"
        sound_folder.mkdir(exist_ok=True)
        copyfile(source_sound, sound_folder / "massive_strike_hit.wav")
    source_atlas = stage / "SFX" / "ef_core01.dds"
    source_scene = (project.parent / "a0_probe" / "maintenance_xml" / "Data" / "SFX.mrf"
                    / "ef_talent_hit_mstrike.effect.scene.xml")
    if not source_atlas.is_file() or not source_scene.is_file():
        return
    from PIL import Image

    emitter = ElementTree.parse(source_scene).find(".//REMITTER/PROPERTY[@name='ef_hit_ghostrider_atk201']")
    texture = emitter.find("TEXTURE")
    if texture.get("name") != source_atlas.name:
        raise ValueError("重击闪光的原图集绑定有变")
    uv = [float(axis) for axis in texture.findtext("TEXUV/vec4").split()]
    with Image.open(source_atlas) as image:
        bounds = tuple(round(axis * size) for axis, size in zip(uv, image.size * 2, strict=True))
        (project / "hunt_textures").mkdir(exist_ok=True)
        image.crop(bounds).save(project / "hunt_textures" / "massive_strike_impact.png")


def prepare_basic_hit_feedback(project):
    source = project.parent / "a0_probe" / "maintenance_xml" / "Data"
    stage = project.parent / "sword_source_audit"
    system = source / "system.mrf"
    required = (system / "talent_Effect_info.xml", system / "effect.xml", system / "npc.xml",
                source / "Sound.mrf" / "sound.xml")
    if not all(path.is_file() for path in required):
        return
    talents, effects, npcs, sounds = (ElementTree.parse(path) for path in required)
    from PIL import Image

    # 参考客户端 XEffectInvoker 对训练武器和 NPC ArmorType 的拼接规则。
    weapon_audio = {"102001": "blunt", "103001": "slice", "104001": "slash2",
                    "105001": "blunt2", "107001": "blunt3", "109001": ""}
    config = json.loads((project / "b2_combat_config.json").read_text(encoding="utf-8"))
    defender_actions = {rank["source_action_id"] for ranks in config.get("defender_combo_ranks", {}).values()
                        for rank in ranks.values()}
    target_ids = {"normal": "118007", "elite": "111034", "spider03": "107003"}
    flesh_roles = [role for role, source_id in target_ids.items()
                   if npcs.find(f"./NPC[@id='{source_id}']").get("ArmorType") == "bug"]
    feedback = {}
    atlas = stage / "SFX" / "ef_dmg.dds"
    (project / "hunt_audio").mkdir(exist_ok=True)
    (project / "hunt_textures").mkdir(exist_ok=True)
    def audio_asset(key):
        sound = sounds.find(f"./SOUND[@name='{key}']")
        if sound is None:
            return None
        wav = stage / Path(*sound.attrib["filename"].split("/")[2:])
        if not wav.is_file():
            return None
        path = f"hunt_audio/{key}.wav"
        copyfile(wav, project / path)
        return {"path": "res://" + path, "volume": float(sound.get("volume", "1.0"))}

    profiles = {}
    for action in sorted(weapon_audio.keys() | defender_actions):
        row = talents.find(f"./EffectData[@id='{action}']")
        visited = set()
        while row is not None and row.get("reference_id"):
            reference = row.attrib["reference_id"]
            if reference in visited:
                raise ValueError(f"命中特效引用成环：{action}")
            visited.add(reference)
            row = talents.find(f"./EffectData[@id='{reference}']")
        if row is None:
            continue
        root = row.attrib["id"]
        if root in profiles:
            feedback[action] = profiles[root]
            continue
        profile = {"audio_by_role": {}, "audio_by_weapon": {}, "sounds": []}
        for event in row.findall("AttackEffect"):
            name = event.attrib["EffectName"]
            if name in {"ss1", "t_ss1", "t_ss2"}:
                if action in defender_actions:
                    for weapon, category in (("W_0001", "slash"), ("W_0003", "blunt")):
                        audio = audio_asset(f"{name}_{category}_flesh")
                        if audio:
                            profile["audio_by_weapon"][weapon] = dict.fromkeys(flesh_roles, audio)
                elif category := weapon_audio.get(action):
                    audio = audio_asset(f"{name}_{category}_flesh")
                    if audio:
                        profile["audio_by_role"] = dict.fromkeys(flesh_roles, audio)
            for sound in effects.findall(f"./Effect[@Name='{name}']/Sound"):
                if sound_key := sound.get("FileName"):
                    if audio := audio_asset(sound_key):
                        profile["sounds"].append(audio)
            effect = effects.find(f"./Effect[@Name='{name}']/Model")
            if effect is None or not atlas.is_file():
                continue
            scene = source / "SFX.mrf" / (effect.attrib["FileName"] + ".effect.scene.xml")
            if not scene.is_file():
                continue
            for emitter in ElementTree.parse(scene).findall(".//REMITTER/PROPERTY"):
                texture = emitter.find("TEXTURE[@name='ef_dmg.dds']")
                if texture is None or (texture.find("BLENDMODE_ADD") is None
                                       and (texture.findtext("SRCBLEND"), texture.findtext("DSTBLEND")) != ("SRCALPHA", "ONE")):
                    continue
                path = f"hunt_textures/basic_hit_{root}.png"
                uv = [float(axis) for axis in texture.findtext("TEXUV/vec4").split()]
                with Image.open(atlas) as image:
                    bounds = tuple(round(axis * size) for axis, size in zip(uv, image.size * 2, strict=True))
                    image.crop(bounds).save(project / path)
                profile["flash"] = {"path": "res://" + path, "emitter": emitter.attrib["name"],
                                    "seconds": float(emitter.findtext("ATTRIBUTE/LIFE/float")),
                                    "start_seconds": float(emitter.attrib["starttime"])}
                break
        feedback[action] = profile
        profiles[root] = profile
    (project / "basic_hit_feedback.json").write_text(json.dumps(feedback), encoding="utf-8")


def prepare(project, selected_sex=None):
    project = project.resolve()
    prepare_strike_feedback(project)
    prepare_basic_hit_feedback(project)
    for sex, base_name in (("male", "rig_probe.json"), ("female", "rig_female.json")):
        if selected_sex is not None and selected_sex != sex:
            continue
        source = project.parent / "a2_character" / f"bow_{sex}"
        base = json.loads((project / base_name).read_text(encoding="utf-8-sig"))
        bow = json.loads((source / "rig_probe.json").read_text(encoding="utf-8-sig"))
        if base["bones"] != bow["bones"] or base["units"] != bow["units"]:
            raise ValueError(f"{sex} 原弓动作骨骼与主试玩不一致")
        timing = json.loads((source / "bow_timing.json").read_text(encoding="utf-8-sig"))
        base["clips"].update({clip: bow["clips"][clip] for clip in ("bow_cast", "bow_idle", "bow_fire")})
        base["trial_bow"] = {"parts": base.pop("textured_bow", bow["sword"]),
                             "mount": bow["mount"], "speed": timing["speed"]}
        prepare_source_skill_motions(project, sex, base)
        prepare_guard(project, sex, base)
        prepare_extra_weapons(project, sex, base)
        path = project / f"rig_bow_trial_{sex}.json"
        path.write_text(json.dumps(base, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        (project / f"extra_weapons_{sex}.json").write_text(json.dumps(list(base.get("extra_weapons", {}))), encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project", type=Path)
    prepare(parser.parse_args().project)
