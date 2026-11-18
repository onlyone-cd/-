## 场景道具节点
## 竹 / 松 / 石 / 石灯笼 / 井 / 洞窟口
## 靠父节点的 y_sort 自动和玩家、怪物正确遮挡，不需要手动算深度。
class_name PropNode
extends Node2D

const TREE_PATHS := [
	"res://assets/tree_a.png",
	"res://assets/tree_b.png",
	"res://assets/tree_c.png",
]

## 素材贴图：来自 D:/wb_asset_lab/slices/isometric 切好的等距单元。
## 有贴图就走贴图，没有就回落下面的矢量画法——删掉对应 png 即还原。
const PROP_TEX := {
	"bamboo": ["res://assets/props/bamboo_a.png", "res://assets/props/bamboo_b.png"],
	"tree":   ["res://assets/props/pine_a.png", "res://assets/props/pine_b.png",
	           "res://assets/props/willow.png"],
	"rock":   ["res://assets/props/stone_a.png", "res://assets/props/spring.png"],
	"well":   ["res://assets/props/well_round.png", "res://assets/props/well_square.png"],
	"stele":  ["res://assets/props/stele.png"],
}

var kind := ""
var data: Dictionary = {}
var _sprite: Sprite2D = null
var _fade := 1.0
var _player: Node2D = null

func setup(p: Dictionary) -> void:
	kind = String(p.get("kind", ""))
	data = p
	position = Vector2(p.get("x", 0.0), p.get("y", 0.0))
	# 先试素材贴图，取不到再走矢量
	var paths: Array = PROP_TEX.get(kind, [])
	if not paths.is_empty():
		_make_prop_sprite(paths)
	if kind == "tree" and _sprite == null:
		_make_tree_sprite()

## 按 target 尺寸等比缩放并让底边贴地。选哪张由图里的 seed 决定，保证每次生成一致。
func _make_prop_sprite(paths: Array) -> void:
	var seed_v := float(data.get("seed", 0.0))
	var idx := int(absf(seed_v) * 997.0) % paths.size()
	var path := String(paths[idx])
	if not ResourceLoader.exists(path):
		return
	var tex: Texture2D = load(path)
	if tex == null:
		return
	_sprite = Sprite2D.new()
	_sprite.texture = tex
	_sprite.centered = true
	var th := float(tex.get_height())
	var tw := float(tex.get_width())
	var base_h := float(data.get("h", 0.0))
	var scale_v := 1.0
	if base_h > 1.0:
		scale_v = base_h / maxf(th, 1.0)
	elif kind == "lantern":
		# 石灯笼按固定宽度收，别跟着石头的 s 走
		scale_v = (58.0 * float(data.get("s", 1.0))) / maxf(tw, 1.0)
	elif kind == "stele":
		# 烽狼烟石碑：碑身窄高，不能按石头的 96 宽算，否则字看不清
		scale_v = (132.0 * float(data.get("s", 1.0))) / maxf(tw, 1.0)
	elif data.has("s"):
		# 石头这类按宽度定，h 不参与
		scale_v = (float(data.get("s", 1.0)) * 96.0) / maxf(tw, 1.0)
	elif kind == "well":
		# 井没给尺寸，按固定宽度收，否则会按原图 1:1 画成巨型水池
		scale_v = (92.0 * float(data.get("s", 1.0))) / maxf(tw, 1.0)
	else:
		scale_v = (120.0 * float(data.get("s", 1.0))) / maxf(tw, 1.0)
	_sprite.scale = Vector2(scale_v, scale_v)
	_sprite.offset = Vector2(0, -th * 0.5)
	add_child(_sprite)

func _ready() -> void:
	add_to_group("prop")
	_player = get_tree().get_first_node_in_group("player") as Node2D
	_register_solid()
	# 只有"高个子"会挡住玩家，草/井/洞窟口不需要每帧检测
	if not _tall():
		set_process(false)
	if kind == "lantern":
		var glow := LanternGlow.new()
		glow.s = float(data.get("s", 1.0))
		var w := get_parent()
		glow.k = 1.0 if (w is WorldBase and (w as WorldBase).ambient_dark) else 0.16
		add_child(glow)

## 上报碰撞。之前树、竹、石、碑全都没有实体，玩家能直接穿过树冠走过去，
## 这是「地图穿模」的主因。半径按各类物的根部实际粗细定，不看整张贴图——
## 树冠宽不代表树干粗，按贴图宽度算会把整片树林做成一大块空气墙。
func _register_solid() -> void:
	var w := get_parent()
	if not (w is WorldBase):
		return
	var r := 0.0
	match kind:
		"tree":
			# 树干：h 240~380 的松，干径约 20~28px
			r = 7.0 + float(data.get("h", 300.0)) * 0.022
		"bamboo":
			# 一丛三到五根，根部占地比单根大
			r = 24.0
		"rock":
			r = 24.0 * float(data.get("s", 1.0))
		"stele":
			# 碑是薄板，碰撞只取碑身中段，太大会挡住旁边的路
			r = 16.0 * float(data.get("s", 1.0))
		"lantern":
			r = 10.0 * float(data.get("s", 1.0))
		"grass":
			r = 0.0
	# 井和洞口由 WorldBase 自己登记，这里不重复
	if r > 0.0:
		(w as WorldBase).add_solid_circle(position.x, position.y, r)


## 灯笼光晕。在洞窟那种被 CanvasModulate 压暗的场景里，普通半透明圆会被一起压暗，
## 加法混合才能"发亮"，灯笼才真的像光源。
class LanternGlow:
	extends Node2D
	var s := 1.0
	var k := 1.0

	func _ready() -> void:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = m

	func _draw() -> void:
		var cy := -46.0 * s
		for i in range(4):
			var r := (52.0 - float(i) * 11.0) * s
			var a := (0.035 + float(i) * 0.035) * k
			draw_circle(Vector2(0, cy), r, Color(1.0, 0.80, 0.48, a))

func _make_tree_sprite() -> void:
	var v := int(data.get("v", 0))
	var tex: Texture2D = load(TREE_PATHS[v % TREE_PATHS.size()])
	if tex == null:
		return
	_sprite = Sprite2D.new()
	_sprite.texture = tex
	_sprite.centered = true
	var th := tex.get_height()
	var target_h: float = data.get("h", 300.0)
	var s := target_h / maxf(th, 1.0)
	_sprite.scale = Vector2(s, s)
	# 让图片底边贴在节点原点（节点 y 就是树根）
	_sprite.offset = Vector2(0, -th * 0.5)
	add_child(_sprite)

func _process(delta: float) -> void:
	if _sprite == null:
		return
	var want := 1.0 if not _over_player() else 0.30
	if absf(_fade - want) < 0.004:
		_fade = want
	else:
		_fade = lerpf(_fade, want, clampf(delta * 11.0, 0.0, 1.0))
	_sprite.modulate.a = _fade

## 哪些道具够高，能盖住整个人
func _tall() -> bool:
	return kind == "tree" or kind == "bamboo" or kind == "stele"

## 玩家的身体是否被本道具的不透明部分闷住了。
## 判据：① 玩家在本节点的后方（y 更小，y_sort 会先画他）
##       ② 玩家站在贴图的横向范围内
##       ③ 玩家头顶还没高出贴图
## 之前只给树做了淡出，而且条件写死成 dx<120，竹子和碑完全不处理，
## 于是玩家钻进竹林就彻底消失，看起来像"穿模"。
func _over_player() -> bool:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node2D
		if _player == null:
			return false
	var dy := _player.global_position.y - global_position.y
	if dy > 6.0:
		# 玩家在自己前面（y 更大 = 后绘制），不会被挡
		return false
	var th := float(_sprite.texture.get_height()) * absf(_sprite.scale.y)
	if dy < -th:
		return false
	var tw := float(_sprite.texture.get_width()) * absf(_sprite.scale.x)
	var dx := absf(_player.global_position.x - global_position.x)
	# 贴图两侧有大片透明边，按 0.34 宽算比按整图宽更准
	return dx < tw * 0.34

func _draw() -> void:
	# 有素材贴图就不再画矢量版本
	if _sprite != null:
		if kind == "tree":
			_draw_shadow()
		return
	match kind:
		"bamboo":
			_draw_bamboo()
		"rock":
			_draw_rock()
		"lantern":
			_draw_lantern()
		"well":
			_draw_well()
		"cave":
			_draw_cave()
		"tree":
			_draw_shadow()

# ── 竹 ──────────────────────────────────────────────────────
func _draw_bamboo() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(float(data.get("seed", 0.5)) * 100000.0)
	var h: float = data.get("h", 180.0)
	var stalk := Color.html("#4e5f4a")
	var stalk2 := Color.html("#42523f")
	var leaf := Color(0.220, 0.298, 0.220, 0.90)
	var n := rng.randi_range(3, 5)
	for i in range(n):
		var ox := rng.randf_range(-16.0, 16.0)
		var hh := h * rng.randf_range(0.72, 1.0)
		var lean := rng.randf_range(-5.0, 5.0)
		var col: Color = stalk if i % 2 == 0 else stalk2
		var w := rng.randf_range(3.4, 5.0)
		draw_line(Vector2(ox, 0), Vector2(ox + lean, -hh), col, w)
		# 竹节
		var seg := 20.0
		var k := 1.0
		while seg * k < hh:
			var ty := -seg * k
			var tx := ox + lean * (seg * k / hh)
			draw_line(Vector2(tx - 3.4, ty), Vector2(tx + 3.4, ty),
				col.darkened(0.32), 1.8)
			k += 1.0
		# 顶部三片叶（必须画三角形：四点凹多边形会让三角化失败）
		var topx := ox + lean
		var topy := -hh
		for j in range(3):
			var a := rng.randf_range(-0.9, 0.9) + (j - 1) * 0.55
			var ln := rng.randf_range(17.0, 28.0)
			var tip := Vector2(topx + sin(a) * ln, topy - cos(a) * ln * 0.55)
			var side := Vector2(topx + sin(a) * ln * 0.5 - cos(a) * 4.0,
				topy - cos(a) * ln * 0.5 + sin(a) * 4.0)
			draw_colored_polygon(PackedVector2Array([
				Vector2(topx, topy), side, tip
			]), leaf)

# ── 石 ──────────────────────────────────────────────────────
func _draw_rock() -> void:
	var s: float = data.get("s", 1.0) * 14.0
	var base := Color(0.463, 0.482, 0.451)
	var dark := Color(0.361, 0.384, 0.353)
	var lit := Color(0.573, 0.588, 0.553)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.66))
	draw_circle(Vector2(0, 0), s, dark)
	draw_circle(Vector2(-s * 0.2, -s * 0.18), s * 0.78, base)
	draw_circle(Vector2(-s * 0.36, -s * 0.34), s * 0.36, lit)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# ── 石灯笼 ──────────────────────────────────────────────────
func _draw_lantern() -> void:
	var s: float = data.get("s", 1.0)
	var stone := Color(0.647, 0.627, 0.573)
	var stone_d := Color(0.443, 0.451, 0.427)
	var glow := Color(1.0, 0.855, 0.549)

	# 基座
	draw_colored_polygon(PackedVector2Array([
		Vector2(-11 * s, 0), Vector2(11 * s, 0),
		Vector2(7.5 * s, -7 * s), Vector2(-7.5 * s, -7 * s)
	]), stone_d)
	# 柱
	draw_rect(Rect2(-3.2 * s, -34 * s, 6.4 * s, 27 * s), stone)
	# 灯箱
	draw_rect(Rect2(-8 * s, -50 * s, 16 * s, 16 * s), stone)
	draw_rect(Rect2(-5.4 * s, -47.6 * s, 10.8 * s, 11.2 * s), glow)
	# 檐（小屋顶）
	draw_colored_polygon(PackedVector2Array([
		Vector2(-13 * s, -50 * s), Vector2(13 * s, -50 * s),
		Vector2(8 * s, -58 * s), Vector2(-8 * s, -58 * s)
	]), stone_d)
	draw_line(Vector2(-13 * s, -50 * s), Vector2(-9 * s, -53 * s), stone, 1.6)
	draw_line(Vector2(13 * s, -50 * s), Vector2(9 * s, -53 * s), stone, 1.6)
	# 顶珠
	draw_circle(Vector2(0, -60 * s), 2.6 * s, stone)

# ── 井 ──────────────────────────────────────────────────────
func _draw_well() -> void:
	var stone := Color(0.475, 0.490, 0.459)
	var stone_d := Color(0.345, 0.365, 0.337)
	# 井口石圈
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.62))
	draw_circle(Vector2.ZERO, 26.0, stone_d)
	draw_circle(Vector2(0, -1.5), 23.0, stone)
	draw_circle(Vector2(0, 2), 18.0, Color(0.106, 0.129, 0.118))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 木架
	var wood := Color(0.373, 0.298, 0.212)
	draw_line(Vector2(-20, -4), Vector2(-20, -62), wood, 4.0)
	draw_line(Vector2(20, -4), Vector2(20, -62), wood, 4.0)
	draw_line(Vector2(-24, -60), Vector2(24, -60), wood, 3.4)
	draw_line(Vector2(-24, -66), Vector2(24, -66), wood, 2.6)
	# 吊绳与桶
	draw_line(Vector2(0, -60), Vector2(0, -40), Color(0.588, 0.545, 0.463), 1.2)
	draw_rect(Rect2(-5, -40, 10, 9), Color(0.443, 0.365, 0.267))

# ── 洞窟口 ──────────────────────────────────────────────────
func _draw_cave() -> void:
	var rock := Color(0.278, 0.286, 0.267)
	var rock_l := Color(0.376, 0.384, 0.361)
	# 岩体（宽拱）
	draw_colored_polygon(PackedVector2Array([
		Vector2(-58, 0), Vector2(-46, -50), Vector2(-24, -76),
		Vector2(6, -86), Vector2(34, -72), Vector2(52, -44), Vector2(58, 0)
	]), rock_l)
	# 洞口
	draw_colored_polygon(PackedVector2Array([
		Vector2(-34, 0), Vector2(-30, -40), Vector2(-14, -58),
		Vector2(6, -62), Vector2(24, -48), Vector2(32, -22), Vector2(34, 0)
	]), Color(0.078, 0.086, 0.078))
	# 洞内渐变（越深越黑）
	for i in range(4):
		var k := 1.0 - float(i) * 0.22
		draw_colored_polygon(PackedVector2Array([
			Vector2(-26 * k, 0), Vector2(-22 * k, -32 * k),
			Vector2(-8 * k, -46 * k), Vector2(10 * k, -44 * k),
			Vector2(24 * k, -24 * k), Vector2(26 * k, 0)
		]), Color(0.02, 0.025, 0.02, 0.55))
	# 岩缝线
	draw_line(Vector2(-46, -50), Vector2(-30, -40), rock, 1.6)
	draw_line(Vector2(34, -72), Vector2(24, -48), rock, 1.6)

# ── 树的落地阴影 ────────────────────────────────────────────
func _draw_shadow() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.42))
	draw_circle(Vector2.ZERO, 26.0, Color(0.09, 0.11, 0.09, 0.22))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
