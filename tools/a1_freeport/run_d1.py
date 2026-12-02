"""部署并验收 Ubuntu 上的《渊猎》内部样板。"""

import argparse
import contextlib
import hashlib
import json
import os
import secrets
import socket
import socketserver
import statistics
import subprocess
import sys
import threading
import time
from getpass import getpass
from pathlib import Path

import paramiko


REMOTE = "/opt/yuanlie-d1"
UNIT = "yuanlie-d1.service"
PORT = 38143
FILES = ("main.gd", "main.tscn", "project.godot", "reed_hunt.gd", "b0_socket_probe.gd", "b2_combat_probe.gd",
         "b2_hit_volumes.gd", "c1_reward_probe.gd", "c3_asset_store.gd", "shared_collision.json",
         "b2_combat_config.json", "c1_reward_config.json")


def remote(ssh, command, timeout=20):
    _, output, errors = ssh.exec_command(command, timeout=timeout)
    text = output.read().decode()
    error = errors.read().decode()
    if output.channel.recv_exit_status():
        raise RuntimeError(f"云机命令失败：{text}\n{error}")
    return text.strip()


def deploy(ssh, sftp, engine_zip, project, keys):
    remote(ssh, f"test ! -e {REMOTE} && install -d -m 755 {REMOTE}/app {REMOTE}/bin && install -d -m 700 {REMOTE}/state")
    sftp.put(str(engine_zip), f"{REMOTE}/bin/engine.zip")
    digest = hashlib.file_digest(engine_zip.open("rb"), "sha256").hexdigest()
    remote(ssh, f"echo '{digest}  {REMOTE}/bin/engine.zip' | sha256sum -c - && "
                f"unzip -p {REMOTE}/bin/engine.zip Godot_v4.7.2-stable_linux.x86_64 > {REMOTE}/bin/godot && "
                f"chmod 755 {REMOTE}/bin/godot && {REMOTE}/bin/godot --version")
    for name in FILES:
        sftp.put(str(project / name), f"{REMOTE}/app/{name}")
    root = Path(__file__).parent
    sftp.put(str(root / "yuanlie-d1.service"), f"{REMOTE}/yuanlie-d1.service")
    with sftp.file(f"{REMOTE}/state/test.env", "w") as output:
        output.write(f"YUANLIE_TEST_KEY_A={keys[0]}\nYUANLIE_TEST_KEY_B={keys[1]}\n")
    remote(ssh, f"chmod 600 {REMOTE}/state/test.env && chown nobody:nogroup {REMOTE}/state && "
                f"test ! -e /etc/systemd/system/{UNIT} && install -m 644 {REMOTE}/{UNIT} /etc/systemd/system/{UNIT} && "
                f"systemctl daemon-reload && systemctl enable --now {UNIT}")
    print("D1 DEPLOYED", flush=True)


@contextlib.contextmanager
def make_tunnel(ssh, remote_port=PORT):
    class Handler(socketserver.BaseRequestHandler):
        def handle(self):
            with ssh.get_transport().open_channel("direct-tcpip", ("127.0.0.1", remote_port), self.client_address) as channel:
                # 双向阻塞转发避免 Windows select 混用两类句柄和轮询延迟。
                def upstream():
                    try:
                        while data := self.request.recv(65536):
                            channel.sendall(data)
                    except OSError:
                        pass
                    finally:
                        channel.shutdown_write()

                threading.Thread(target=upstream, daemon=True).start()
                try:
                    while data := channel.recv(65536):
                        self.request.sendall(data)
                except OSError:
                    pass
                finally:
                    try:
                        self.request.shutdown(socket.SHUT_RDWR)
                    except OSError:
                        pass

    server = socketserver.ThreadingTCPServer(("127.0.0.1", 0), Handler)
    server.daemon_threads = True
    worker = threading.Thread(target=server.serve_forever, daemon=True)
    worker.start()
    try:
        yield server
    finally:
        server.shutdown()
        server.server_close()
        worker.join()


def percentile(values, p):
    return statistics.quantiles(values, n=100, method="inclusive")[p - 1] if len(values) > 1 else values[0]


def summarize(values):
    return {"samples": len(values), "p50": round(statistics.median(values), 2), "p95": round(percentile(values, 95), 2),
            "max": round(max(values), 2)}


def verify_saved_session(ssh, sftp, keys, godot, project, logs):
    state = logs / "state.json"
    sftp.get(f"{REMOTE}/state/assets.json", str(state))
    from check_c3_storage import verify_relogin
    with make_tunnel(ssh) as tunnel:
        verify_relogin([str(godot), "--headless", "--max-fps", "120", "--path", str(project)],
                       str(tunnel.server_address[1]), project, keys, state)


def verify(ssh, sftp, keys, godot, project, logs):
    deadline = time.monotonic() + 15
    while time.monotonic() < deadline:
        status = remote(ssh, f"systemctl is-active {UNIT}; ss -lntH '( sport = :{PORT} )'", timeout=8)
        if status.startswith("active\n") and f"127.0.0.1:{PORT}" in status:
            break
        time.sleep(0.5)
    else:
        raise RuntimeError(remote(ssh, f"journalctl -u {UNIT} -n 30 -o cat --no-pager"))
    before = remote(ssh, f"systemctl show {UNIT} -p MainPID -p CPUUsageNSec -p MemoryCurrent -p MemoryPeak")
    invocation = remote(ssh, f"systemctl show {UNIT} -p InvocationID --value")
    remote_log = logs / "server.log"
    started = time.monotonic()
    with make_tunnel(ssh) as tunnel, (logs / "clients.log").open("wb") as output:
        port = str(tunnel.server_address[1])
        env = dict(os.environ, YUANLIE_TEST_KEY_A=keys[0], YUANLIE_TEST_KEY_B=keys[1], PYTHONIOENCODING="utf-8")
        command = [sys.executable, "-X", "utf8", str(Path(__file__).with_name("check_b0_socket.py")), str(godot), str(project),
                   "--c1-tutorial", "--c1-shot", "--d1-port", port, "--d1-server-log", str(remote_log)]
        with subprocess.Popen(command, stdout=output, stderr=subprocess.STDOUT, env=env) as client:
            while client.poll() is None:
                snapshot = remote(ssh, f"journalctl _SYSTEMD_INVOCATION_ID={invocation} -o cat --no-pager", timeout=10)
                remote_log.write_text(snapshot, encoding="utf-8")
                time.sleep(1)
            if client.returncode:
                raise RuntimeError(f"D1 客户端退出 {client.returncode}，见 {logs / 'clients.log'}")
        sftp.get(f"{REMOTE}/state/assets.json", str(logs / "state.json"))
        from check_c3_storage import verify_relogin
        verify_relogin([str(godot), "--headless", "--max-fps", "120", "--path", str(project)], port, project, keys, logs / "state.json")
    after = remote(ssh, f"systemctl show {UNIT} -p MainPID -p CPUUsageNSec -p MemoryCurrent -p MemoryPeak")
    first, last = (dict(row.split("=", 1) for row in output.splitlines()) for output in (before, after))
    frames = [value for line in remote_log.read_text(encoding="utf-8").splitlines() if line.startswith("D1_SERVER_FRAME ")
              for value in json.loads(line.split(" ", 1)[1])]
    result = {"server_cpu_pct_one_core": round((int(last["CPUUsageNSec"]) - int(first["CPUUsageNSec"])) / 1e7 / (time.monotonic() - started), 2),
              "server_memory_mib": round(int(last["MemoryCurrent"]) / 2**20, 2),
              "server_peak_mib": round(int(last["MemoryPeak"]) / 2**20, 2), "server_frame_ms": summarize(frames)}
    result["clients"] = [{"actor": row["actor"], "rtt_ms": summarize(row["rtt_ms"]),
                          **({"frame_ms": summarize(row["frame_ms"])} if row["frame_ms"] else {})}
                         for line in (logs / "clients.log").read_text(encoding="utf-8").splitlines()
                         if line.startswith("D1_CLIENT_METRICS ") for row in [json.loads(line.split(" ", 1)[1])]]
    if len(result["clients"]) != 2:
        raise RuntimeError("缺少两个客户端的 D1 计时记录")
    (logs / "metrics.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
    print("D1 PASS", json.dumps(result), flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("host")
    parser.add_argument("godot", type=Path)
    parser.add_argument("project", type=Path)
    parser.add_argument("engine_zip", type=Path)
    parser.add_argument("logs", type=Path)
    parser.add_argument("--verify-restart", action="store_true", help="重启已部署的独立测试服务并验证原存档")
    parser.add_argument("--retry-deployment", action="store_true", help="保留前一轮专项存档和日志后更新服务端脚本，重新验收")
    parser.add_argument("--update-script", action="store_true", help="重启验证前更新服务端脚本，保留已有存档")
    args = parser.parse_args()
    args.logs.mkdir(parents=True, exist_ok=True)
    with paramiko.SSHClient() as ssh:
        ssh.load_host_keys(str(Path.home() / ".ssh" / "known_hosts"))
        ssh.connect(args.host, username="root", password=getpass("SSH password: "), allow_agent=False,
                    look_for_keys=False, timeout=8, auth_timeout=8)
        ssh.get_transport().set_keepalive(15)
        with ssh.open_sftp() as sftp:
            if args.retry_deployment:
                archive = f"{REMOTE}/archive-{int(time.time())}"
                remote(ssh, f"systemctl stop {UNIT} && install -d -m 700 {archive}")
                remote(ssh, f"for file in {REMOTE}/state/assets.json {REMOTE}/state/assets.json.backup; do "
                            f"if test -f \"$file\"; then mv \"$file\" {archive}/; fi; done")
                sftp.put(str(args.project.resolve() / "b0_socket_probe.gd"), f"{REMOTE}/app/b0_socket_probe.gd")
                with sftp.file(f"{REMOTE}/state/test.env", "r") as input_file:
                    values = dict(line.strip().split("=", 1) for line in input_file.read().decode().splitlines())
                keys = [values["YUANLIE_TEST_KEY_A"], values["YUANLIE_TEST_KEY_B"]]
                remote(ssh, f"systemctl start {UNIT}")
                verify(ssh, sftp, keys, args.godot.resolve(), args.project.resolve(), args.logs.resolve())
                return
            if args.verify_restart:
                with sftp.file(f"{REMOTE}/state/test.env", "r") as input_file:
                    values = dict(line.strip().split("=", 1) for line in input_file.read().decode().splitlines())
                keys = [values["YUANLIE_TEST_KEY_A"], values["YUANLIE_TEST_KEY_B"]]
                if args.update_script:
                    sftp.put(str(args.project.resolve() / "b0_socket_probe.gd"), f"{REMOTE}/app/b0_socket_probe.gd.next")
                    remote(ssh, f"mv {REMOTE}/app/b0_socket_probe.gd.next {REMOTE}/app/b0_socket_probe.gd")
                remote(ssh, f"test -s {REMOTE}/state/assets.json && systemctl restart {UNIT}")
                deadline = time.monotonic() + 12
                while time.monotonic() < deadline:
                    status = remote(ssh, f"ss -lntH '( sport = :{PORT} )'")
                    if f"127.0.0.1:{PORT}" in status:
                        break
                    time.sleep(0.3)
                else:
                    raise RuntimeError("云端重启后未监听")
                verify_saved_session(ssh, sftp, keys, args.godot.resolve(), args.project.resolve(), args.logs.resolve())
                print(remote(ssh, f"{REMOTE}/bin/godot --version; systemctl is-enabled {UNIT}; systemctl is-active {UNIT}; "
                                  f"journalctl -u {UNIT} -n 100 -o cat --no-pager | grep '^C3_SAVE_LOAD' | tail -1; "
                                  "free -m | head -2"))
                print("D1 RESTART PASS")
                return
            keys = [secrets.token_hex(24) for _ in range(2)]
            deploy(ssh, sftp, args.engine_zip.resolve(), args.project.resolve(), keys)
            verify(ssh, sftp, keys, args.godot.resolve(), args.project.resolve(), args.logs.resolve())


if __name__ == "__main__":
    main()
