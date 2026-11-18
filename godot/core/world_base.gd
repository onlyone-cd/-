## 世界基类
## ─────────────────────────────────────────────────────────────
## 每张地图（青石村、黑风洞、后续城池）都是一个继承本类的场景。
## 子类只需在 configure() 里塞数据，其余全在这里完成：
##   地形生成 / 道具摆放 / 建筑 / NPC / 栅栏 / 碰撞 / 刷怪
##
## 为什么这层必须存在：Web 原型里这些全是模块级全局变量，
## 一次只能存在一张图。抽成类之后，同一套逻辑可以同时实例化多份。
class_name WorldBase
extends Node2D

signal mob_died(mob_key: String, pos: Vector2)

# 四道寨门角度：取自四条出村路的实际方向
static var GATE_ANGLES := [
	atan2(-10.0, -36.0), atan2(-46.0, 4.0), atan2(8.0, 44.0), atan2(34.0, -6.0)
]

@export var world_id := "village"
## 每张图可以有不同尺寸：主世界 140×120，洞窟只有 70×56。
## 硬编码 Cfg.MAPW 是"只能有一张图"的另一个根，必须一起拆掉。
@export var map_w := Cfg.MAPW
@export var map_h := Cfg.MAPH
var has_village := true
## 环境是否偏暗（洞窟 = true）。灯笼光晕据此决定强度：
## 白天压到最低免得变成一串透明泡泡，洞里才需要真的"发光"。
var ambient_dark := false
var vill_gx := Cfg.VIL_GX
var vill_gy := Cfg.VIL_GY
var vill_r := Cfg.VIL_R

var terrain: Terrain
var terrain_layer: Node2D

var props_data: Array = []
var buildings: Array = []
var npcs: Array = []
var solid_rects: Array[Rect2] = []
var solid_circles: Array[Vector3] = []      # x, y, r

## 碰撞加速：场上有一千多个道具，逐一遍历会让每帧的移动检测爆掉。
## 按 128px 分桶，查询只看 3×3 邻域，实测从 1000+ 次降到个位数。
const SOLID_CELL := 128.0
var _solid_grid: Dictionary = {}
var _solid_dirty := true

var spawn_rings: Array = []                 # 刷怪环
var entry_points: Dictionary = {}           # 名字 → Vector2
## 出入口：{pos, to, entry, name, radius}
## 走进半径内按 E 就切场景，这是"进城 / 下副本 / 出洞"的唯一通路。
var exits: Array = []

var cave: Dictionary = {}
var well: Dictionary = {}
var fence_on := true
var mob_cap := 34
var spawn_interval := 6.0

var _spawn_timer := 0.0
var _rng := RandomNumberGenerator.new()

## 子类覆盖：往里填 terrain 参数 / props / buildings / npcs / spawn_rings
func configure() -> void:
	pass

func _ready() -> void:
	y_sort_enabled = true
	_rng.seed = hash(world_id) + 20261117

	configure()

	if terrain == null:
		terrain = Terrain.new(map_w, map_h, vill_gx, vill_gy, vill_r)
		terrain.build()

	terrain_layer = Node2D.new()
	terrain_layer.name = "TerrainLayer"
	terrain_layer.z_index = -100
	terrain_layer.y_sort_enabled = false
	terrain_layer.set_script(load("res://core/terrain_layer.gd"))
	terrain_layer.set("world", self)
	add_child(terrain_layer)

	_build_building_solids()
	_build_npc_solids()
	_place_props()
	_place_buildings()

	for ep in entry_points.keys():
		var m := Marker2D.new()
		m.name = "entry_" + String(ep)
		m.position = entry_points[ep]
		m.add_to_group("entry")
		add_child(m)

	_spawn_initial()

func _process(delta: float) -> void:
	_spawn_timer += delta
	if _spawn_timer >= spawn_interval:
		_spawn_timer = 0.0
		_try_spawn_one()

# ── 碰撞 ────────────────────────────────────────────────────
## 道具在 _ready 里自己上报碰撞，所以这里不需要预先知道有哪些种类。
func add_solid_circle(x: float, y: float, r: float) -> void:
	solid_circles.append(Vector3(x, y, r))
	_solid_dirty = true

func _build_building_solids() -> void:
	for b in buildings:
		var w: float = b.get("w", 200.0)
		var h: float = b.get("h", 150.0)
		var x: float = b["x"]
		var y: float = b["y"]
		# 地基脚印：贴图是按 w 等比缩放的，视觉上的墙体大概占 0.62w。
		# 原来按 0.88w 算，比台阶还宽，人走到门口就被空气墙挡住；
		# 深度只取檐下一小段，让玩家能真正踩上门前的石阶。
		solid_rects.append(Rect2(x - w * 0.31, y - h * 0.30, w * 0.62, h * 0.36))
	_solid_dirty = true

func _build_npc_solids() -> void:
	for n in npcs:
		solid_circles.append(Vector3(n["x"], n["y"], 14.0))
	if not well.is_empty():
		solid_circles.append(Vector3(well["x"], well["y"], 26.0))
	if not cave.is_empty():
		solid_circles.append(Vector3(cave["x"], cave["y"], 46.0))
	_solid_dirty = true

## 把圆和矩形摊进网格桶。圆按 AABB 覆盖的所有格子重复登记，
## 查询时只要看邻域就能找全，不会漏掉跨格的碰撞体。
func _ensure_solid_grid() -> void:
	if not _solid_dirty:
		return
	_solid_grid.clear()
	for c in solid_circles:
		var x0 := int(floor((c.x - c.z) / SOLID_CELL))
		var x1 := int(floor((c.x + c.z) / SOLID_CELL))
		var y0 := int(floor((c.y - c.z) / SOLID_CELL))
		var y1 := int(floor((c.y + c.z) / SOLID_CELL))
		for gy in range(y0, y1 + 1):
			for gx in range(x0, x1 + 1):
				var k := Vector2i(gx, gy)
				if not _solid_grid.has(k):
					_solid_grid[k] = []
				(_solid_grid[k] as Array).append(c)
	_solid_dirty = false

func on_fence(x: float, y: float) -> bool:
	if not fence_on:
		return false
	var c := Cfg.vc()
	var dx := x - c.x
	var dy := y - c.y
	var d := sqrt(dx * dx + dy * dy)
	if absf(d - Cfg.FENCE_R) > Cfg.FENCE_HALF:
		return false
	var a := atan2(dy, dx)
	for g in GATE_ANGLES:
		if Cfg.ang_diff(a, g) < Cfg.GATE_HALF:
			return false
	return true

func blocked_at(x: float, y: float, r: float = 14.0) -> bool:
	_ensure_solid_grid()
	var p := Vector2(x, y)
	var gx := int(floor(x / SOLID_CELL))
	var gy := int(floor(y / SOLID_CELL))
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			var bucket = _solid_grid.get(Vector2i(gx + ox, gy + oy))
			if bucket == null:
				continue
			for v in (bucket as Array):
				var vv: Vector3 = v
				var dx := x - vv.x
				var dy := y - vv.y
				var rr := vv.z + r
				if dx * dx + dy * dy < rr * rr:
					return true
	# 矩形单独查一遍：数量只有个位数，比塞进网格更省心
	for rc in solid_rects:
		if rc.grow(r).has_point(p):
			return true
	return on_fence(x, y)

## 分轴滑墙：先试 x 再试 y。撞上去是贴着墙滑走，不是整个人定住。
func move_with_collide(pos: Vector2, delta: Vector2, r: float = 14.0) -> Vector2:
	var out := pos
	if absf(delta.x) > 0.00001:
		var tx := pos.x + delta.x
		if not blocked_at(tx, pos.y, r):
			out.x = tx
	if absf(delta.y) > 0.00001:
		var ty := out.y + delta.y
		if not blocked_at(out.x, ty, r):
			out.y = ty
	return out

# ── 道具 ────────────────────────────────────────────────────
# 树、竹这些"长出来"的东西不能立在房子地基上，否则屋檐里插一棵松树，
# 而且它的碰撞圆会把门堵死（曾有玩家走到门口被空气挡住，就是这个原因）。
const _VEG_KINDS := ["tree", "bamboo", "willow"]

func _place_props() -> void:
	for p in props_data:
		if _VEG_KINDS.has(String(p.get("kind", ""))):
			var pt := Vector2(float(p.get("x", 0.0)), float(p.get("y", 0.0)))
			var on_house := false
			for rc in solid_rects:
				if rc.grow(10.0).has_point(pt):
					on_house = true
					break
			if on_house:
				continue
		var n := PropNode.new()
		n.setup(p)
		add_child(n)

func _place_buildings() -> void:
	for b in buildings:
		var n := BuildingNode.new()
		n.setup(b)
		add_child(n)
	for n2 in npcs:
		var np := NpcNode.new()
		np.setup(n2)
		add_child(np)
	if not well.is_empty():
		var w := PropNode.new()
		w.setup({"kind": "well", "x": well["x"], "y": well["y"]})
		add_child(w)
	if not cave.is_empty():
		var c := PropNode.new()
		c.setup({"kind": "cave", "x": cave["x"], "y": cave["y"],
			"name": cave.get("name", "洞窟")})
		add_child(c)

# ── 刷怪 ────────────────────────────────────────────────────
func _spawn_initial() -> void:
	for ring in spawn_rings:
		var n: int = ring.get("n", 0)
		for i in range(n):
			_spawn_in_ring(ring)

func _spawn_in_ring(ring: Dictionary) -> Node:
	var keys: Array = ring.get("keys", ["dog"])
	var r0: float = ring.get("r0", 300.0)
	var r1: float = ring.get("r1", 600.0)
	var c: Vector2 = ring.get("center", Cfg.vc())
	var ws := world_size()
	for attempt in range(24):
		var a := _rng.randf_range(0.0, TAU)
		var rad := _rng.randf_range(r0, r1)
		var p := c + Vector2(cos(a), sin(a)) * rad
		if p.x < 64.0 or p.y < 64.0 or p.x > ws.x - 64.0 or p.y > ws.y - 64.0:
			continue
		if blocked_at(p.x, p.y, 20.0):
			continue
		if has_village and Cfg.in_village(p.x, p.y, 2.4):
			continue
		var key: String = keys[_rng.randi_range(0, keys.size() - 1)]
		return spawn_mob(key, p)
	return null

func _try_spawn_one() -> void:
	if mob_count() >= mob_cap:
		return
	if spawn_rings.is_empty():
		return
	var ring = spawn_rings[_rng.randi_range(0, spawn_rings.size() - 1)]
	_spawn_in_ring(ring)

func spawn_mob(key: String, pos: Vector2) -> Node:
	var m := MobNode.new()
	m.setup(key, self)
	m.position = pos
	add_child(m)
	return m

func mob_count() -> int:
	var n := 0
	for c in get_children():
		var m := c as MobNode
		if m != null and is_instance_valid(m) and not m.dead:
			n += 1
	return n

func on_mob_died(key: String, pos: Vector2) -> void:
	mob_died.emit(key, pos)

# ── 给玩家的辅助 ────────────────────────────────────────────
func spawn_position(entry: String) -> Vector2:
	var nm := "entry_" + entry
	if has_node(nm):
		return get_node(nm).position
	if entry_points.has(entry):
		return entry_points[entry]
	if entry_points.has("default"):
		return entry_points["default"]
	return Cfg.vc()

func world_size() -> Vector2:
	return Vector2(float(map_w) * Cfg.TILE_W, float(map_h) * Cfg.TILE_H)

func player() -> Node2D:
	var p := get_tree().get_first_node_in_group("player")
	return p as Node2D
