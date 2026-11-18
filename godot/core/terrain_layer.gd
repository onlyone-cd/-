## 地形绘制层
## 地面本体交给 GPU：地形数据编码成 w×h 的小图，由 ground.gdshader 做
## 双线性权重混合 + 噪声扰动边界。逐格填矩形会留直角台阶，视觉上像马赛克，
## 这条路是为了把"格子感"彻底去掉。
## 本脚本只负责：建地表节点、灌地形数据、画贴地草丛。
extends Node2D

var world: WorldBase = null
var _ground: ColorRect = null
var _mat: ShaderMaterial = null
var _tile_tex: ImageTexture = null
var _built := false

func _ready() -> void:
	z_index = -100
	y_sort_enabled = false
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED

func _process(_delta: float) -> void:
	_ensure_ground()
	queue_redraw()

## world.terrain 在 add_child 之前就 build 完了，但子类可能覆盖布局，
## 所以这里做一次懒建：等 terrain 真的可用再灌数据。
func _ensure_ground() -> void:
	if _built or world == null or world.terrain == null:
		return
	_built = true
	_build_ground()

func _build_ground() -> void:
	var ter := world.terrain
	var ws: Vector2 = world.world_size()

	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/ground.gdshader")
	_mat.set_shader_parameter("map_size", Vector2(ter.w, ter.h))
	_mat.set_shader_parameter("world_size", ws)
	_mat.set_shader_parameter("tex_grass", load("res://assets/tex/grass.png"))
	_mat.set_shader_parameter("tex_stone", load("res://assets/tex/stone.png"))
	# 纹理在世界里的实际尺寸：1:1 时草叶与石板比例跟素材近景一致
	var gt := Vector2(300.0, 225.0)
	var st := Vector2(300.0, 225.0)
	var dbg := 0
	var blk := 23.0
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--gtile="):
			var v := s.substr(8).split(",")
			gt = Vector2(float(v[0]), float(v[1]))
		elif s.begins_with("--stile="):
			var v2 := s.substr(8).split(",")
			st = Vector2(float(v2[0]), float(v2[1]))
		elif s.begins_with("--block="):
			blk = float(s.substr(8))
		elif s == "--gdebug":
			dbg = 1
		elif s == "--ggdebug":
			dbg = 2
	_mat.set_shader_parameter("grass_tile", gt)
	_mat.set_shader_parameter("stone_tile", st)
	_mat.set_shader_parameter("debug_mode", dbg)
	_mat.set_shader_parameter("stone_block", blk)
	# 洞窟整片是岩地：着色器据此把草地分支换成岩石分支
	var is_cave := 0
	for t in range(ter.data.size()):
		if ter.data[t] == Terrain.ROCK:
			is_cave = 1
			break
	_mat.set_shader_parameter("is_cave", is_cave)
	print("[ground] world_size=", ws, " map=", ter.w, "x", ter.h, " grass_tile=", gt, " stone_tile=", st, " block=", blk, " debug=", dbg)

	_tile_tex = _encode_tiles(ter)
	_mat.set_shader_parameter("tile_map", _tile_tex)

	_ground = ColorRect.new()
	_ground.name = "GroundSurface"
	_ground.position = Vector2.ZERO
	_ground.size = ws
	_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ground.material = _mat
	_ground.z_index = -1          # 压到父级 _draw 之下，草丛才盖得住
	add_child(_ground)

## 每格编码成一个像素：R=路面 G=深草 B=苔草。着色器做双线性混合后仍是连续权重。
func _encode_tiles(ter: Terrain) -> ImageTexture:
	var img := Image.create(ter.w, ter.h, false, Image.FORMAT_RGBA8)
	for y in range(ter.h):
		for x in range(ter.w):
			var t := ter.get_tile(x, y)
			var c := Color(0, 0, 0, 1)
			match t:
				Terrain.PATH:
					c = Color(1, 0, 0, 1)
				Terrain.DARK:
					c = Color(0, 1, 0, 1)
				Terrain.MOSS:
					c = Color(0, 0, 1, 1)
				Terrain.ROCK:
					c = Color(0, 0, 0, 1)
				_:
					c = Color(0, 0, 0, 1)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

func _draw() -> void:
	if world == null or world.terrain == null:
		return
	var view := _visible_world_rect()

	# 贴地草丛（不遮挡人物，所以放在地面层，不进 y_sort）
	for p in world.props_data:
		if p.get("kind", "") != "grass":
			continue
		var px: float = p["x"]
		var py: float = p["y"]
		if px < view.position.x or px > view.position.x + view.size.x:
			continue
		if py < view.position.y or py > view.position.y + view.size.y:
			continue
		_draw_grass(px, py, p.get("seed", 0.5))

func _visible_world_rect() -> Rect2:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		var ws := Vector2(Cfg.WORLD_W, Cfg.WORLD_H)
		if world != null:
			ws = world.world_size()
		return Rect2(0, 0, ws.x, ws.y)
	var vs := get_viewport_rect().size
	var z: Vector2 = cam.zoom
	var span := Vector2(vs.x / maxf(z.x, 0.001), vs.y / maxf(z.y, 0.001))
	var c: Vector2 = cam.get_screen_center_position()
	return Rect2(c - span * 0.5, span).grow(Cfg.TILE_W * 1.5)

## 一小撮草叶：三到五根短线。
## 用纯函数散列而不是 RandomNumberGenerator —— 每帧建 400 个 RNG 会直接掉帧，
## 而且必须是确定值，否则每帧抖动像噪点。
func _draw_grass(x: float, y: float, sd: float) -> void:
	var base := Color(0.478, 0.529, 0.435, 0.55)
	var dark := Color(0.396, 0.451, 0.361, 0.55)
	var n := 3 + int(absf(sin(sd * 91.7)) * 3.0)
	for i in range(n):
		var r1 := _hash01(sd, float(i) + 1.0)
		var r2 := _hash01(sd, float(i) + 7.0)
		var r3 := _hash01(sd, float(i) + 13.0)
		var ox := (r1 - 0.5) * 12.0
		var h := 5.0 + r2 * 6.0
		var bend := (r3 - 0.5) * 6.0
		var col := base if i % 2 == 0 else dark
		draw_line(Vector2(x + ox, y), Vector2(x + ox + bend, y - h), col, 1.4)

func _hash01(a: float, b: float) -> float:
	var v := sin(a * 127.1 + b * 311.7) * 43758.5453
	return v - floor(v)
