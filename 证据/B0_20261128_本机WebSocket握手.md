# 2026-11-28 B0 本机 WebSocket 握手

Godot 4.7.2。样板仅监听 `127.0.0.1`，独立服务端和两个 Godot 无界面客户端实际通过 WebSocket 连接。另启动两个客户端分别验证网络拒绝。样板使用 JSON 1.0、厘米整数坐标、5 秒心跳和 15 秒超时配置。正式规范待冻结。

- 服务端下发两个不同测试身份，客户端收到包含两人的名单，并分别收到心跳回复。
- 两端在握手中核对碰撞包 SHA-256、`Z_0003`、`F_0003_01` 和测试位置 `(9575, 2023, 3437)` 厘米。
- 不同协议版本和不同碰撞摘要分别收到 `protocol_mismatch` 与 `map_mismatch`，无欢迎消息。
- 握手套件连续两次通过。三进程碰撞预检、三类坏包拒载及 A1 完整往返均通过。15 秒超时仅配置，本轮未做单独断线超时测试。移动同步属于 B1。

握手曾因 JSON 数值数组的类型差异及过早关闭拒绝连接出错。切换到双侧消息日志后，按坐标轴核对数值，并留出发送错误文本帧的轮询，再发送 WebSocket 关闭帧。

```powershell
$p = 'D:\分光剑影\.local\raiderz_conversion\a1_map'
$gd = 'D:\Godot\Godot_v4.7.2-stable_win64_console.exe'
Copy-Item -LiteralPath 'tools/a1_freeport/main.gd','tools/a1_freeport/b0_socket_probe.gd' -Destination $p
python -X utf8 tools/a1_freeport/check_b0_socket.py $gd $p
python -X utf8 tools/a1_freeport/check_collision_processes.py $gd $p
& $gd --headless --path $p --fixed-fps 60 --quit-after 6500 -- --a1-test-shared-collision
```
