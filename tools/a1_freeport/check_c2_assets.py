"""运行 C2 本机资产故障和重连验收。"""

import argparse
import json
import secrets
import subprocess
import tempfile
import time
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot", type=Path)
    parser.add_argument("project", type=Path)
    args = parser.parse_args()
    project = args.project.resolve(strict=True)
    digest = json.loads((project / "shared_collision.json").read_text(encoding="utf-8"))["sha256"]
    engine = [str(args.godot.resolve(strict=True)), "--headless", "--path", str(project), "--max-fps", "120"]
    keys = [secrets.token_hex(24) for _ in range(2)]
    with tempfile.TemporaryDirectory(prefix="yuanlie_c2_", ignore_cleanup_errors=True) as temp:
        log = Path(temp) / "server.log"
        with log.open("wb") as output:
            with subprocess.Popen(engine + ["--", "--c2-assets", "--b0-socket", "server", "0", *keys],
                                  stdout=output, stderr=subprocess.STDOUT) as server:
                try:
                    deadline = time.monotonic() + 8
                    while time.monotonic() < deadline and server.poll() is None:
                        ready = next((line.split()[-1] for line in log.read_text(encoding="utf-8", errors="replace").splitlines()
                                      if line.startswith("B0_LISTEN ")), None)
                        if ready:
                            break
                        time.sleep(0.05)
                    else:
                        raise RuntimeError("C2 服务端未启动")
                    client = subprocess.run(engine + ["--script", "res://c2_asset_client.gd", "--", ready, digest, *keys],
                                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=25)
                    print(client.stdout.decode("utf-8", errors="replace"), end="")
                    if client.returncode or b"C2 ASSETS PASS" not in client.stdout:
                        raise RuntimeError("C2 客户端验收未通过")
                    verify_server(log.read_text(encoding="utf-8"))
                except subprocess.TimeoutExpired as error:
                    print((error.stdout or b"").decode("utf-8", errors="replace"), end="")
                    raise RuntimeError("C2 客户端验收超时") from None
                finally:
                    if server.poll() is None:
                        server.terminate()
                    server.wait(timeout=5)
                    print(log.read_text(encoding="utf-8", errors="replace"), end="")


def verify_server(log):
    def records(prefix):
        return [json.loads(line.removeprefix(prefix)) for line in log.splitlines() if line.startswith(prefix)]

    pickup = records("C1_PICKUP_SERVER ")
    dropped = records("C2_CLOSE_AFTER_COMMIT ")
    a = [row for row in pickup if row["actor"] == "test_a"]
    b = [row for row in pickup if row["actor"] == "test_b"]
    if len(a) != 6 or len(b) != 6 or len(dropped) != 1 or log.splitlines().count("C2_CLOSE_BEFORE_COMMIT") != 1:
        raise RuntimeError("C2 资产日志次数不符")
    if (a[0]["result"].get("code") != "inventory_full" or any(row["inventory"] for row in a[:3])
            or a[3]["result"] != a[5]["result"] or a[4]["inventory"] != a[5]["inventory"]
            or b[0]["inventory"] or b[1]["result"] != dropped[0] or b[1]["result"] != b[2]["result"]
            or any(row["inventory"] != {dropped[0]["item_id"]: dropped[0]["quantity"]} for row in b[1:4])
            or b[4] != b[5] or b[4]["result"]["command_id"] != "7005"
            or b[4]["inventory"] != {dropped[0]["item_id"]: dropped[0]["quantity"] + b[4]["result"]["quantity"]}):
        raise RuntimeError("C2 断线、回放或资产数量不一致")
    print("C2 SERVER PASS: inventory and committed receipt verified across reconnect")


if __name__ == "__main__":
    main()
