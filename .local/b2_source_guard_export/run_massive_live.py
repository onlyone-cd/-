import hashlib
import json
import os
import secrets
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path("tools/a1_freeport").resolve()))
from check_b0_socket import wait_for_listener

project = Path(".local/raiderz_conversion/a1_map").resolve()
tool = r"D:\Godot\Godot_v4.7.2-stable_win64_console.exe"
base = [tool, "--path", str(project), "--max-fps", "120"]
flags = ["--b2-network", "--b2-world", "--b2-normal", "--c1-tutorial", "--c3-storage",
         "--playable", "--play-growth", "--play-sword-first", "--play-bow", "--play-trial",
         "--play-books", "--play-field", "--play-hunt-demo", "--play-flow-kits"]
expire = "--expire" in sys.argv
female = "--female" in sys.argv
motion = "--motion" in sys.argv
guard = "--guard" in sys.argv
combo = "--defender" in sys.argv
batch = "--weapon-batch" in sys.argv
batch_weapon = sys.argv[sys.argv.index("--weapon-batch") + 1] if batch else ""
suffix = f"_feedback_{batch_weapon}{'_female' if female else ''}" if batch else f"_defender_feedback_{'female' if female else 'male'}" if combo else "_expire" if expire else f"_{'guard' if guard else 'motion'}_{'female' if female else 'male'}" if motion or guard else ""
key = secrets.token_hex(24)
log = Path(f".local/b2_massive_live_server{suffix}.log")
folder = Path(__file__).parent
shield = json.loads((project / "b2_combat_config.json").read_text(encoding="utf-8"))["guard_probe"]["shield"]

with tempfile.TemporaryDirectory(prefix="yuanlie_strike_") as tmp:
    save = Path(tmp) / "assets.json"
    state = {key: {} for key in ("inventories", "equipment", "gold", "slots", "tutorials", "rewards",
                                "commands", "resolved_events", "positions")}
    state.update({key: 0 for key in ("sequence", "equipment_sequence", "combat_sequence", "remaining_normal_wave")})
    state["workshop_open"] = False
    state["equipment"] = {"test_a": {"1": shield}}
    state["slots"] = {"test_a": {"lweapon": "1"}}
    state["equipment_sequence"] = 1
    state["growth"] = {"test_a": {"level": 30, "mastery": {}, "wear_progress": {"W_0001": 30},
                                 "learned": {"S_11501": 3, "S_12000": 1, "S_10601": 5},
                                 "weapon_id": "W_0001", "owned_weapons": {"W_0001": True},
                                 "weapons": {"W_0001": "book"}}}
    if combo:
        state["growth"]["test_a"]["learned"].update({f"S_{line}": 1 for line in ("11601", "10801", "11001", "10901", "12100")})
    payload = json.dumps(state)
    stamp = hashlib.sha256(f"5:1:{payload}".encode()).hexdigest()
    if not batch:
        save.write_text(json.dumps({"schema": 5, "revision": 1, "payload": payload, "sha256": stamp}), encoding="utf-8")
    with log.open("wb") as output:
        server = subprocess.Popen([*base, "--headless", "--script", str(folder / "check_massive_live_server.gd"),
                                   "--", *flags, "--b0-socket", "server", "0", str(save), key, secrets.token_hex(24)],
                                  env=dict(os.environ, YUANLIE_DEFENDER="1" if combo else "", YUANLIE_BATCH_WEAPON=batch_weapon),
                                  stdout=output, stderr=subprocess.STDOUT)
    try:
        port = wait_for_listener(server, log)
        result = subprocess.run([*base, "--resolution", "1280x800", "--script", str(folder / "check_massive_live_visual.gd"),
                                 "--", "--play-client", f"ws://127.0.0.1:{port}", "--play-field",
                                 "--play-hunt-demo", "--play-bow", "--play-predict", *(["--play-female"] if female else [])],
                                env=dict(os.environ, YUANLIE_PLAY_KEY=key,
                                         YUANLIE_STRIKE_EXPIRE="1" if expire else "",
                                         YUANLIE_STRIKE_MOTION="1" if motion else "",
                                         YUANLIE_GUARD_MOTION="1" if guard else "",
                                         YUANLIE_DEFENDER="1" if combo else "",
                                         YUANLIE_BATCH_WEAPON=batch_weapon,
                                         YUANLIE_STRIKE_MOTION_SHOT=str(Path(f".local/b2_massive{suffix}.png").resolve()),
                                         YUANLIE_STRIKE_SCREENSHOT=str(Path(".local/b2_massive_live_hud.png").resolve())),
                                timeout=45)
    finally:
        server.terminate()
        server.wait(timeout=3)
    trace = log.read_text(encoding="utf-8")
    if batch:
        print("\n".join(line for line in trace.splitlines() if "WEAPON BATCH" in line or "ERROR:" in line))
        sys.exit(int(result.returncode != 0 or "WEAPON BATCH HIT PASS" not in trace or "ERROR:" in trace))
    if combo:
        print("\n".join(line for line in trace.splitlines() if "DEFENDER LIVE" in line or "ERROR:" in line))
        sys.exit(int(result.returncode != 0 or "DEFENDER LIVE FIVE HITS PASS" not in trace or "ERROR:" in trace))
    print("\n".join(line for line in trace.splitlines() if "MASSIVE LIVE" in line or "ERROR:" in line))
    if "ERROR:" in trace or result.returncode or "MASSIVE LIVE GUARD PASS" not in trace:
        sys.exit(1)
    if ("MASSIVE LIVE HIT PASS" in trace) == (expire or guard):
        sys.exit(1)
    if ("MASSIVE LIVE BASIC BONUS PASS" in trace) == (expire or guard):
        sys.exit(1)




