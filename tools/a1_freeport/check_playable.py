"""用独立本机存档运行自由港试玩或自动验收。"""

import argparse
import json
import os
import secrets
import subprocess
import tempfile
from pathlib import Path

from check_b0_socket import wait_for_listener


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot", type=Path)
    parser.add_argument("project", type=Path)
    parser.add_argument("--visual", action="store_true")
    parser.add_argument("--solo", action="store_true", help="独立验收单角色教学")
    parser.add_argument("--female", action="store_true", help="本机单人使用女版模型及武器动作")
    parser.add_argument("--open", action="store_true", help="打开可手动操作的试玩窗口")
    parser.add_argument("--predict", action="store_true", help="协商单人本机移动预测")
    parser.add_argument("--growth", action="store_true", help="启用单手剑成长样板")
    parser.add_argument("--bow", action="store_true", help="启用第二把武器及建角入口")
    parser.add_argument("--bow-trial", action="store_true", help="单人芦石猎场原弓附带技专项")
    parser.add_argument("--trial", action="store_true", help="启用首次大境界突破")
    parser.add_argument("--books", action="store_true", help="启用阶书分解与合成")
    parser.add_argument("--field", action="store_true", help="启用原创芦石猎场")
    parser.add_argument("--hunt-demo", action="store_true", help="单人狩猎 Demo，精英材料由击杀发放")
    parser.add_argument("--source-monster-stats", action="store_true", help="试玩使用奇兵原怪物战斗数值")
    parser.add_argument("--early-guide", action="store_true", help="启用前 30 重独立狩猎和原配方指引")
    parser.add_argument("--flow-kits", action="store_true", help="发放三套流派试玩配装")
    parser.add_argument("--plains", action="store_true", help="启用泰雷斯平原入口扩区")
    parser.add_argument("--plains-quest-route", action="store_true", help="打开泰雷斯任务走面验收包")
    parser.add_argument("--plains-inland", action="store_true", help="选择泰雷斯独立内陆扩建包")
    parser.add_argument("--plains-source-quest", action="store_true", help="在统一试玩启用泰雷斯原任务本机预览")
    parser.add_argument("--plains-west", action="store_true", help="选择泰雷斯独立西侧扩建包")
    parser.add_argument("--monster-interest", action="store_true", help="普通怪受击后往返扇区，复验实例和生命")
    parser.add_argument("--frame-times", action="store_true", help="测芦石猎场自动图形路线的帧间隔")
    parser.add_argument("--render-timers", action="store_true", help="额外开启视口 CPU／GPU 计时")
    args = parser.parse_args()
    if (args.plains_inland or args.plains_west) and not args.plains_quest_route:
        parser.error("扩建需要泰雷斯任务走面入口")
    if args.plains_inland and args.plains_west:
        parser.error("一次仅能运行一套扩建包")
    if args.plains and not args.field:
        parser.error("泰雷斯平原入口需要启用芦石猎场")
    if args.monster_interest and not (args.solo and args.field and not args.open and not args.plains_quest_route and not args.bow_trial):
        parser.error("怪物扇区专项需要自动运行芦石猎场单人样板")
    layout_flags = ["--play-field"] if args.field else []
    if args.hunt_demo:
        if not (args.solo and args.field and args.bow) or args.bow_trial or args.plains_quest_route:
            parser.error("狩猎 Demo 需要单人芦石猎场剑弓教学")
        layout_flags.append("--play-hunt-demo")
    if args.source_monster_stats:
        if not args.hunt_demo:
            parser.error("怪物原数值入口需要单人狩猎 Demo")
        layout_flags.append("--play-source-monster-stats")
    if args.early_guide:
        if not (args.source_monster_stats and args.plains_source_quest and args.trial):
            parser.error("前 30 重指引需要泰雷斯原怪物和采集数据")
        layout_flags.append("--play-early-guide")
    if args.plains:
        layout_flags.append("--play-plains")
    if args.flow_kits:
        if not (args.hunt_demo and args.open):
            parser.error("流派试装需打开单人狩猎 Demo")
        from shutil import copyfile
        copyfile(Path(__file__).with_name("flow_kits.json"), args.project / "flow_kits.json")
        layout_flags.append("--play-flow-kits")
    if args.plains_source_quest:
        if not (args.hunt_demo and args.plains and args.open):
            parser.error("泰雷斯原任务预览需要打开本机统一试玩")
        for asset in ("plains_randy_rig.json", "b2_spider03_rig.scn", "pirate_sword_mesh.json", "copper_vein_mesh.json"):
            if not (args.project / asset).is_file():
                parser.error(f"缺少泰雷斯资源 {asset}，请先生成原任务模型")
        layout_flags.extend(["--play-plains-source-quest", "--play-plains-inland"])
    if args.plains_quest_route:
        if not (args.plains and args.solo):
            parser.error("任务走面入口需启用泰雷斯与单人试玩")
        layout_flags.append("--play-plains-quest-route")
        if args.plains_inland:
            layout_flags.append("--play-plains-inland")
        if args.plains_west:
            layout_flags.append("--play-plains-west")
    if args.bow_trial:
        if not (args.solo and args.field and args.bow):
            parser.error("原弓附带技专项需要单人芦石猎场和弓")
        layout_flags.append("--play-bow-trial")
    if args.render_timers and not args.frame_times:
        parser.error("视口计时需要启用帧时采样")
    if args.frame_times and not (args.field and args.visual and args.solo and not args.open):
        parser.error("帧时采样需要芦石猎场、单人图形自动验收")
    if args.field and not (args.books and args.predict):
        parser.error("芦石猎场需要阶书工坊和移动预测")
    if args.books and not args.trial:
        parser.error("阶书工坊需要启用试炼样板")
    if args.trial and not args.bow:
        parser.error("突破样板需要启用剑弓")
    if args.bow and not args.growth:
        parser.error("弓样板需要启用成长模式")
    if (args.predict or args.growth) and not args.solo:
        parser.error("移动预测和成长样板当前只做单人验收")
    if args.female:
        if not (args.solo and args.predict and args.growth and (args.visual or args.open)):
            parser.error("女基体需要单人图形预测成长试玩")
        if not (args.project / "rig_female.json").is_file():
            parser.error("找不到女基体试玩资源 rig_female.json")
    if args.hunt_demo or args.bow_trial:
        from prepare_bow_trial import prepare
        prepare(args.project, "female" if args.female else "male")
    base = [str(args.godot.resolve(strict=True)), "--path", str(args.project.resolve(strict=True)), "--max-fps", "120"]
    if args.plains_quest_route or args.plains_source_quest:
        bake_flags = [*layout_flags, "--play-plains-quest-route"] if args.plains_source_quest else layout_flags
        bake = subprocess.run(base + ["--headless", "--script", "res://bake_plains_quest_chunks.gd", "--", *bake_flags],
                              capture_output=True, timeout=45)
        output = bake.stdout.decode("utf-8", errors="replace") + bake.stderr.decode("utf-8", errors="replace")
        if bake.returncode or "PLAINS CHUNKS BAKE PASS" not in output or "ERROR:" in output:
            raise RuntimeError(output)
        print(output, end="")
    keys = [secrets.token_hex(24) for _ in range(2)]
    client_keys = keys[:1] if args.solo else keys
    with tempfile.TemporaryDirectory(prefix="yuanlie_play_", ignore_cleanup_errors=True) as temp:
        root = Path(temp)
        log = root / "server.log"
        command = base + ["--headless", "--", "--b2-network", "--b2-world", "--b2-normal", "--c1-tutorial",
                          "--c3-storage", "--playable"]
        if args.growth:
            command.append("--play-growth")
        if args.solo and args.predict and args.growth:
            command.append("--play-sword-first")
        if args.bow:
            command.append("--play-bow")
        if args.trial:
            command.append("--play-trial")
        if args.books:
            command.append("--play-books")
        if args.monster_interest:
            command.append("--play-monster-interest-check")
        command.extend(layout_flags)
        command += ["--b0-socket", "server", "0", str(root / "assets.json"), *keys]
        with log.open("wb") as server_output:
            server = subprocess.Popen(command, stdout=server_output, stderr=subprocess.STDOUT)
        clients = []
        try:
            port = wait_for_listener(server, log)
            for index, key in enumerate(client_keys):
                headless = [] if args.open or (index == 0 and args.visual) else ["--headless"]
                if args.open and not args.solo:
                    headless = ["--position", "10,45" if index == 0 else "680,45", "--resolution", "670x600"]
                with (root / f"client{index}.log").open("wb") as output:
                    flags = [] if args.open else ["--play-check"]
                    if args.solo and not args.open:
                        flags.append("--play-check-solo")
                    if args.predict:
                        flags.append("--play-predict")
                    if args.female:
                        flags.append("--play-female")
                    if args.bow:
                        flags.append("--play-bow")
                    if args.trial:
                        flags.append("--play-trial")
                    if args.books:
                        flags.append("--play-books")
                    flags.extend(layout_flags)
                    if args.bow_trial:
                        flags.append("--play-start-bow")
                    if args.monster_interest:
                        flags.append("--play-monster-interest-check")
                    if args.frame_times:
                        flags.append("--play-frame-times")
                    if args.render_timers:
                        flags.append("--play-render-timers")
                    if args.growth and not args.open:
                        flags.append("--play-check-growth")
                    clients.append(subprocess.Popen(base + headless + ["--", "--play-client", f"ws://127.0.0.1:{port}", *flags],
                                                    env=dict(os.environ, YUANLIE_PLAY_KEY=key), stdout=output, stderr=subprocess.STDOUT))
            if args.open:
                print("已打开自由港试玩。关闭试玩窗口后结束本次会话。", flush=True)
                for client in clients:
                    if client.wait():
                        raise RuntimeError(f"试玩客户端退出 {client.returncode}")
                return
            for index, client in enumerate(clients):
                # 试玩经验需要额外实际击杀，芦石全路线仍要走完往返和成果检查。
                timeout = 420 if args.plains_west or (args.field and args.trial) else (
                    300 if args.field else (220 if args.trial else (160 if args.solo else 120))
                )
                if client.wait(timeout=timeout):
                    raise RuntimeError(f"试玩客户端 {index} 退出 {client.returncode}")
            if args.bow_trial:
                result = (root / "client0.log").read_text(encoding="utf-8", errors="replace")
                if "PLAYABLE BOW 190540 PASS" not in result or "SCRIPT ERROR" in result:
                    raise RuntimeError(result)
                return
            if args.plains_quest_route:
                result = (root / "client0.log").read_text(encoding="utf-8", errors="replace")
                if ("PLAYABLE PLAINS QUEST ROUTE PASS" not in result or "PLAYABLE REGIONAL HUNT PASS" not in result
                        or "PLAYABLE REGIONAL RESPAWN PASS" not in result
                        or "PLAYABLE REGIONAL QUEST PASS" not in result
                        or "SCRIPT ERROR" in result):
                    raise RuntimeError(result)
                server.terminate()
                server.wait(timeout=5)
                restart_log = root / "server_restart.log"
                with restart_log.open("wb") as output:
                    server = subprocess.Popen(command, stdout=output, stderr=subprocess.STDOUT)
                port = wait_for_listener(server, restart_log)
                reload_result = subprocess.run(
                    base + ["--headless", "--", "--play-client", f"ws://127.0.0.1:{port}",
                            "--play-regional-reload-check", *layout_flags],
                    env=dict(os.environ, YUANLIE_PLAY_KEY=keys[0]), capture_output=True, timeout=20,
                )
                replay = reload_result.stdout.decode("utf-8", errors="replace")
                if reload_result.returncode or "PLAYABLE REGIONAL QUEST RELOAD PASS" not in replay or reload_result.stderr:
                    raise RuntimeError(replay + reload_result.stderr.decode("utf-8", errors="replace"))
                print(replay, end="")
                return
            if args.monster_interest:
                result = (root / "client0.log").read_text(encoding="utf-8", errors="replace")
                if "PLAYABLE MONSTER INTEREST PASS" not in result or "SCRIPT ERROR" in result:
                    raise RuntimeError(result)
                return
            if args.hunt_demo:
                events = (root / "server.log").read_text(encoding="utf-8", errors="replace").splitlines()
                combat_config = json.loads((args.project / "b2_combat_config.json").read_text(encoding="utf-8"))
                reward_config = json.loads((args.project / "c1_reward_config.json").read_text(encoding="utf-8"))
                elite_pool = combat_config["definitions"]["elite"]["death_pool"]
                elite_item = reward_config["rules"]["part_break"]["item_id"]
                elite_deaths = []
                elite_loot = []
                for index, line in enumerate(events):
                    if line.startswith("C1_EVENT_REPLAY "):
                        event = json.loads(line.removeprefix("C1_EVENT_REPLAY "))["event"]
                        if event["type"] == "part_break":
                            raise RuntimeError("狩猎 Demo 不应产生部位破坏事件")
                        if event["type"] == "death" and event["source_pool"] == elite_pool:
                            elite_deaths.append(index)
                    if line.startswith("C1_REWARD_SERVER "):
                        notice = json.loads(line.removeprefix("C1_REWARD_SERVER "))["notice"]
                        if notice["item_id"] == elite_item:
                            elite_loot.append(index)
                if len(elite_deaths) != 1 or len(elite_loot) != 1 or elite_deaths[0] >= elite_loot[0]:
                    raise RuntimeError("狩猎 Demo 应在精英死亡后只签发一份精英材料")
                print("HUNT DEMO REWARD PASS")
            for index in range(len(client_keys)):
                text = (root / f"client{index}.log").read_text(encoding="utf-8", errors="replace")
                if f"PLAYABLE PASS test_{'ab'[index]}" not in text or "SCRIPT ERROR" in text:
                    raise RuntimeError(text)
                if args.predict and "PLAYABLE MOVE PREDICTION PASS" not in text:
                    raise RuntimeError("客户端未确认移动输入")
                if args.female and "PLAYABLE FEMALE RIG PASS" not in text:
                    raise RuntimeError("客户端未确认女角色骨骼与穿戴")
                if args.growth and "PLAYABLE GROWTH PASS" not in text:
                    raise RuntimeError("客户端未确认学习、升重和技能伤害")
                if args.hunt_demo and args.visual and "PLAYABLE HUNT DEMO WEAPON MODELS PASS" not in text:
                    raise RuntimeError("客户端未确认主试玩的原弓网格和剑弓切换")
                if args.hunt_demo and "PLAYABLE HUNT NPC PASS" not in text:
                    raise RuntimeError("客户端未确认城门向导与板甲工匠对话")
                if (args.hunt_demo and args.visual and (args.project / "hunt_interface/layout.json").is_file()
                        and "PLAYABLE SOURCE PALETTE PASS" not in text):
                    raise RuntimeError("客户端未确认原版技能栏的剑弓独立槽位")
                if args.bow and "PLAYABLE BOW PASS" not in text:
                    raise RuntimeError("客户端未确认弓成长")
                if args.trial and "PLAYABLE TRIAL PASS" not in text:
                    raise RuntimeError("客户端未确认铭骨试炼")
                if args.books and "PLAYABLE BOOKS PASS" not in text:
                    raise RuntimeError("客户端未确认重复书分解及指定合成")
                if args.field and "PLAYABLE FIELD PASS" not in text:
                    raise RuntimeError("客户端未确认猎场往返")
                if args.plains and "PLAYABLE PLAINS PASS" not in text:
                    raise RuntimeError("客户端未确认泰雷斯入口往返")
                if args.frame_times:
                    prefix = "PLAYABLE FRAME TIMES "
                    payload = next((line.removeprefix(prefix) for line in text.splitlines() if line.startswith(prefix)), "{}")
                    report = json.loads(payload)
                    required_frames = {"route": 1, "seam": 1, "city": 1, "hunt": 1, "combat": 1,
                                       "build": 16, "build_0": 10, "build_1": 2, "build_2": 2, "build_3": 2,
                                       "unload": 1, "after_stream": 24}
                    if any(report.get(tag, {}).get("frames", 0) < count for tag, count in required_frames.items()):
                        raise RuntimeError("帧时采样未覆盖全程或两次完整外景构建与一次释放")
                    prefix = "PLAYABLE FRAME TRACE "
                    payload = next((line.removeprefix(prefix) for line in text.splitlines() if line.startswith(prefix)), "{}")
                    trace = json.loads(payload)
                    if "long_frames" not in trace or len(trace["long_frames"]) != report["route"]["over_33ms"]:
                        raise RuntimeError("逐帧诊断与全程长帧数量不符")
                    if trace.get("render_timers_enabled") != args.render_timers:
                        raise RuntimeError("视口计时开关与验收参数不符")
            if args.growth:
                server.terminate()
                server.wait(timeout=5)
                restart_log = root / "server_restart.log"
                with restart_log.open("wb") as output:
                    server = subprocess.Popen(command, stdout=output, stderr=subprocess.STDOUT)
                port = wait_for_listener(server, restart_log)
                reload_flags = ["--play-growth-reload", "--play-bow"] if args.bow else ["--play-growth-reload"]
                if args.trial:
                    reload_flags.append("--play-trial")
                if args.books:
                    reload_flags.append("--play-books")
                reload_flags.extend(layout_flags)
                reload_result = subprocess.run(
                    base + ["--headless", "--", "--play-client", f"ws://127.0.0.1:{port}", *reload_flags],
                    env=dict(os.environ, YUANLIE_PLAY_KEY=keys[0]), capture_output=True, timeout=20,
                )
                replay = reload_result.stdout.decode("utf-8", errors="replace")
                if reload_result.returncode or "PLAYABLE GROWTH RELOAD PASS" not in replay or b"SCRIPT ERROR" in reload_result.stderr:
                    raise RuntimeError(replay + reload_result.stderr.decode("utf-8", errors="replace"))
                print(replay, end="")
                if args.bow:
                    starter = subprocess.run(
                        base + ["--headless", "--", "--play-client", f"ws://127.0.0.1:{port}",
                                "--play-bow", "--play-start-bow", "--play-start-bow-check", *layout_flags],
                        env=dict(os.environ, YUANLIE_PLAY_KEY=keys[1]), capture_output=True, timeout=20,
                    )
                    starter_log = starter.stdout.decode("utf-8", errors="replace")
                    if starter.returncode or "PLAYABLE BOW STARTER PASS" not in starter_log or b"SCRIPT ERROR" in starter.stderr:
                        raise RuntimeError(starter_log + starter.stderr.decode("utf-8", errors="replace"))
                    print(starter_log, end="")
            print("PLAYABLE SOLO PASS" if args.solo else "PLAYABLE BOTH PASS")
        finally:
            for child in [*clients, server]:
                if child.poll() is None:
                    child.terminate()
                child.wait(timeout=5)
            for path in sorted(root.glob("*.log")):
                print(path.read_text(encoding="utf-8", errors="replace"), end="")


if __name__ == "__main__":
    main()
