## 黑风洞 · 副本
## ─────────────────────────────────────────────────────────────
## 这个场景存在的意义，是证明"一张图"的限制已经被打破：
## 尺寸更小（70×56）、没有村庄、没有栅栏、怪物更密、有独立的出口，
## 全部复用 WorldBase 的同一套逻辑，没有为洞窟写任何特例分支。
extends WorldBase

const CAVE_W := 70
const CAVE_H := 56

func configure() -> void:
	world_id = "cave"
	map_w = CAVE_W
	map_h = CAVE_H
	has_village = false
	ambient_dark = true
	fence_on = false
	mob_cap = 20
	spawn_interval = 4.5

	terrain = Terrain.new(map_w, map_h, 35, 28, 12)
	terrain.fill_all(Terrain.ROCK)
	# 中央大厅
	terrain.disc(35.0, 28.0, 12.5, Terrain.PATH)
	# 三条通道：北（出口）、西、东南（通往寨主石室）
	terrain.carve_road(35.0, 28.0, 35.0, 5.0, 2.2, 3.0, 2)
	terrain.carve_road(35.0, 28.0, 5.0, 31.0, 2.0, 4.0, 3)
	terrain.carve_road(35.0, 28.0, 63.0, 46.0, 2.4, 5.0, 3)
	# 深处石室
	terrain.disc(62.0, 46.0, 7.0, Terrain.PATH)

	buildings = []
	npcs = []
	well = {}

	entry_points = {
		"default": Vector2(35.0 * Cfg.TILE_W, 9.0 * Cfg.TILE_H),
		"boss": Vector2(60.0 * Cfg.TILE_W, 44.0 * Cfg.TILE_H),
	}

	# 出口：回村
	exits = [{
		"pos": Vector2(35.0 * Cfg.TILE_W, 6.0 * Cfg.TILE_H),
		"to": "village", "entry": "cave", "name": "洞口", "radius": 92.0,
	}]

	_build_props()
	_build_spawn_rings()

func _build_props() -> void:
	props_data = []
	# 洞里只有石头和零星灯——没有竹、没有松树
	for i in range(70):
		var x := randf_range(2.0 * Cfg.TILE_W, float(CAVE_W - 2) * Cfg.TILE_W)
		var y := randf_range(2.0 * Cfg.TILE_H, float(CAVE_H - 2) * Cfg.TILE_H)
		props_data.append({"kind": "rock", "x": x, "y": y,
			"seed": randf(), "s": randf_range(0.8, 1.6)})
	for i in range(14):
		var a := (float(i) / 14.0) * TAU
		props_data.append({"kind": "lantern",
			"x": 35.0 * Cfg.TILE_W + cos(a) * 11.0 * Cfg.TILE_W,
			"y": 28.0 * Cfg.TILE_H + sin(a) * 11.0 * Cfg.TILE_H,
			"s": 1.15})
	# 出口处的洞口标识
	var ep: Vector2 = entry_points["default"]
	props_data.append({"kind": "cave", "x": ep.x, "y": ep.y - 40.0, "name": "洞口"})

func _build_spawn_rings() -> void:
	var mid := Vector2(35.0 * Cfg.TILE_W, 28.0 * Cfg.TILE_H)
	var deep := Vector2(62.0 * Cfg.TILE_W, 46.0 * Cfg.TILE_H)
	spawn_rings = [
		{"center": mid, "r0": 360.0, "r1": 620.0, "n": 8,
			"keys": ["blade", "rogue", "blade"]},
		{"center": mid, "r0": 640.0, "r1": 940.0, "n": 6,
			"keys": ["cutter", "elite", "blade"]},
		{"center": deep, "r0": 120.0, "r1": 330.0, "n": 4,
			"keys": ["cutter", "bear", "elite"]},
	]

func _ready() -> void:
	super._ready()
	# 洞窟要"暗"才成立。CanvasModulate 一次性压掉整个世界画布的颜色，
	# 比逐个改地形色省事得多，灯笼的暖黄自然就变成了光源。
	# HUD 在 CanvasLayer 10 上，不受影响。
	var dark := CanvasModulate.new()
	dark.color = Color(0.44, 0.46, 0.52)
	add_child(dark)
	# 寨主守在最深处，固定位置，不走随机
	spawn_mob("chief", Vector2(62.0 * Cfg.TILE_W, 46.0 * Cfg.TILE_H))
