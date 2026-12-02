"""完成双人教学后验收重登、独立重启与存档故障。"""

import argparse
import hashlib
import json
import secrets
import subprocess
import sys
import tempfile
import time
from pathlib import Path


def decode(path):
    return json.loads(json.loads(path.read_text(encoding="utf-8"))["payload"])


def verify_relogin(engine, port, project, keys, save, *, legacy=False):
    state = decode(save)
    digest = json.loads((project / "shared_collision.json").read_text(encoding="utf-8"))["sha256"]
    result = subprocess.run(engine + ["--script", "res://c2_asset_client.gd", "--", port, digest, *keys, "restore"],
                            timeout=18, encoding="utf-8", stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    reports = [json.loads(line.split(" ", 1)[1]) for line in result.stdout.splitlines() if line.startswith("C3_CLIENT_STATE ")]
    if result.returncode or {row["actor"] for row in reports} != {"test_a", "test_b"} or len(reports) != 2:
        raise RuntimeError(f"C3 双角色恢复缺失：{result.stdout}")
    for row in reports:
        actor, snapshot = row["actor"], row["snapshot"]
        expected = {"inventory": state["inventories"][actor], "equipment": state["equipment"][actor],
                    "slots": state["slots"][actor], "gold": state["gold"][actor], "tutorial": state["tutorials"][actor],
                    "pending_rewards": [reward["notice"] for reward in state["rewards"].values()
                                        if reward["owner"] == actor and not reward["receipt"]]}
        if (any(snapshot[key] != value for key, value in expected.items()) or len(snapshot["pending_rewards"]) != 1
                or row["craft"] != state["commands"][actor]["9000"]["result"]
                or row["quest"] != state["commands"][actor]["9105"]["result"]
                or row["quest"]["state"] != "completed" or len(snapshot["equipment"]) != 1):
            raise RuntimeError(f"C3 {actor} 资产或历史回执不符：{row}")
        if not legacy and any(abs(a - b) > 1 for a, b in zip(snapshot["position_cm"], state["positions"][actor])):
            raise RuntimeError(f"C3 {actor} 恢复位置不符：{snapshot['position_cm']}")
        if legacy and snapshot["position_cm"][2] != -900:
            raise RuntimeError(f"C3 {actor} 旧档未落在默认出生区域")
    print("C3 RELOGIN PASS: both roles, positions, assets, pending rewards and command replay")


def restart(engine, project, keys, path, *, reject=False, legacy=False, reference=None):
    command = engine + ["--", "--b2-network", "--b2-world", "--b2-normal", "--c1-tutorial", "--c3-storage",
                        "--b0-socket", "server", "0", str(path), *keys]
    logfile = path.with_suffix(".log")
    with logfile.open("wb") as output:
        with subprocess.Popen(command, stdout=output, stderr=subprocess.STDOUT) as server:
            try:
                if reject:
                    if server.wait(timeout=12) != 1 or "C3 两份存档均不可安全恢复" not in logfile.read_text(encoding="utf-8"):
                        raise RuntimeError("C3 损坏副本未按预期拒绝启动")
                    print("C3 CORRUPT PAIR REJECTED")
                    return
                deadline = time.monotonic() + 10
                while time.monotonic() < deadline and server.poll() is None:
                    port = next((line.split()[-1] for line in logfile.read_text(encoding="utf-8").splitlines()
                                 if line.startswith("B0_LISTEN ")), None)
                    if port:
                        break
                    time.sleep(0.05)
                else:
                    raise RuntimeError(logfile.read_text(encoding="utf-8"))
                verify_relogin(engine, port, project, keys, reference or path, legacy=legacy)
                print(next(line for line in logfile.read_text(encoding="utf-8").splitlines() if line.startswith("C3_SAVE_LOAD ")))
            finally:
                if server.poll() is None:
                    server.terminate()
                server.wait(timeout=5)


def put_copy(path, encoded):
    path.write_bytes(encoded)
    Path(str(path) + ".backup").write_bytes(encoded)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot", type=Path)
    parser.add_argument("project", type=Path)
    args = parser.parse_args()
    project = args.project.resolve(strict=True)
    engine = [str(args.godot.resolve(strict=True)), "--headless", "--path", str(project), "--max-fps", "120"]
    keys = [secrets.token_hex(24) for _ in range(2)]
    with tempfile.TemporaryDirectory(prefix="yuanlie_c3_", ignore_cleanup_errors=True) as temp:
        root = Path(temp)
        save = root / "assets.json"
        subprocess.run([sys.executable, "-X", "utf8", str(Path(__file__).with_name("check_b0_socket.py")), engine[0], str(project),
                        "--c1-tutorial", "--c3-save", str(save), "--c3-key-a", keys[0], "--c3-key-b", keys[1]], check=True)
        original = save.read_bytes()
        if Path(str(save) + ".backup").read_bytes() != original:
            raise RuntimeError("C3 已确认修订缺少完整镜像")
        restart(engine, project, keys, save)
        print("C3 RESTART PASS")
        recovered = root / "recover.json"
        put_copy(recovered, original)
        recovered.write_text("{truncated", encoding="utf-8")
        restart(engine, project, keys, recovered, reference=save)
        if recovered.read_bytes() != Path(str(recovered) + ".backup").read_bytes():
            raise RuntimeError("C3 备用镜像恢复后未补齐副本")
        print("C3 BACKUP PASS")
        bad = root / "bad.json"
        put_copy(bad, b"broken")
        restart(engine, project, keys, bad, reject=True)
        if bad.read_bytes() != b"broken" or Path(str(bad) + ".backup").read_bytes() != b"broken":
            raise RuntimeError("C3 两份损坏时改写了现场")
        old = root / "legacy.json"
        envelope = json.loads(original)
        state = json.loads(envelope["payload"])
        del state["positions"]
        payload = json.dumps(state, ensure_ascii=False)
        revision = envelope["revision"]
        stamp = f"1:{revision}:{payload}"
        envelope.update(schema=1, payload=payload, sha256=hashlib.sha256(stamp.encode()).hexdigest())
        put_copy(old, json.dumps(envelope, ensure_ascii=False).encode())
        restart(engine, project, keys, old, legacy=True)
        migrated = json.loads(old.read_text(encoding="utf-8"))
        if migrated["schema"] != 2 or set(decode(old)["positions"]) != {"test_a", "test_b"}:
            raise RuntimeError("C3 旧版存档迁移不符")
        print("C3 MIGRATION PASS")


if __name__ == "__main__":
    main()
