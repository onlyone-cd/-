"""在三个独立 Godot 进程中核对 B0 候选碰撞数据。"""

import argparse
import hashlib
import json
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path


REPORT_PREFIX = "B0_COLLISION "
ROLES = ("server_probe", "client_a_probe", "client_b_probe")


def run_probe(engine, project, role, bundle, expected_digest):
    return subprocess.run(
        [str(engine), "--headless", "--path", str(project), "--fixed-fps", "60", "--quit-after", "180",
         "--", "--b0-check-collision", role, str(bundle), expected_digest],
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=30,
    )


def verify_rejections(engine, project, packed):
    baseline = packed["sha256"]
    original = json.loads(packed["payload"])
    with tempfile.TemporaryDirectory(prefix="b0_collision_", dir=project) as temporary:
        for name, expected_error in (
            ("damaged", "A1 共用碰撞包校验失败"),
            ("unsupported_schema", "A1 共用碰撞包版本不符"),
            ("stale_map", "B0 共用碰撞包与指定地图基线不符"),
        ):
            case = dict(packed)
            if name == "damaged":
                case["sha256"] = "0" * 64
            else:
                payload = dict(original)
                if name == "unsupported_schema":
                    payload["schema"] = original["schema"] + 1
                else:
                    # 构造格式和校验均有效的另一份地图数据。
                    terrain = dict(original["terrain"])
                    terrain["heights"] = original["terrain"]["heights"].copy()
                    terrain["heights"][0] += 0.125
                    payload["terrain"] = terrain
                case["payload"] = json.dumps(payload, ensure_ascii=False, separators=(",", ":"))
                case["sha256"] = hashlib.sha256(case["payload"].encode("utf-8")).hexdigest()
            fixture = Path(temporary) / f"{name}.json"
            fixture.write_text(json.dumps(case), encoding="utf-8")
            result = run_probe(engine, project, name, fixture, baseline)
            if result.returncode != 1 or expected_error not in result.stderr or REPORT_PREFIX in result.stdout:
                raise RuntimeError(f"{name} 未按预期拒载\n{result.stdout}\n{result.stderr}")
            print(f"B0 REJECT {name}: {expected_error}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot", type=Path)
    parser.add_argument("project", type=Path)
    args = parser.parse_args()
    engine, project = args.godot.resolve(strict=True), args.project.resolve(strict=True)
    bundle = (project / "shared_collision.json").resolve(strict=True)
    packed = json.loads(bundle.read_bytes())
    with ThreadPoolExecutor(max_workers=len(ROLES)) as pool:
        futures = [pool.submit(run_probe, engine, project, role, bundle, packed["sha256"]) for role in ROLES]
        results = [future.result() for future in futures]

    reports = []
    for role, result in zip(ROLES, results):
        lines = [line.removeprefix(REPORT_PREFIX) for line in result.stdout.splitlines()
                 if line.startswith(REPORT_PREFIX)]
        if result.returncode != 0 or len(lines) != 1:
            raise RuntimeError(f"{role} 预检失败 ({result.returncode})\n{result.stdout}\n{result.stderr}")
        report = json.loads(lines[0])
        if report["role"] != role:
            raise RuntimeError(f"进程标签与启动参数不符：{report}")
        reports.append(report)
        print(REPORT_PREFIX + lines[0], flush=True)

    if len({report["pid"] for report in reports}) != len(ROLES):
        raise RuntimeError("碰撞预检未在三个独立进程完成")
    fields = ("schema", "sha256", "zone_id", "field_id", "landmarks")
    baseline = tuple(reports[0][field] for field in fields)
    if any(tuple(report[field] for field in fields) != baseline for report in reports[1:]):
        raise RuntimeError("三个进程的碰撞基线不一致")

    verify_rejections(engine, project, packed)
    print("B0 PASS: three distinct processes agreed; three incompatible bundles rejected before mount", flush=True)


if __name__ == "__main__":
    main()
