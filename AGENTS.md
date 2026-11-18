# AGENTS.md — 分光剑影

给 Codex / 其他编码 Agent 的项目说明。**动手前先读完，改完代码必须跑测试。**

## 项目是什么

2D 等距（斜 45° 俯视）武侠动作 RPG 原型，Godot 4.7.2 + GDScript，单机无联网。
核心是"12 部位装备 + 词条 + 套装取舍"的搭配深度，和偏硬派的刀剑手感。

- 引擎：`D:\Godot\Godot_v4.7.2-stable_win64_console.exe`（绿色版，已装在 D 盘）
- 工程：`D:\分光剑影\godot\`（**注意是中文路径，命令里一定要加引号**）
- 基准分辨率 1440×810；窗口缩放 canvas_items
- 策划书：`分光剑影_策划书_v1.2.md`（改玩法前必读，以它为准）

## 铁律

1. **任何代码改动后必须跑冒烟测试，29 项全过才算完成**：

```powershell
& "D:\Godot\Godot_v4.7.2-stable_win64_console.exe" --path "D:\分光剑影\godot" --headless -- --test
```

看到 `=== RESULT: 29 passed, 0 failed ===` 才能交付。测试挂了你改的东西就是错的，别解释成"偶发"。

2. **改动涉及视觉/布局时，截图自己看一眼**，不要只看代码：

```powershell
& "D:\Godot\Godot_v4.7.2-stable_win64_console.exe" --path "D:\分光剑影\godot" -- --shot --at=2688,3320
```

截图落在 `godot\_shot.png`，用图片工具读它。`--bag` 直接开背包截图，`--nohud` 只留世界。

3. **新增/替换 png 后必须重新导入**，否则贴图不显示或还是旧图：

```powershell
& "D:\Godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "D:\分光剑影\godot" --import
```

4. **不要动 `mud/` 的数值模型**。那是用 30 万次模拟校准出来的（12 部位/16 词条/6 套装），
   改之前先跑 `node mud/sim/validate.mjs` 看原结论，改完必须重跑并对比 TTK / 凑套周期。

5. **中文回复，注释写中文**。GDScript 用 Tab 缩进（Godot 官方风格），函数 snake_case。

## 常用命令

```powershell
$GD = "D:\Godot\Godot_v4.7.2-stable_win64_console.exe"
$PRJ = "D:\分光剑影\godot"

& $GD --path $PRJ --headless -- --test            # 29 项冒烟，门槛
& $GD --path $PRJ -- --shot --at=2688,3320        # 截图（村庄）
& $GD --path $PRJ -- --shot --at=3900,3100        # 截图（野外有怪）
& $GD --path $PRJ -- --perf --at=3400,3400        # 6 秒帧采样，看 avg/P95
& $GD --path $PRJ -- --diag                       # 碰撞/攻击诊断
& $GD --path $PRJ -- --bag --at=2688,3320         # 背包界面截图
& $GD --path $PRJ -- --lineup --at=2688,3600      # 怪物排队，验素材比例
```

其他参数：`--at=x,y` 传送 / `--world=woods|cave` 指定开局地图 / `--nohud` 藏 HUD /
`--gdebug` `--gtile=w,h` `--block=N` 调地面着色器。

## 代码地图

```
godot/
├── main.gd              入口，解析调试参数
├── autoload/game_data.gd    气血/元气/境界/钱/背包（跨场景）
├── autoload/scene_manager.gd 地图切换
├── autoload/sfx.gd          程序化音效（代码合成，无音频文件）
├── core/cfg.gd              所有常量：格尺寸、配色、字体
├── core/terrain.gd          地形生成
├── core/terrain_layer.gd    地面渲染（地形编码成小图喂着色器）
├── core/world_base.gd       碰撞网格、道具/建筑/NPC 摆放、move_with_collide
├── core/prop_node.gd        道具：PROP_TEX 表 kind→png，无图回落矢量画
├── core/building_node.gd    建筑贴图等比缩放、底边贴地
├── core/human_draw.gd       人物骨骼式矢量绘制（含挥剑）
├── core/unit_sprites.gd     立绘注册表 SIZES / SKIN
├── core/smoke_test.gd       29 项冒烟测试 ← 改代码先看这里
├── shaders/ground.gdshader  Voronoi 石板 + 程序化草地 + 洞窟岩石
├── actors/                  player.gd / mob.gd / npc.gd
├── scenes/                  village / woods / cave（代码生成，不是 tscn 拼的）
├── ui/hud.gd                血条、小地图、技能栏、背包、飘字
├── data/mobs.gd             怪物表
└── assets/                  props 28 张贴图；units 只有 player/boar 两张立绘
```

## 已知坑（踩过的，别再踩）

1. `canvas_item` 着色器的 fragment **不能写 `return`**，只能 if/else。
2. `sin(dot())` 类哈希在整数格点上伪相关 → 地面会出现"左冷右暖"整片色差。用 Dave Hoskins 的无 sine 哈希。
3. `Camera2D.position_smoothing_enabled` 配 limit 会把镜头**钉死在世界角落**；角色瞬移后 `cam.global_position` 看着正常但 `get_screen_center_position()` 是错的。当前已关平滑，别再加回来。
4. **每帧 `draw_string` 是性能杀手**（40 只怪 × 6 次描边 = 240 次/帧，60fps 掉到 43fps）。画文字前必须做视口剔除。
5. Windows 批处理必须 **GBK 编码 + CRLF 换行**，否则中文 cmd 乱码、`%~dp0` 被吃。启动器只用 ASCII 提示。
6. 素材切图会串格：源图一格里有"竹子+石碑"，按 alpha 连通域切会把两者切进同一张图。切完要用拼图逐张验（`D:\wb_asset_lab\backup_props` 是原图备份）。
7. 建筑碰撞矩形不能按贴图全宽算（会变成堵门的空气墙），当前取 **0.62w 宽 / 0.36h 深**。
8. 树竹**不能立在建筑地基上**（会把门堵死，`_place_props` 里已做跳过）。

## 素材与授权红线

`D:\下载\素材\` 10,506 张 PNG，全部来自淘宝素材包或游戏解包，**仅限本地原型/演示**。
不要把素材提交到公开仓库，不要用于任何对外发布的版本；上线前必须整体替换为有版权来源的美术。

## 接下来要做的（策划书顺序）

1. 战斗公式对齐策划书 §7（属性汇总顺序、命中、基础伤害、暴击、攻速天花板 1.5/2.17）
2. 妖兽四档层级 + 道则克制（§5，1~8 阶）
3. 装备扩到 12 部位 + 词条硬上限（§6），数值直接抄 `mud/` 的校准结果
4. 立绘缺口：11 种怪只有 2 张水墨立绘，其余是矢量画的，风格不齐

更细的交接背景见 `AI_HANDOFF.md`。
