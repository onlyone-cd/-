import json
import hashlib
import os
from pathlib import Path
import secrets
import subprocess
import sys
import tempfile

project = Path(".local/raiderz_conversion/a1_map").resolve()
sys.path.insert(0, str(Path("tools/a1_freeport").resolve()))
from check_b0_socket import wait_for_listener

tool = r"D:\Godot\Godot_v4.7.2-stable_win64_console.exe"
base = [tool, "--headless", "--path", str(project), "--max-fps", "120"]
flags = ["--b2-network", "--b2-world", "--b2-normal", "--c1-tutorial", "--c3-storage",
         "--playable", "--play-growth", "--play-sword-first", "--play-bow", "--play-trial",
         "--play-books", "--play-field", "--play-hunt-demo", "--play-flow-kits"]
digest = json.loads((project / "shared_collision.json").read_text(encoding="utf-8"))["sha256"]
key = secrets.token_hex(24)
bastion = "--bastion" in sys.argv
log = Path(".local/b2_bastion_server.log" if bastion else ".local/b2_live_guard_server.log")
visual = "--visual" in sys.argv
probe = Path(__file__).with_name("check_guard_visual.gd" if visual else "check_guard_socket.gd").resolve()
with tempfile.TemporaryDirectory(prefix="yuanlie_guard_") as tmp:
    save = Path(tmp) / "assets.json"
    if bastion:
        state = {key: {} for key in ("inventories", "equipment", "gold", "slots", "tutorials", "rewards",
                                       "commands", "resolved_events", "positions")}
        state.update({key: 0 for key in ("sequence", "equipment_sequence", "combat_sequence", "remaining_normal_wave")})
        state["workshop_open"] = False
        state["growth"] = {"test_a": {"level": 30, "mastery": {}, "learned": {"S_11501": 3},
                                     "weapon_id": "W_0001", "owned_weapons": {"W_0001": True},
                                     "weapons": {"W_0001": "book"}}}
        payload = json.dumps(state)
        stamp = hashlib.sha256(f"5:1:{payload}".encode()).hexdigest()
        save.write_text(json.dumps({"schema": 5, "revision": 1, "payload": payload, "sha256": stamp}), encoding="utf-8")
    with log.open("wb") as output:
        server = subprocess.Popen([*base, "--", *flags, "--b0-socket", "server", "0",
                                   str(save), key, secrets.token_hex(24)],
                                  stdout=output, stderr=subprocess.STDOUT)
    try:
        port = wait_for_listener(server, log)
        if visual:
            result = subprocess.run([tool, "--path", str(project), "--resolution", "1280x800",
                                     "--script", str(probe), "--", "--play-client", f"ws://127.0.0.1:{port}",
                                     "--play-field", "--play-hunt-demo", "--play-bow", "--play-predict"],
                                    env=dict(os.environ, YUANLIE_PLAY_KEY=key,
                                             YUANLIE_BASTION_TEST="1" if bastion else "",
                                             YUANLIE_GUARD_SCREENSHOT=str(Path(".local/b2_bastion_hud.png" if bastion
                                                                            else ".local/b2_live_guard_hud.png").resolve())),
                                    timeout=34)
        else:
            result = subprocess.run([*base, "--script", str(probe), "--", port, digest, key], timeout=19)
    finally:
        server.terminate()
        server.wait(timeout=3)
    server_log = log.read_text(encoding="utf-8")
    if "ERROR:" in server_log or result.returncode:
        print(server_log[-2000:])
        sys.exit(1)
