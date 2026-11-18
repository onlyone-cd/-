# 分光剑影 · Godot 工程

从 Web Canvas 原型（`../proto/index.html`，3945 行单文件）迁移而来的 Godot 4.7 项目。
**布局与玩法一致，但架构换了**——原来是一张图，现在是 N 张图。

---

## 一、怎么打开

本机 Godot 4.7.2 在 `D:\Godot\`（绿色版，双击 `Godot_v4.7.2-stable_win64.exe` 即开）。

**双击打开：**
1. 启动 Godot
2. 点「导入」→ 选 `D:\分光剑影\godot\project.godot`
3. 按 F5 运行

**命令行打开（不弹编辑器直接跑）：**
```bat
"D:\Godot\Godot_v4.7.2-stable_win64.exe" --path "D:\分光剑影\godot"
```

**操作：** WASD / 方向键移动　左键点地走路　右键挥击　空格翻滚　**E 交谈 / 进出洞口**　F11 全屏

---

## 二、目录结构

```
godot/
├── project.godot            工程配置（autoload、窗口、渲染）
├── main.tscn / main.gd      入口：注册容器 → 加载首图
├── autoload/
│   ├── game_data.gd         玩家数据（气血/元气/境界/钱），跨场景不丢
│   ├── scene_manager.gd     场景管理器 ← 本次重构的核心
│   └── sfx.gd               程序化音效（代码合成 WAV，无音频文件）
├── core/
│   ├── cfg.gd               全部常量：格尺寸、配色、字体
│   ├── terrain.gd           地形生成（噪声草皮 / 挖路 / 填圆）
│   ├── terrain_layer.gd     地形绘制（视锥裁剪 + 纹理叠加）
│   ├── world_base.gd        世界基类：道具/建筑/NPC/碰撞/刷怪
│   ├── prop_node.gd         竹 / 松 / 石 / 灯笼 / 井 / 洞口
│   ├── building_node.gd     中式建筑（凹曲面屋顶 + 翘角 + 鸱吻 + 台基）
│   ├── npc_node.gd          村民
│   ├── human_draw.gd        人形绘制（玩家/NPC/人形怪共用一套骨架）
│   ├── unit_sprites.gd      角色美术图 ← 有图用图，没图回退矢量画
│   └── smoke_test.gd        冒烟测试（29 项）
├── data/mobs.gd             12 种怪物数据表 + 配色
├── actors/
│   ├── player.gd            移动 / 碰撞滑动 / 挥击 / 翻滚
│   └── mob.gd               怪物状态机 + 四足/蛇形绘制
├── scenes/
│   ├── village.tscn/.gd     青石村（140×120，6 建筑，5 NPC，5 刷怪环）
│   └── cave.tscn/.gd        黑风洞（70×56，暗环境，寨主镇底）
└── ui/hud.gd                血条 / 元气 / 境界 / 小地图 / 飘字
```

---

## 三、加一张新地图要几步

这是这次重构要解决的唯一问题。以前加第二张图 = 重写整个文件。现在：

1. **新建 `scenes/yourmap.gd`**，继承 `WorldBase`，在 `configure()` 里填数据：
   ```gdscript
   extends WorldBase
   func configure() -> void:
       world_id = "yourmap"
       map_w = 90; map_h = 70            # 尺寸随便定，不必是 140×120
       has_village = false                # 有村庄安全区吗
       fence_on = false                   # 有寨栅栏吗
       ambient_dark = true                # 是洞里吗（影响灯笼光晕强度）
       terrain = Terrain.new(map_w, map_h, 45, 35, 10)
       terrain.build()                    # 或者 fill_all + disc 自己画
       entry_points = { "default": Vector2(2000, 1600) }
       exits = [{"pos": ..., "to": "village", "entry": "cave",
                 "name": "洞口", "radius": 80.0}]
       spawn_rings = [{"center": ..., "r0": 300.0, "r1": 800.0,
                       "n": 10, "keys": ["bandit", "rogue"]}]
   ```
2. **建 `scenes/yourmap.tscn`**：根节点 Node2D 挂这个脚本，加一个 Player 子节点（挂 `player.gd`）。
3. **在 `autoload/scene_manager.gd` 的 `WORLDS` 里登记一行**：
   ```gdscript
   "yourmap": "res://scenes/yourmap.tscn",
   ```

完事。碰撞、绘制、刷怪、相机、HUD、切场景全自动。城池、秘境、副本都走这条路。

---

## 四、当前状态

**已通（29 项自动化测试全过）**
- 场景管理器：village ⇄ cave 实测双向切换，玩家数据不丢
- 地形程序生成 + 纹理叠加 + 视锥裁剪（一屏约 400 格）
- 碰撞：建筑矩形 / NPC 圆 / 栅栏环带（留 4 个门洞），分轴滑墙
- 玩家：双操作（WASD + 点地）、挥击三段判定、翻滚、受击无敌帧
- 怪物：12 种，state 机 idle→chase→attack→stagger→dead，掉落铜钱+元气
- 中式建筑（凹曲面屋顶、翘角、鸱吻、台基、匾额）
- 小地图、血条、元气条、境界、飘字
- 程序化音效（挥击/命中/受伤/铜钱/突破）

**未做（按优先级）**
1. 战斗手感细化：目前只有轻击，没有重击/格挡/闪避取消后摇
2. 武学技能：数据在原型里有，Godot 版还没接
3. NPC 实功能：修理、买药、教招（现在只有一句台词）
4. 存档：`GameData` 的字段直接存 JSON 即可，还没写 IO
5. 洞窟岩壁碰撞：现在能走进灰色区域
6. 美术资产：角色/怪物/建筑仍是代码矢量绘制，要上 Steam 需换 sprite 图集

---

## 五、调试参数

```bat
:: 跑冒烟测试（29 项，无语窗口）
godot --headless --path godot -- --test

:: 截图存 PNG（等 2.6 秒画面稳定后抓，用于无人值守验收）
godot --path godot -- --shot out.png

:: 直接进洞窟
godot --path godot -- --world=cave

:: 把玩家丢到指定世界坐标
godot --path godot -- --at=3700,2960

:: 查角色美术图到货情况（不跑游戏）
godot --headless --path godot -- --sprites
```

---

## 六、角色美术图怎么换（不用改代码）

把 PNG 按名字丢进 `assets/units/`，下次启动自动生效；没图的角色继续用矢量画。

```
assets/units/player.png  dog.png  bandit.png  wilddog.png  snake.png ...
```

规格、18 个角色的 AI 出图提示词、一致性做法，全在项目根目录 **`ART_SPEC.md`**。

关键约定：**PNG 透明底、朝右、全身、脚底贴画布下沿**。代码会按 alpha 自动裁剪对齐，画布多大都行。

---

## 七、素材署名（CC-BY 必须署名）

| 文件 | 来源 | 授权 |
|---|---|---|
| `assets/tree_a/b/c.png` | Asian Mountain Trees | CC-BY 4.0 |
| `assets/ground_grass.png` | 自产（AI 生成） | 自有 |

CC-BY 素材上线前必须在游戏内或说明文件里署名原作者。
