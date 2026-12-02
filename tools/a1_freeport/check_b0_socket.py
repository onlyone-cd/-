"""验收独立本机服务端、双客户端、心跳及握手拒绝。"""

import argparse
import json
import math
import os
import contextlib
import subprocess
import tempfile
import time
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot", type=Path)
    parser.add_argument("project", type=Path)
    parser.add_argument("--movement", action="store_true")
    parser.add_argument("--stream", action="store_true")
    parser.add_argument("--shot", action="store_true")
    parser.add_argument("--combat", action="store_true")
    parser.add_argument("--world-combat", action="store_true")
    parser.add_argument("--monster-ai", action="store_true")
    parser.add_argument("--encounter", action="store_true")
    parser.add_argument("--live-combat", action="store_true")
    parser.add_argument("--normal-combat", action="store_true")
    parser.add_argument("--online-respawn", action="store_true")
    parser.add_argument("--obstacle-return", action="store_true")
    parser.add_argument("--c1-rewards", action="store_true")
    parser.add_argument("--c1-craft", action="store_true")
    parser.add_argument("--c1-tutorial", action="store_true")
    parser.add_argument("--c1-shot", action="store_true")
    parser.add_argument("--c3-save", type=Path)
    parser.add_argument("--c3-key-a")
    parser.add_argument("--c3-key-b")
    parser.add_argument("--d1-port", type=int)
    parser.add_argument("--d1-server-log", type=Path)
    args = parser.parse_args()
    args.c3_key_a = args.c3_key_a or os.environ.get("YUANLIE_TEST_KEY_A")
    args.c3_key_b = args.c3_key_b or os.environ.get("YUANLIE_TEST_KEY_B")
    if (args.c3_save or args.d1_port) and not (args.c1_tutorial and args.c3_key_a and args.c3_key_b):
        parser.error("C3 需要教学专项和两份测试凭证")
    if args.d1_port and (not args.d1_server_log or args.c3_save):
        parser.error("D1 需要云服日志路径，存档由远端服务持有")
    if args.c1_shot and not args.c1_tutorial:
        parser.error("--c1-shot 需要 --c1-tutorial")
    args.c1_craft = args.c1_craft or args.c1_tutorial
    if args.c1_craft and any((args.shot, args.encounter, args.live_combat, args.monster_ai, args.online_respawn,
                              args.obstacle_return, args.c1_rewards)):
        parser.error("--c1-craft 单独运行狩猎和制作流程")
    args.normal_combat = args.normal_combat or args.c1_craft
    if args.obstacle_return and args.online_respawn:
        parser.error("障碍回位与在线刷新分开运行")
    args.live_combat = args.live_combat or args.online_respawn or args.obstacle_return
    args.normal_combat = args.normal_combat or args.online_respawn or args.obstacle_return
    args.monster_ai = args.monster_ai or args.encounter or args.live_combat
    if args.c1_rewards and (args.live_combat or args.shot or args.normal_combat == args.encounter):
        parser.error("--c1-rewards 需要 --normal-combat 或 --encounter，分别运行")
    if args.live_combat and (args.encounter or args.shot):
        parser.error("--live-combat 单独运行无界面专项")
    args.world_combat = args.world_combat or args.monster_ai or args.normal_combat
    if args.normal_combat and args.monster_ai and not (args.online_respawn or args.obstacle_return):
        parser.error("普通怪专项与精英 AI 专项分开运行")
    args.combat = args.combat or args.world_combat
    if args.shot and not (args.stream or args.combat):
        parser.error("--shot 需要 --stream 或 --combat")
    args.movement = args.movement or args.stream
    if args.combat and args.movement:
        parser.error("--combat 和移动验证分开执行")
    command = [str(args.godot.resolve(strict=True)), "--headless", "--max-fps", "120",
               "--path", str(args.project.resolve(strict=True)), "--", "--b0-socket"]
    if args.movement:
        command = command[:-1] + ["--b1-movement", "--b0-socket"]
    if args.stream:
        command.insert(-1, "--b1-stream")
    if args.combat:
        command.insert(-1, "--b2-network")
    if args.world_combat:
        command.insert(-1, "--b2-world")
    if args.monster_ai:
        command.insert(-1, "--b2-ai")
    if args.encounter:
        command.insert(-1, "--b2-encounter")
    if args.live_combat:
        command.insert(-1, "--b2-live")
    if args.normal_combat:
        command.insert(-1, "--b2-normal")
    if args.online_respawn:
        command.insert(-1, "--b2-respawn")
    if args.obstacle_return:
        command.insert(-1, "--b2-obstacle")
    if args.c1_rewards:
        command.insert(-1, "--c1-rewards")
    if args.c1_craft:
        command.insert(-1, "--c1-tutorial" if args.c1_tutorial else "--c1-craft")
    if args.c3_save or args.d1_port:
        command.insert(-1, "--c3-storage")
    if args.d1_port:
        command.insert(-1, "--d1-metrics")
    with tempfile.TemporaryDirectory(prefix="yuanlie_b0_", ignore_cleanup_errors=True) as temp:
        log = Path(temp) / "server.log"
        with (contextlib.nullcontext() if args.d1_port else log.open("wb")) as stream:
            server_args = [str(args.c3_save.resolve()), args.c3_key_a, args.c3_key_b] if args.c3_save else []
            server = None if args.d1_port else subprocess.Popen(command + ["server", "0", *server_args], stdout=stream, stderr=subprocess.STDOUT)
            clients = []
            try:
                port = str(args.d1_port) if args.d1_port else wait_for_listener(server, log)
                cases = ["", "", "protocol_mismatch", "map_mismatch"]
                crossings = []
                stream_results = []
                combat_results = []
                approaches = []
                reward_results = []
                for index, case in enumerate(cases):
                    path = Path(temp) / f"client_{index}.log"
                    client_command = command.copy()
                    if args.c1_shot and index == 0:
                        client_command.remove("--headless")
                        client_command.insert(-1, "--b2-combat-view")
                    if args.shot and not case:
                        client_command.remove("--headless")
                        if args.combat:
                            client_command[-1:-1] = ["--b2-combat-view", "--creepwarrior" if args.normal_combat else "--darkbinder"]
                        else:
                            client_command.insert(-1, "--b1-shot")
                    with path.open("wb") as client_log:
                        extra = [case] if case else []
                        if (args.c3_save or args.d1_port) and not case:
                            extra = ["", [args.c3_key_a, args.c3_key_b][index]]
                        clients.append(subprocess.Popen(client_command + ["client", port] + extra,
                                                       stdout=client_log, stderr=subprocess.STDOUT))
                for index, (client, case) in enumerate(zip(clients, cases)):
                    path = Path(temp) / f"client_{index}.log"
                    try:
                        timeout = 170 if args.d1_port else 90 if args.c1_craft else 60 if args.online_respawn else 50 if args.stream else 35 if args.combat or args.movement else 20
                        client.wait(timeout=timeout)
                    except subprocess.TimeoutExpired as error:
                        raise RuntimeError(f"B0 客户端超时：{case or index}\n{path.read_text(encoding='utf-8', errors='replace')}") from error
                    output = path.read_text(encoding="utf-8", errors="replace")
                    print(output, end="")
                    if case:
                        accepted = f"B0_REJECT {case}" in output and "B0_WELCOME" not in output
                    elif args.c1_craft:
                        rows = [json.loads(line.removeprefix("C1_WORKSHOP_CLIENT ")) for line in output.splitlines()
                                if line.startswith("C1_WORKSHOP_CLIENT ")]
                        accepted = len(rows) == 1
                        reward_results.extend(rows)
                    elif args.monster_ai:
                        prefix = "B2_RESPAWN_CLIENT " if args.online_respawn else "B2_LIVE_CLIENT " if args.live_combat else "B2_ENCOUNTER " if args.encounter else "B2_AI_CLIENT "
                        rows = [json.loads(line.removeprefix(prefix)) for line in output.splitlines()
                                if line.startswith(prefix)]
                        accepted = len(rows) == 1
                        if args.shot:
                            accepted = accepted and output.count("B2_VIEW_WARNING ") == (1 if args.encounter else 2)
                            if args.encounter:
                                accepted = accepted and "B2_VIEW_HORN true" in output and "B2_VIEW_DEATH death" in output
                        combat_results.extend(rows)
                    elif args.combat:
                        rows = [json.loads(line.removeprefix("B2_NETWORK ")) for line in output.splitlines()
                                if line.startswith("B2_NETWORK ")]
                        accepted = len(rows) == 1 and "B0_WELCOME" in output
                        if args.world_combat:
                            arrivals = [json.loads(line.removeprefix("B2_APPROACH ")) for line in output.splitlines()
                                        if line.startswith("B2_APPROACH ")]
                            accepted = accepted and len(arrivals) == 1
                            welcomes = [json.loads(line.removeprefix("B0_WELCOME ")) for line in output.splitlines()
                                        if line.startswith("B0_WELCOME ")]
                            if accepted and len(welcomes) == 1:
                                arrival, welcome = arrivals[0], welcomes[0]
                                observer = arrival["observer"]
                                accepted = observer == welcome["id"] and welcome["position_cm"][2] - arrival["positions"][observer][2] >= 200
                            else:
                                accepted = False
                            approaches.extend(arrivals)
                        if args.normal_combat:
                            accepted = accepted and 'B2_NORMAL_HITTERS ["test_a","test_b"]' in output
                        if args.shot:
                            accepted = accepted and "B2_VIEW_DEATH death" in output
                            if not args.normal_combat:
                                accepted = accepted and "B2_VIEW_HORN true" in output
                        combat_results.extend(rows)
                    elif args.movement:
                        events = [[json.loads(line.removeprefix(prefix)) for line in output.splitlines()
                                   if line.startswith(prefix)] for prefix in ("B1_CROSSING ", "B1_RETURN ")]
                        accepted = all(len(rows) == 1 for rows in events) and "B0_WELCOME" in output
                        if accepted:
                            crossings.append([rows[0] for rows in events])
                        if args.stream:
                            rows = [json.loads(line.removeprefix("B1_STREAM_DONE ")) for line in output.splitlines()
                                    if line.startswith("B1_STREAM_DONE ")]
                            accepted = accepted and len(rows) == 1
                            stream_results.extend(rows)
                    else:
                        expected = {"B0_CONNECTED test_a roster=2 pong=ok", "B0_CONNECTED test_b roster=2 pong=ok"}
                        matched = expected.intersection(output.splitlines())
                        accepted = len(matched) == 1 and "B0_WELCOME" in output
                        if accepted and index == 0:
                            first_identity = matched
                        elif accepted:
                            accepted = matched != first_identity
                    if args.c1_rewards and not case:
                        reports = [json.loads(line.removeprefix("C1_REWARD_CLIENT ")) for line in output.splitlines()
                                   if line.startswith("C1_REWARD_CLIENT ")]
                        accepted = accepted and len(reports) == 1
                        reward_results.extend(reports)
                    if client.returncode != 0 or not accepted:
                        raise RuntimeError(f"B0 客户端验收失败：{case or index}, exit={client.returncode}")
                if args.c1_craft:
                    if args.d1_port:
                        deadline = time.monotonic() + 10
                        while time.monotonic() < deadline:
                            if args.d1_server_log.is_file() and args.d1_server_log.read_text(encoding="utf-8", errors="replace").count('"command_id":"9106"') >= 4:
                                break
                            time.sleep(0.15)
                        log = args.d1_server_log
                    verify_c1_workshop(reward_results, log, args.project, tutorial=args.c1_tutorial)
                    if args.c1_tutorial:
                        verify_c1_tutorial(reward_results, log, args.project)
                    if args.c3_save:
                        from check_c3_storage import verify_relogin
                        verify_relogin(command[:command.index("--")], port, args.project,
                                       [args.c3_key_a, args.c3_key_b], args.c3_save.resolve())
                elif args.online_respawn:
                    verify_online_respawn(combat_results, log)
                elif args.live_combat:
                    verify_live_combat(combat_results, log, obstacle_return=args.obstacle_return)
                elif args.monster_ai:
                    first, second = combat_results
                    events = first["events"]
                    prefixes = ("B2_AI_SERVER ", "B2_WORLD_EVENT ") if args.encounter else ("B2_AI_SERVER ",)
                    server_events = [json.loads(line.split(" ", 1)[1]) for line in
                                     log.read_text(encoding="utf-8").splitlines() if line.startswith(prefixes)]
                    expected_types = ["monster_windup", "monster_resolve"] + (
                        ["part_break", "death"] if args.encounter else ["monster_windup", "monster_resolve"])
                    if ({first["observer"], second["observer"]} != {"test_a", "test_b"}
                            or events != second["events"] or events != server_events[:4]
                            or [event["type"] for event in events] != expected_types):
                        raise RuntimeError(f"B2 预警与结算事件不一致：{combat_results}")
                    ai = events[:2] if args.encounter else events
                    for warning, result in zip(ai[::2], ai[1::2]):
                        if warning["impact_tick"] != result["tick"] or warning["attack"] != result["attack"]:
                            raise RuntimeError("B2 预警承诺的帧与实际结算帧不符")
                    if events[1]["hit"] or (not args.encounter and (not events[3]["hit"] or events[3]["hp"] >= events[1]["hp"])):
                        raise RuntimeError("B2 撤离判空或原地受击的对照未通过")
                    if events[0]["center_cm"][2] <= -1500:
                        raise RuntimeError("B2 怪物没有在预警前向玩家追击")
                    if args.encounter:
                        if (len(server_events) != 4 or len({event["instance"] for event in events}) != 1
                                or any(result["hitters"] != ["test_a", "test_b"] for result in combat_results)):
                            raise RuntimeError("B2 同场事件未归属同一精英实例")
                        print("B2 ENCOUNTER PASS: chase, retreat miss, part break and death on one instance")
                    else:
                        print("B2 AI PASS: chase, shared windup, retreat miss, stationary hit")
                elif args.combat:
                    first, second = combat_results
                    events = first["events"]
                    types = ["death"] if args.normal_combat else ["part_break", "death"]
                    if ({first["observer"], second["observer"]} != {"test_a", "test_b"}
                            or events != second["events"]
                            or [event["type"] for event in events] != types
                            or len({event["instance"] for event in events}) != 1):
                        raise RuntimeError(f"B2 两客户端的结算结果不一致：{combat_results}")
                    if args.normal_combat:
                        if events[0]["source_pool"] != "118007":
                            raise RuntimeError("B2 普通怪死亡池不符")
                        print("B2 NORMAL PASS: both players hit, one death, source pool 118007")
                    else:
                        print("B2 PASS: two clients observed exactly one part break and one death")
                    if args.world_combat:
                        first, second = approaches
                        if first["positions"] != second["positions"] or first["tick"] != second["tick"]:
                            raise RuntimeError("B2 同一进战时刻的位置快照不一致")
                        server_events = [json.loads(line.removeprefix("B2_WORLD_EVENT "))
                                         for line in log.read_text(encoding="utf-8").splitlines()
                                         if line.startswith("B2_WORLD_EVENT ")]
                        if server_events != events:
                            raise RuntimeError("B2 客户端结算与服务端记录不一致")
                        print("B2 WORLD PASS: both players reached melee range before the collision-based fight")
                elif args.movement:
                    for first, second in zip(*crossings):
                        if {first.pop("observer"), second.pop("observer")} != {"test_a", "test_b"} or first != second:
                            raise RuntimeError(f"B1 两客户端的过门快照不一致：{first} / {second}")
                    print("B1 PASS: both clients observed the same authoritative gate round trip")
                    if args.stream:
                        logs = log.read_text(encoding="utf-8", errors="replace").splitlines()
                        spawns = [line.removeprefix("B1_MONSTER_SPAWN ") for line in logs
                                  if line.startswith("B1_MONSTER_SPAWN ")]
                        if len(spawns) != 1 or any(report["monster"] != spawns[0] for report in stream_results):
                            raise RuntimeError("B1 怪物实例没有贯穿两次进区")
                        print("B1 STREAM PASS: collision ready before crossing, unload and reload, one server monster")
                else:
                    print("B0 PASS: both clients connected concurrently; heartbeat and both rejections verified")
                if args.c1_rewards:
                    reward_config = json.loads((args.project / "c1_reward_config.json").read_text(encoding="utf-8"))
                    verify_c1_rewards(reward_results, log, reward_config["rules"], args.normal_combat)
            finally:
                for child in [*clients, *([server] if server is not None else [])]:
                    if child.poll() is None:
                        child.terminate()
                    child.wait(timeout=5)
                if server is not None:
                    print(log.read_text(encoding="utf-8", errors="replace"), end="")


def wait_for_listener(server, log):
    deadline = time.monotonic() + 10
    while time.monotonic() < deadline and server.poll() is None:
        output = log.read_text(encoding="utf-8", errors="replace")
        for line in output.splitlines():
            if line.startswith("B0_LISTEN "):
                return line.split()[1]
        time.sleep(0.05)
    raise RuntimeError(f"服务端未启动：{log.read_bytes()!r}")


def verify_c1_rewards(reports, log, rules, normal):
    lines = log.read_text(encoding="utf-8").splitlines()
    def records(prefix):
        return [json.loads(line.removeprefix(prefix)) for line in lines if line.startswith(prefix)]

    event_type = "death" if normal else "part_break"
    rule = rules[event_type]
    replays = [(entry["event"]["type"], entry["issued"]) for entry in records("C1_EVENT_REPLAY ")]
    issued = records("C1_REWARD_SERVER ")
    pickups = records("C1_PICKUP_SERVER ")
    if (replays != ([('death', 2)] if normal else [('part_break', 2), ('death', 0)])
            or len(issued) != 2 or len(pickups) != 10
            or {row["actor"] for row in reports} != {"test_a", "test_b"}
            or len({row["notice"]["reward_id"] for row in issued}) != 2):
        raise RuntimeError(f"C1 奖励事件或领取次数不符：{replays}")
    for report in reports:
        actor = report["actor"]
        notice = report["notice"]
        quantity = notice["quantity"]
        stack = {rule["item_id"]: quantity}
        own_pickups = [row for row in pickups if row["actor"] == actor]
        first = {"type": "S2C_AssetGranted", "command_id": "1", "reward_id": notice["reward_id"],
                 "item_id": rule["item_id"], "quantity": quantity, "inventory_total": quantity}
        expected = [first, first, {**first, "command_id": "2"},
                    {"type": "S2C_Error", "command_id": "3", "code": "reward_unavailable"},
                    {"type": "S2C_Error", "command_id": "1", "code": "command_conflict"}]
        if ([row["notice"] for row in issued if row["owner"] == actor] != [notice]
                or notice["item_id"] != rule["item_id"] or not rule["min_quantity"] <= quantity <= rule["max_quantity"]
                or report["results"] != expected or [row["result"] for row in own_pickups] != expected
                or any(row["inventory"] != stack for row in own_pickups)):
            raise RuntimeError(f"C1 {actor} 收到的材料、原样回执或实际背包不符：{report}")
    print(f"C1 REWARDS PASS: {event_type} awarded once to each owner, pickup replays preserved inventory")


def verify_c1_workshop(reports, log, project, *, tutorial=False):
    config = json.loads((project / "c1_reward_config.json").read_text(encoding="utf-8"))
    workshop = config["workshop"]
    recipe = workshop["recipe"]
    smith = json.loads((project / "probe_data.json").read_text(encoding="utf-8"))["markers"]["smith"]["position"]
    lines = log.read_text(encoding="utf-8").splitlines()
    stages = [json.loads(line.removeprefix("C1_EVENT_REPLAY ")) for line in lines if line.startswith("C1_EVENT_REPLAY ")]
    shells = config["rules"]["death"]
    stages_expected = [(shells["source_pool"], 2)] * math.ceil(recipe["materials"][shells["item_id"]] / shells["min_quantity"])
    stages_expected.extend([(config["rules"]["part_break"]["source_pool"], 2), ("111034", 0)])
    if [(stage["event"]["source_pool"], stage["issued"]) for stage in stages] != stages_expected:
        raise RuntimeError("C1 同一进程的狩猎事件或奖励数量不符")
    entries = [json.loads(line.removeprefix("C1_WORKSHOP_SERVER ")) for line in lines if line.startswith("C1_WORKSHOP_SERVER ")]
    if tutorial:
        entries = [row for row in entries if not row["result"].get("command_id", "").startswith("91")]
    if len(entries) != 10 or {report["actor"] for report in reports} != {"test_a", "test_b"}:
        raise RuntimeError("C1 制作缺少双端交互记录")
    equipment_ids = set()
    for report in reports:
        rows = [row for row in entries if row["actor"] == report["actor"]]
        far, lookup, crafted, replay, repeat = rows
        accrued = {}
        for receipt in report["receipts"]:
            accrued[receipt["item_id"]] = accrued.get(receipt["item_id"], 0) + receipt["quantity"]
        if len(report["receipts"]) != len(stages) - 1 or lookup["inventory"] != accrued:
            raise RuntimeError("C1 制作前背包与领取记录不符")
        remainder = {item: count - recipe["materials"].get(item, 0) for item, count in accrued.items()}
        if min(remainder.values()) < 0:
            raise RuntimeError("C1 制作前材料不足")
        remainder = {item: count for item, count in remainder.items() if count}
        result = crafted["result"]
        equipment_id = result["equipment_id"]
        equipment_ids.add(equipment_id)
        client_craft = [row for row in report["results"] if not row.get("command_id", "").startswith("91")]
        if ([row["result"] for row in rows] != client_craft
                or far["result"].get("code") != "npc_out_of_range"
                or lookup["result"] != {**recipe, "type": "S2C_Recipe"}
                or lookup["gold"] != workshop["start_gold"] or lookup["equipment"]
                or result != {"type": "S2C_CraftResult", "command_id": "9000", "equipment_id": equipment_id,
                              "item_id": recipe["item_id"], "gold": workshop["start_gold"] - recipe["cost_gold"], "inventory": remainder}
                or replay["result"] != result or repeat["result"].get("code") != "insufficient_materials"
                or math.dist([axis / 100 for axis in far["position_cm"]], smith) <= workshop["interact_radius"]
                or any(math.dist([axis / 100 for axis in row["position_cm"]], smith) > workshop["interact_radius"] for row in rows[1:])
                or any(row["inventory"] != remainder or row["gold"] != result["gold"]
                       or row["equipment"] != {equipment_id: {"item_id": recipe["item_id"], "slot": recipe["slot"]}}
                       for row in rows[2:])):
            raise RuntimeError(f"C1 {report['actor']} 工匠距离、资产扣减、归属或重试不符")
    if len(equipment_ids) != 2:
        raise RuntimeError("C1 两名玩家的装备实例 ID 重复")
    print("C1 WORKSHOP PASS: one server, both hunts, both players reached smith and crafted once")


def verify_c1_tutorial(reports, log, project):
    workshop = json.loads((project / "c1_reward_config.json").read_text(encoding="utf-8"))["workshop"]
    lines = log.read_text(encoding="utf-8").splitlines()
    server = [json.loads(line.removeprefix("C1_TUTORIAL_SERVER ")) for line in lines if line.startswith("C1_TUTORIAL_SERVER ")]
    base = workshop["base_stats"]
    equipped = {key: base[key] + value for key, value in workshop["equipment_stats"].items()}
    after_craft = workshop["start_gold"] - workshop["recipe"]["cost_gold"]
    final_gold = after_craft + workshop["tutorial"]["reward_gold"]
    progress_keys = {"kill", "part_break", "pickup", "craft", "equip"}
    for report in reports:
        actor = report["actor"]
        receipt = next(row for row in report["results"] if row["type"] == "S2C_CraftResult")
        expected_ids = ["9100", "9101", "9102", "9103", "9103", "9105", "9105", "9106"]
        commands = [row for row in server if row["actor"] == actor and row["result"].get("command_id", "").startswith("91")]
        results = [row["result"] for row in commands]
        if ([row["command_id"] for row in results] != expected_ids or report["base_stats"] != base
                or results != [row for row in report["results"] if row.get("command_id", "").startswith("91")]):
            raise RuntimeError(f"C1 教学命令和双端记录不一致：{actor}")
        accept, early, foreign, wear, wear_replay, delivery, replay, repeat = results
        if (accept["quest_id"] != workshop["tutorial"]["quest_id"] or accept["state"] != "active"
                or accept["progress"] != dict.fromkeys(progress_keys, False) or early.get("code") != "quest_incomplete"
                or foreign.get("code") != "equipment_unavailable" or wear_replay != wear
                or wear.get("equipment_id") != receipt["equipment_id"] or wear.get("slot") != "hands" or wear.get("stats") != equipped
                or delivery != replay or repeat != {**delivery, "command_id": "9106"}
                or delivery.get("state") != "completed" or delivery.get("progress") != dict.fromkeys(progress_keys, True)
                or delivery.get("gold") != final_gold
                or any(row["slots"] or row["stats"] != base for row in commands[:3])
                or any(row["slots"] != {"hands": receipt["equipment_id"]} or row["stats"] != equipped for row in commands[3:])
                or [row["gold"] for row in commands[1:]] != [after_craft] * 4 + [final_gold] * 3):
            raise RuntimeError(f"C1 任务、装备槽、属性或奖励不一致：{actor}")
    print("C1 TUTORIAL PASS: accept, hunt, loot, craft, equip, deliver once for both players")


def verify_online_respawn(reports, log):
    first, second = reports
    events = first["events"]
    lines = log.read_text(encoding="utf-8").splitlines()
    server_events = [json.loads(line.split(" ", 1)[1]) for line in lines if line.startswith("B2_AI_SERVER ")]
    respawn_index = next((index for index, event in enumerate(server_events) if event["type"] == "respawn"), -1)
    if ({first["observer"], second["observer"]} != {"test_a", "test_b"}
            or events != second["events"] or respawn_index < 0 or events[:-1] != server_events[:respawn_index + 1]):
        raise RuntimeError("普通怪在线刷新双端事件不一致")
    deaths = [event for event in events if event["type"] == "death"]
    spawns = [event for event in events if event["type"] == "respawn"]
    hits = [event for event in events if event["type"] == "hit"]
    hurt = [event for event in events if event["type"] == "monster_resolve" and event["hit"]]
    if len(deaths) != 1 or len(spawns) != 1 or {event["actor"] for event in hits} != {"test_a", "test_b"}:
        raise RuntimeError("普通怪有效命中者、死亡或刷新次数不符")
    death, spawn = deaths[0], spawns[0]
    warning = next((event for event in events if event["type"] == "monster_windup"), None)
    if (not hurt or hurt[0]["hp"] != 265 or warning is None or warning["center_cm"][2] <= -1500
            or warning["impact_tick"] != hurt[0]["tick"] or hurt[0]["tick"] >= hits[0]["tick"]
            or death["source_pool"] != "118007" or spawn["previous"] != death["instance"]
            or spawn["instance"] == death["instance"] or spawn["tick"] - death["tick"] != 1800
            or spawn["hp"] != 400 or spawn["part_damage"] != 0 or f"B2_RESPAWN_COLLISION {spawn['instance']}" not in lines
            or events[-1] != {"type": "stale_target", "target": death["instance"]}):
        raise RuntimeError("普通怪追击、伤害、刷新时间或旧目标拒绝不符")
    print("B2 RESPAWN PASS: normal monster hit, co-op kill, 30s respawn, stale target rejected")


def verify_live_combat(reports, log, *, obstacle_return=False):
    first, second = reports
    events = first["events"]
    lines = log.read_text(encoding="utf-8").splitlines()
    server_events = [json.loads(line.split(" ", 1)[1]) for line in lines
                     if line.startswith("B2_AI_SERVER ")]
    if ({first["observer"], second["observer"]} != {"test_a", "test_b"}
            or events != second["events"] or events != server_events
            or len({event["instance"] for event in events}) != 1):
        raise RuntimeError("B2 连续互攻的服务端与两客户端日志不一致")
    hits = [event for event in events if event["type"] == "hit"]
    warnings = {event["attack"]: event for event in events if event["type"] == "monster_windup"}
    responses = [event for event in events if event["type"] == "monster_resolve" and event["hit"]]
    if ([event["type"] for event in events[-2:]] != ["monster_return", "monster_home"]
            or events[-2]["distance_cm"] < 200 or events[-1]["distance_cm"] > 8
            or events[-1]["height_error_cm"] > 18):
        raise RuntimeError("B2 怪物未沿地图走回出生点")
    if obstacle_return:
        routes = [json.loads(line.split(" ", 1)[1]) for line in lines if line.startswith("B2_OBSTACLE_ROUTE ")]
        if (len(routes) != 1 or min(routes[0]["chase"], routes[0]["return"]) < 216
                or len(responses) != 1 or responses[0]["hp"] != 265 or hits
                or warnings[responses[0]["attack"]]["impact_tick"] != responses[0]["tick"]):
            raise RuntimeError("B2 未观察到实际绕障、普通怪命中和反向回位")
        print("B2 OBSTACLE PASS: blocked direct route, chased around wall, hit, returned around wall")
        return
    if not any({hit["actor"] for hit in hits if warnings[event["attack"]]["tick"] <= hit["tick"] < event["tick"]}
               == {"test_a", "test_b"} for event in responses):
        raise RuntimeError("B2 未观察到精英前摇期间的玩家伤害与随后精英有效攻击")
    print("B2 LIVE PASS: overlapping attacks and collision-based return to spawn")


if __name__ == "__main__":
    main()
