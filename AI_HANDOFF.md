# 分光剑影 · 项目交接说明

> 给接手这个项目的 AI 或新同事看的。先读完这一页，再动代码。

## 一、这是什么

2D 等距（斜 45° 俯视）武侠动作 RPG 原型。单机、无联网。核心卖点是"12 部位装备 + 词条 + 套装取舍"的搭配深度，以及偏硬派的刀剑手感。

- 引擎：**Godot 4.7.2 stable**（GDScript，无 C#）
- 程序位置：`D:\Godot\Godot_v4.7.2-stable_win64.exe`（绿色版，已从 C 盘移出）
- 工程位置：`D:\分光剑影\godot\`
- 分辨率基准：1440×810，缩放模式 canvas_items

## 二、怎么跑

```
双击 D:\分光剑影\启动游戏.bat            # 直接进游戏
双击 C:\Users\PC\Desktop\分光剑影.bat    # 同上，桌面版
```

编辑器路线：开 Godot → 导入 → 选 `D:\分光剑影\godot\project.godot` → F5。

**命令行（CI/自查都靠它，不需要人看窗口）：**

```bat
set GD=D:\Godot\Godot_v4.7.2-stable_win64_console.exe

rem 冒烟测试：29 项，唯一准入门槛
"%GD%" --path "D:\分光剑影\godot" --headless -- --test

rem 截图（--at=x,y 把角色传送到该坐标）
"%GD%" --path "D:\分光剑影\godot" -- --shot --at=2688,3320

rem 帧时间采样（6 秒）
"%GD%" --path "D:\分光剑影\godot" -- --perf --at=3400,3400

rem 改了 png 素材后必须重导一次
"%GD%" --headless --path "D:\分光剑影\godot" --import
```

截图落在 `godot/_shot.png`。改完代码**必须跑一次 `--test`**，29 项全过才算完成。

## 三、调试参数

| 参数 | 作用 |
|---|---|
| `--test` | 冒烟测试 29 项（碰撞、地形、攻击、掉落、背包、UI 数据…） |
| `--shot` | 截图后退出 |
| `--at=x,y` | 把玩家传送到世界坐标 |
| `--bag` | 直接打开背包截图 |
| `--nohud` | 藏掉 HUD，只看世界 |
| `--lineup` | 把各种怪排成一排，检查素材比例/画风 |
| `--perf` | 6 秒帧采样，打印 avg / P95 |
| `--diag` / `--diag2` | 碰撞、相机、玩家屏幕坐标诊断 |
| `--world=woods` / `cave` | 开局直接进指定地图 |
| `--gtile=w,h` `--stile=w,h` `--block=N` `--gdebug` | 地面着色器调参（看石板/草地周期） |

## 四、目录结构

```
godot/
├── main.gd / main.tscn      入口：注册 → 加载场景 → 解析调试参数
├── autoload/
│   ├── game_data.gd         气血/元气/境界/钱/背包，跨场景不丢
│   ├── scene_manager.gd     地图切换与淡入淡出
│   └── sfx.gd               程序化音效（代码合成，无音频文件）
├── core/
│   ├── cfg.gd               所有常量：格尺寸、配色、字体、世界尺寸
│   ├── terrain.gd           地形生成（噪声草皮、挖路、填圆）
│   ├── terrain_layer.gd     地面渲染（编码成小图喂着色器）
│   ├── world_base.gd        世界基类：碰撞网格、道具/建筑/NPC 摆放、移动检测
│   ├── prop_node.gd         道具：贴图表 kind→png，无图回落矢量画
│   ├── building_node.gd     建筑：贴图等比缩放到目标宽，底边贴地
│   ├── human_draw.gd        人物绘制（骨骼式矢量，含剑挥动画）
│   ├── unit_sprites.gd      立绘图注册表（SIZES/SKIN/ANIM）
│   └── smoke_test.gd        29 项冒烟测试
├── shaders/ground.gdshader  地面：Voronoi 石板 + 程序化草地 + 洞窟岩石分支
├── actors/                  player.gd / mob.gd / npc.gd
├── scenes/                  village.gd / woods.gd / cave.gd（都是代码生成，非 tscn 拼装）
├── ui/hud.gd                血条、小地图、技能栏、背包、飘字、提示
├── data/mobs.gd             怪物表（11 种 + 头目）
├── assets/props/            28 张场景贴图
├── assets/units/            仅 player.png、boar.png 两张水墨立绘
└── tools/                   切图、拼图、诊断、性能探针等离线脚本
```

顶层还有：
- `分光剑影_策划书_v1.2.md` —— **最新策划书，改玩法前必读**
- `mud/` —— 装备数值验证台（纯 JS，跑 `node mud/sim/validate.mjs`），12 部位/16 词条/6 套装的数值就靠它校准的
- `素材盘点清单.md` —— 素材可用量统计

## 五、已经做完的

- 世界：村庄 / 野外 / 洞窟三张图，代码生成地形，GPU 着色器画地面，走出边界自动切图
- 移动：WASD + 点地走路 + 碰撞（691 个碰撞体走 128px 空间网格）+ 空格翻滚
- 战斗：左键点怪自动追击、扇形判定、暴击飘字、怪物受击硬直/击退/死亡
- 怪物：11 种 + 头目，名字 + Lv 常驻显示，伤害飘字，掉落进背包
- UI：气血/元气、小地图、4 格技能栏（丹药/重击/翻滚/打坐）、B 键 6×4 背包
- 素材：28 张场景贴图已接入（建筑/植被/器物），贴图缺失自动回落矢量画

## 六、还没做的（策划书里排好队的）

1. 战斗公式按策划书 §7 对齐（属性汇总顺序、命中、基础伤害、暴击、攻速天花板）
2. 妖兽四档层级 + 道则克制（§5，1~8 阶）
3. 装备系统扩到 12 部位 + 词条硬上限（§6）—— 数值已在 `mud/` 验证过，照抄即可
4. 角色与怪物立绘缺口：素材库里只有 2 张水墨立绘，其余 10 种怪是矢量画的，风格不齐

## 七、血泪坑（照做能省几小时）

1. **改/加 png 之后必须 `--import`**。否则 `ResourceLoader.exists()` 返回 false（贴图直接不画），或旧 ctex 缓存不刷新（改了图游戏里还是旧的）。
2. **canvas_item 着色器的 fragment 不能写 `return`**，只能 if/else 分支。
3. **`sin(dot())` 类哈希在整数格点上伪相关**，会造成地面"左冷右暖"的整片色差。换 Dave Hoskins 无 sine 哈希。
4. **`Camera2D.position_smoothing_enabled` + limit 会把镜头钉死在世界角落**。角色一旦瞬移（切场景、`--at` 传送），`get_screen_center_position()` 就是错值，而 `cam.global_position` 看着正常。别开平滑，或用 `get_screen_center_position()` 诊断。
5. **每帧 `draw_string` 是性能杀手**：40 只怪 × 6 次描边 = 240 次/帧，60fps 直接掉到 43fps。必须做视口剔除。
6. **Windows 批处理必须 GBK 编码 + CRLF 换行**，否则中文 cmd 满屏乱码，`%~dp0` 会被吃成 `~dp0`，窗口一闪就关。启动器一律纯 ASCII 提示。
7. **素材切图会串格**：源图一格里有"竹子 + 石碑"，按 alpha 连通域切会把两个物件切进同一张图，右侧被画布边界切掉。切完要用拼图逐张验。
8. **道具必须上报碰撞**，否则满地图穿模；但建筑地基矩形不能按贴图全宽算（会变成空气墙堵门），当前取 0.62w 宽 / 0.36h 深。

## 八、素材与授权

`D:\下载\素材\` 下 10,506 张 PNG：小钻风等距摆件（已切片到 `D:\wb_asset_lab\slices\isometric\`）、一念逍遥图标（8,220 张 128×128）、res UI 包、古建筑写实包。

**全部来自淘宝素材包或游戏解包，仅限本地原型/演示。上线前必须整体替换为有版权来源的美术。**
