"""启动独立云端试玩服务，或以受限身份打开 Windows 客户端。"""

import argparse
import json
import os
import secrets
import subprocess
import tempfile
import time
from getpass import getpass
from pathlib import Path

import paramiko

from run_d1 import FILES, make_tunnel, remote


HOST = "120.24.172.139"
ROOT = "/opt/yuanlie-play"
UNIT = "yuanlie-play.service"
ACCOUNT = "yuanlie-tunnel"
PORT = 38144
ROLE_NAMES = ("test_a", "test_b")


def connect(host, **auth):
    client = paramiko.SSHClient()
    client.load_host_keys(str(Path.home() / ".ssh" / "known_hosts"))
    try:
        client.connect(host, allow_agent=False, look_for_keys=False, timeout=10, auth_timeout=10, **auth)
    except Exception:
        client.close()
        raise
    client.get_transport().set_keepalive(10)
    return client


def install(args):
    with connect(args.host, username="root", password=getpass("Ubuntu SSH password: ")) as ssh:
        if args.refresh:
            with ssh.open_sftp() as sftp:
                for name in FILES:
                    sftp.put(str(args.project / name), f"{ROOT}/app/{name}.next")
            for name in FILES:
                remote(ssh, f"mv {ROOT}/app/{name}.next {ROOT}/app/{name}")
            remote(ssh, f"systemctl restart {UNIT}")
            return
        remote(ssh, f"test -x /opt/yuanlie-d1/bin/godot && test ! -e {ROOT} && "
                    f"test ! -e /etc/systemd/system/{UNIT} && ! getent passwd {ACCOUNT} && "
                    f"test -z \"$(ss -lntH '( sport = :{PORT} )')\"")
        keys = {actor: secrets.token_hex(24) for actor in ROLE_NAMES}
        args.private.mkdir(parents=True, exist_ok=True)
        keyfile = args.private / "tunnel_ed25519"
        if not keyfile.exists():
            subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", str(keyfile)], check=True)
        pubkey = keyfile.with_suffix(".pub").read_text(encoding="ascii").strip()
        restricted = f'restrict,port-forwarding,permitopen="127.0.0.1:{PORT}",command="/bin/false" {pubkey}\n'
        remote(ssh, f"install -d -m 755 {ROOT}/app && install -d -m 700 {ROOT}/private && "
                    f"useradd --system --create-home --home-dir {ROOT}/tunnel --shell /usr/sbin/nologin {ACCOUNT} && "
                    f"install -d -m 700 -o {ACCOUNT} -g {ACCOUNT} {ROOT}/tunnel/.ssh")
        with ssh.open_sftp() as sftp:
            for name in FILES:
                sftp.put(str(args.project / name), f"{ROOT}/app/{name}")
            sftp.put(str(Path(__file__).with_name(UNIT)), f"{ROOT}/{UNIT}")
            with sftp.file(f"{ROOT}/private/roles.env", "w") as output:
                output.write(f'YUANLIE_TEST_KEY_A={keys["test_a"]}\nYUANLIE_TEST_KEY_B={keys["test_b"]}\n')
            with sftp.file(f"{ROOT}/tunnel/.ssh/authorized_keys", "w") as output:
                output.write(restricted)
        remote(ssh, f"chmod 600 {ROOT}/private/roles.env {ROOT}/tunnel/.ssh/authorized_keys && "
                    f"chown {ACCOUNT}:{ACCOUNT} {ROOT}/tunnel/.ssh/authorized_keys && "
                    f"install -m 644 {ROOT}/{UNIT} /etc/systemd/system/{UNIT} && systemctl daemon-reload && "
                    f"systemctl enable --now {UNIT}")
        (args.private / "roles.json").write_text(json.dumps(keys), encoding="utf-8")
        print(remote(ssh, f"systemctl is-active {UNIT}; systemctl is-active yuanlie-d1.service; ss -lntH '( sport = :{PORT} )'"))


def restore_fresh(args):
    with connect(args.host, username="root", password=getpass("Ubuntu SSH password: ")) as ssh:
        archive = f"{ROOT}/private/verified-{time.time_ns()}"
        remote(ssh, f"systemctl stop {UNIT} && install -d -m 700 {archive} && "
                    f"if test -f /var/lib/yuanlie-play/assets.json; then "
                    f"mv /var/lib/yuanlie-play/assets.json /var/lib/yuanlie-play/assets.json.backup {archive}/; "
                    f"fi && systemctl start {UNIT}")
        print("云端验收存档已归档，手动试玩为新会话。")


def launch(args):
    keys = json.loads((args.private / "roles.json").read_text(encoding="utf-8"))
    roles = [args.role] if args.role else list(ROLE_NAMES)
    base = [str(args.godot.resolve(strict=True)), "--path", str(args.project.resolve(strict=True)), "--max-fps", "90"]
    with connect(args.host, username=ACCOUNT, key_filename=str(args.private / "tunnel_ed25519")) as ssh, \
            make_tunnel(ssh, PORT) as tunnel, tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as temp:
        address = f"ws://127.0.0.1:{tunnel.server_address[1]}"
        children = []
        try:
            for index, actor in enumerate(roles):
                window = ["--position", "10,45" if index == 0 else "680,45", "--resolution", "670x600"]
                if args.check or args.connect_check:
                    window = [] if index == 0 else ["--headless"]
                command = base + window + ["--", "--play-client", address]
                if args.check:
                    command.append("--play-check")
                if args.connect_check:
                    command.append("--play-connect-check")
                log = Path(temp) / f"{actor}.log"
                with log.open("wb") as output:
                    children.append((actor, log, subprocess.Popen(command, env=dict(os.environ, YUANLIE_PLAY_KEY=keys[actor]),
                                                                  stdout=output, stderr=subprocess.STDOUT)))
            if not args.check and not args.connect_check:
                print("云端试玩已打开，关闭窗口结束连接。", flush=True)
            for actor, log, child in children:
                code = child.wait(timeout=145 if args.check else 20 if args.connect_check else None)
                result = log.read_text(encoding="utf-8", errors="replace")
                print(result, end="")
                marker = "PLAYABLE PASS" if args.check else "PLAYABLE CONNECT PASS" if args.connect_check else ""
                if code or (marker and (f"{marker} {actor}" not in result or "SCRIPT ERROR" in result)):
                    raise RuntimeError(f"云端试玩未通过：{actor}，退出码 {code}")
            if args.check:
                print("CLOUD PLAYABLE BOTH PASS", flush=True)
            if args.connect_check:
                print("CLOUD PLAYABLE FRESH CONNECT PASS", flush=True)
        finally:
            for _, _, child in children:
                if child.poll() is None:
                    child.terminate()
                    child.wait(timeout=5)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot", type=Path)
    parser.add_argument("project", type=Path)
    parser.add_argument("private", type=Path)
    parser.add_argument("--host", default=HOST)
    parser.add_argument("--install", action="store_true")
    parser.add_argument("--refresh", action="store_true")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--connect-check", action="store_true")
    parser.add_argument("--fresh", action="store_true")
    parser.add_argument("--role", choices=ROLE_NAMES)
    args = parser.parse_args()
    if sum((args.install, args.refresh, args.fresh, args.check, args.connect_check)) > 1:
        parser.error("请选择一种运行模式")
    if args.install or args.refresh:
        install(args)
    elif args.fresh:
        restore_fresh(args)
    else:
        launch(args)


if __name__ == "__main__":
    main()
