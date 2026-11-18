## 青石村 · 主世界
## 新手村 + 村外竹林田埂 + 山道，一张图覆盖 1~9 级。
## 所有内容都只是数据，逻辑全在 WorldBase。
extends WorldBase

const T_W := 64.0
const T_H := 40.0

func configure() -> void:
	world_id = "village"
	terrain = Terrain.new(Cfg.MAPW, Cfg.MAPH, Cfg.VIL_GX, Cfg.VIL_GY, Cfg.VIL_R)
	terrain.build()

	# ── 建筑（贴图来自 D:/wb_asset_lab/slices/isometric，见 assets/props/）──
	# w 决定贴图的等比缩放宽度；h 只作碰撞与遮挡参考
	buildings = [
		{"name": "祠堂", "gx": 42.0, "gy": 64.5, "w": 300.0, "h": 260.0, "tex": "tower"},
		{"name": "演武堂", "gx": 36.2, "gy": 69.0, "w": 275.0, "h": 230.0, "tex": "arena"},
		{"name": "药庐", "gx": 48.2, "gy": 69.5, "w": 205.0, "h": 185.0, "tex": "hut"},
		{"name": "客栈", "gx": 35.2, "gy": 80.0, "w": 265.0, "h": 225.0, "tex": "inn"},
		{"name": "铁匠铺", "gx": 49.6, "gy": 79.2, "w": 215.0, "h": 190.0, "tex": "shrine"},
		{"name": "民居", "gx": 46.6, "gy": 82.4, "w": 180.0, "h": 160.0, "tex": "hut"},
	]
	for b in buildings:
		b["x"] = float(b["gx"]) * T_W
		b["y"] = float(b["gy"]) * T_H

	# ── 村民 ──
	npcs = [
		{"id": "smith", "name": "老周", "pal": "merchant",
			"x": 49.6 * T_W, "y": 80.6 * T_H,
			"look": {"weapon": "hammer", "hat": "cap", "scarf": true, "build": 1.08}},
		{"id": "herb", "name": "陈婆婆", "pal": "rogue",
			"x": 47.0 * T_W, "y": 70.9 * T_H,
			"look": {"weapon": "none", "basket": true, "build": 0.94}},
		{"id": "elder", "name": "里正 郑伯", "pal": "merchant",
			"x": 42.0 * T_W, "y": 66.4 * T_H,
			"look": {"weapon": "none", "beard": true, "cape": "#6a5c44", "build": 0.98}},
		{"id": "inn", "name": "小二 阿七", "pal": "merchant",
			"x": 35.2 * T_W, "y": 81.5 * T_H,
			"look": {"weapon": "none", "hat": "cap", "build": 0.92}},
		{"id": "master", "name": "教习 赵先生", "pal": "blade",
			"x": 37.6 * T_W, "y": 70.5 * T_H,
			"look": {"weapon": "dao", "blade": [30.0, "#cfd6da", 4.0], "build": 1.04}},
	]

	# ── 井与洞口 ──
	well = {"x": 42.0 * T_W, "y": 72.9 * T_H}
	cave = {"x": 108.0 * T_W, "y": 48.0 * T_H, "name": "黑风洞",
		"need": "三阶 · 建议 3 人"}

	# ── 入口 ──
	entry_points = {
		"default": Vector2(42.0 * T_W, 76.4 * T_H),
		"cave": Vector2(107.0 * T_W, 49.4 * T_H),
		"east": Vector2(44.0 * T_W, 74.0 * T_H),
	}

	# ── 出口：黑风洞 ──
	exits = [{
		"pos": Vector2(float(cave["x"]), float(cave["y"])),
		"to": "cave", "entry": "default", "name": "黑风洞", "radius": 78.0,
	}]

	_build_props()
	_build_spawn_rings()
	mob_cap = 38
	spawn_interval = 5.5

func _build_props() -> void:
	props_data = []
	var ww := Cfg.WORLD_W
	var wh := Cfg.WORLD_H
	var vc := Cfg.vc()

	# ① 边界密竹：挡住地图外，也是一层视觉屏障
	for i in range(240):
		var edge := randf()
		var x := 0.0
		var y := 0.0
		var m := 7.0 * Cfg.TILE_W
		if edge < 0.25:
			x = randf_range(0.0, m)
			y = randf_range(0.0, wh)
		elif edge < 0.5:
			x = randf_range(ww - m, ww)
			y = randf_range(0.0, wh)
		elif edge < 0.75:
			x = randf_range(0.0, ww)
			y = randf_range(0.0, m * 0.7)
		else:
			x = randf_range(0.0, ww)
			y = randf_range(wh - m * 0.7, wh)
		props_data.append({"kind": "bamboo", "x": x, "y": y,
			"h": randf_range(140.0, 240.0), "seed": randf()})

	# ② 内部竹丛（村内不种，免得广场里立着竹子）
	for i in range(110):
		var x := randf_range(8.0 * Cfg.TILE_W, ww - 8.0 * Cfg.TILE_W)
		var y := randf_range(8.0 * Cfg.TILE_H, wh - 8.0 * Cfg.TILE_H)
		if Cfg.in_village(x, y, 2.0):
			continue
		props_data.append({"kind": "bamboo", "x": x, "y": y,
			"h": randf_range(120.0, 210.0), "seed": randf()})

	# ③ 石头
	for i in range(90):
		var x := randf_range(3.0 * Cfg.TILE_W, ww - 3.0 * Cfg.TILE_W)
		var y := randf_range(3.0 * Cfg.TILE_H, wh - 3.0 * Cfg.TILE_H)
		if Cfg.in_village(x, y, 0.5):
			continue
		props_data.append({"kind": "rock", "x": x, "y": y,
			"seed": randf(), "s": randf_range(0.7, 1.3)})

	# ④ 石灯笼：村内沿广场一圈 + 野外零星
	for i in range(24):
		var a := (float(i) / 24.0) * TAU
		props_data.append({"kind": "lantern",
			"x": vc.x + cos(a) * Cfg.VIL_R * 0.82 * Cfg.TILE_W,
			"y": vc.y + sin(a) * Cfg.VIL_R * 0.82 * Cfg.TILE_H,
			"s": 1.1})
	for i in range(55):
		props_data.append({"kind": "lantern",
			"x": randf_range(4.0 * Cfg.TILE_W, ww - 4.0 * Cfg.TILE_W),
			"y": randf_range(4.0 * Cfg.TILE_H, wh - 4.0 * Cfg.TILE_H),
			"s": randf_range(0.85, 1.25)})

	# ⑤ 松树：外圈成片给中景，内部零星
	for i in range(170):
		var is_edge := i < 90
		var x := 0.0
		var y := 0.0
		if is_edge:
			if randf() < 0.5:
				x = randf_range(0.0, 5.0 * Cfg.TILE_W)
			else:
				x = randf_range(ww - 5.0 * Cfg.TILE_W, ww)
			y = randf_range(0.0, wh)
		else:
			x = randf_range(6.0 * Cfg.TILE_W, ww - 6.0 * Cfg.TILE_W)
			y = randf_range(6.0 * Cfg.TILE_H, wh - 6.0 * Cfg.TILE_H)
		if Cfg.in_village(x, y, 6.0):
			continue
		props_data.append({"kind": "tree", "x": x, "y": y,
			"h": randf_range(240.0, 380.0), "v": i % 3, "seed": randf()})

	# ⑥ 贴地草丛（在地形层画，不建节点）
	for i in range(420):
		var x := randf_range(Cfg.TILE_W, ww - Cfg.TILE_W)
		var y := randf_range(Cfg.TILE_H, wh - Cfg.TILE_H)
		if Cfg.in_village(x, y, -2.0):
			continue
		props_data.append({"kind": "grass", "x": x, "y": y, "seed": randf()})

	# ⑦ 烽狼烟石碑：村口与岔路各立一块，给野外一点"人迹"的锚点
	# （素材原图里它和竹子切在同一格里，切片时被竹图带进来，现已独立成图）
	var steles := [
		Vector2(42.0 * T_W, 85.2 * T_H),
		Vector2(30.5 * T_W, 86.4 * T_H),
		Vector2(58.5 * T_W, 60.5 * T_H),
	]
	for i in range(steles.size()):
		props_data.append({"kind": "stele", "x": steles[i].x, "y": steles[i].y,
			"h": 132.0 - float(i) * 10.0})

func _build_spawn_rings() -> void:
	var vc := Cfg.vc()
	spawn_rings = [
		{"center": vc, "r0": 700.0, "r1": 1100.0, "n": 10,
			"keys": ["dog", "dog", "wilddog"]},
		{"center": vc, "r0": 1150.0, "r1": 1700.0, "n": 10,
			"keys": ["bandit", "wilddog", "snake"]},
		{"center": vc, "r0": 1750.0, "r1": 2300.0, "n": 8,
			"keys": ["rogue", "boar", "bandit"]},
		{"center": vc, "r0": 2350.0, "r1": 2900.0, "n": 7,
			"keys": ["blade", "rogue", "elite"]},
		{"center": vc, "r0": 2950.0, "r1": 3500.0, "n": 5,
			"keys": ["cutter", "bear", "blade"]},
	]
