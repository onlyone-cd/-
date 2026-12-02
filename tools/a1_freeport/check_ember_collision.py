"""在统一试玩的两个独立进程核对烬石首段的共用碰撞。"""

import argparse
import hashlib
import json
import subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path


REPORT_PREFIX = "EMBER_COLLISION "
ROLES = ("authority", "predicting_client")


def run_godot(engine, project, *args):
    return subprocess.run(
        [str(engine), "--headless", "--path", str(project), "--fixed-fps", "60", "--", *args],
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=60,
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot", type=Path)
    parser.add_argument("project", type=Path, help="含烬石碰撞加载入口的统一试玩运行目录")
    args = parser.parse_args()
    engine, project = args.godot.resolve(strict=True), args.project.resolve(strict=True)
    ember = Path(__file__).resolve().parents[1] / "ember_map"
    package = project / "ember_first_route_collision.scn"
    baked = run_godot(engine, ember, "--bake-ember-collision", str(package))
    if baked.returncode or "EMBER COLLISION BAKE PASS" not in baked.stdout or "ERROR:" in baked.stderr:
        raise RuntimeError(baked.stdout + baked.stderr)
    print(baked.stdout, end="", flush=True)
    digest = hashlib.sha256(package.read_bytes()).hexdigest()

    def run_probe(role, expected_digest):
        return run_godot(engine, project, "--ember-collision-check", role, str(package), expected_digest)

    reports = []
    with ThreadPoolExecutor(max_workers=len(ROLES)) as pool:
        probes = [pool.submit(run_probe, role, digest) for role in ROLES]
        for role, probe in zip(ROLES, probes):
            result = probe.result()
            lines = [line for line in result.stdout.splitlines() if line.startswith(REPORT_PREFIX)]
            if result.returncode or len(lines) != 1 or "ERROR:" in result.stderr:
                raise RuntimeError(result.stdout + result.stderr)
            report = json.loads(lines[0].removeprefix(REPORT_PREFIX))
            if report.pop("role") != role:
                raise RuntimeError(lines[0])
            reports.append((report.pop("pid"), report))
            print(lines[0], flush=True)

    left, right = reports
    if left[0] == right[0] or left[1] != right[1] or left[1]["sha256"] != digest:
        raise RuntimeError(f"双端碰撞结果不一致：{reports}")
    expected_sites = {"gate", "mine", "hunt", "tower", "smith"}
    expected_props = {"gate": 1, "smith_shop": 1, "teress_lantern_k01": 2,
                      "teress_rock_k03": 5, "teress_watchtower_01": 1}
    if set(left[1]["landmarks"]) != expected_sites or left[1]["props"] != expected_props:
        raise RuntimeError(f"首段落点或摆件核对不齐：{left[1]}")
    rejected = run_probe("stale_map", "0" * 64)
    if rejected.returncode != 1 or "烬石首段碰撞包摘要不符" not in rejected.stderr or REPORT_PREFIX in rejected.stdout:
        raise RuntimeError(rejected.stdout + rejected.stderr)
    print("EMBER DUAL COLLISION PASS", flush=True)


if __name__ == "__main__":
    main()
