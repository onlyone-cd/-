import hashlib
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path
sys.path.insert(0, str(Path("tools/a1_freeport").resolve()))
from check_b0_socket import wait_for_listener

engine = "D:/Godot/Godot_v4.7.2-stable_win64_console.exe"
project = Path(".local/raiderz_conversion/a1_map").resolve()
bundle = json.loads((project / "shared_collision_plains_inland.json").read_text(encoding="utf-8"))
npc = [-19.76, 25.78, -175.67]
state = dict(inventories={}, equipment={}, gold={}, slots={}, tutorials={}, rewards={},
             commands={}, resolved_events={}, sequence=0, equipment_sequence=0, combat_sequence=0, remaining_normal_wave=0,
             growth={"test_a": {"mastery": {}, "learned": {}, "level": 2, "weapon_id": "W_0001", "weapons": {"W_0001": "starter"}}},
             workshop_open=True, positions={"test_a": [round(v*100) for v in npc]})
payload = json.dumps(state, separators=(",", ":"))
save = json.dumps(dict(schema=3, revision=1, payload=payload, sha256=hashlib.sha256(f"3:1:{payload}".encode()).hexdigest()))
layout = ["--play-field", "--play-hunt-demo", "--play-plains", "--play-plains-source-quest", "--play-plains-inland"]
with tempfile.TemporaryDirectory(prefix="yuanlie_plains_source_", ignore_cleanup_errors=True) as temp:
    path = Path(temp)
    storage = path/"assets.json"
    storage.write_text(save, encoding="utf-8")
    for mode in ("mine", "craft", "reload"):
        if mode == "craft":
            state = json.loads(json.loads(storage.read_text(encoding="utf-8"))["payload"])
            state["positions"]["test_a"] = [8945, 2020, 3911]
            payload = json.dumps(state, separators=(",", ":"))
            revision = json.loads(storage.read_text(encoding="utf-8"))["revision"] + 1
            body = dict(schema=3, revision=revision, payload=payload, sha256=hashlib.sha256(f"3:{revision}:{payload}".encode()).hexdigest())
            storage.write_text(json.dumps(body), encoding="utf-8")
        sv = [engine, "--headless", "--path", str(project), "--", "--b2-network", "--b2-world", "--b2-normal",
              "--c1-tutorial", "--c3-storage", "--playable", "--play-growth", "--play-bow", "--play-books", "--play-trial",
              *layout, "--b0-socket", "server", "0", str(storage), "test_key_107081_1", "test_key_107081_2"]
        svlog = path/"server.log"
        with svlog.open("wb") as out:
            server = subprocess.Popen(sv, stdout=out, stderr=subprocess.STDOUT)
        try:
            port = wait_for_listener(server, svlog)
            flags = [mode]
            cl = [engine, "--path", str(project), "--script", "res://verify_copper_live.gd", "--", "--play-start-bow",
                  "--play-predict", "--play-bow", "--play-trial", "--play-books",
                  "--play-client", f"ws://127.0.0.1:{port}", *layout, *flags]
            result = subprocess.run(cl, env=dict(os.environ, YUANLIE_PLAY_KEY="test_key_107081_1"),
                                    capture_output=True, timeout=65, text=True, encoding="utf-8", errors="replace")
            print(result.stdout, result.stderr, sep="")
            if result.returncode or "SCRIPT ERROR" in result.stderr or "ERROR:" in result.stderr:
                raise RuntimeError("试玩预检失败")
        finally:
            server.terminate()
            server.wait(timeout=10)
            print(svlog.read_text(encoding="utf-8", errors="replace")[:1700])

