## 地形生成器
## 忠实移植 Web 原型 buildWorld()：先铺草皮 → 再挖村口广场 → 最后压路。
## 顺序不能反，否则路会被后铺的草盖掉一层。
class_name Terrain
extends RefCounted

const GRASS := 0
const PATH := 1
const DARK := 2
const MOSS := 3
const ROCK := 4      # 洞窟岩地：着色器按 is_cave 走岩石分支

var w: int
var h: int
var data: PackedByteArray          # 每格一个字节，取值见上
var seed_per_cell: PackedFloat32Array   # 用于地面杂色抖动

## 村庄参数（格坐标）
var vgx: int
var vgy: int
var vr: float

func _init(mapw: int, maph: int, vg: int, vgg: int, v_r: float) -> void:
	w = mapw
	h = maph
	vgx = vg
	vgy = vgg
	vr = v_r
	data = PackedByteArray()
	data.resize(w * h)
	seed_per_cell = PackedFloat32Array()
	seed_per_cell.resize(w * h)
	for i in range(w * h):
		seed_per_cell[i] = randf()

func idx(x: int, y: int) -> int:
	return y * w + x

func get_tile(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= w or y >= h:
		return GRASS
	return data[idx(x, y)]

func set_tile(x: float, y: float, t: int) -> void:
	var xi := int(round(x))
	var yi := int(round(y))
	if xi < 0 or yi < 0 or xi >= w or yi >= h:
		return
	data[idx(xi, yi)] = t

## 沿两点之间挖一条带弧度的路。法向上加正弦摆动，才不会是一条直尺线。
func carve_road(x0: float, y0: float, x1: float, y1: float,
		half_w: float, wob: float, waves: int) -> void:
	var dx := x1 - x0
	var dy := y1 - y0
	var steps := int(ceil(sqrt(dx * dx + dy * dy) * 1.6))
	if steps <= 0:
		return
	var nx := -dy
	var ny := dx
	var nl := sqrt(nx * nx + ny * ny)
	if nl <= 0.0001:
		nl = 1.0
	var hw := int(ceil(half_w))
	var hw2 := half_w * half_w + 0.6
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var off := sin(t * PI * float(waves)) * wob
		var cx := lerpf(x0, x1, t) + nx / nl * off
		var cy := lerpf(y0, y1, t) + ny / nl * off
		for ddx in range(-hw, hw + 1):
			for ddy in range(-hw, hw + 1):
				if float(ddx * ddx + ddy * ddy) > hw2:
					continue
				set_tile(cx + float(ddx), cy + float(ddy), PATH)

func build() -> void:
	# ① 噪声草皮：三种底色交织，避免整片死板同色
	for y in range(h):
		for x in range(w):
			var n := sin(x * 0.31) * cos(y * 0.24) \
				+ sin(x * 0.07 + y * 0.11) * 0.8 \
				+ randf() * 0.5
			var t := GRASS
			if n > 1.35:
				t = DARK
			elif n < -1.25:
				t = MOSS
			data[idx(x, y)] = t

	# ② 村口夯土广场（圆形）
	var rr := int(ceil(vr))
	for y in range(vgy - rr, vgy + rr + 1):
		for x in range(vgx - rr, vgx + rr + 1):
			var ddx := float(x - vgx)
			var ddy := float(y - vgy)
			if sqrt(ddx * ddx + ddy * ddy) < vr * 0.52:
				set_tile(float(x), float(y), PATH)

	# ③ 四条出村路 + 一条横向山道
	carve_road(float(vgx), float(vgy), float(vgx - 36), float(vgy - 10), 2.6, 5.0, 3)
	carve_road(float(vgx), float(vgy), float(vgx + 4), float(vgy - 46), 2.6, 4.0, 2)
	carve_road(float(vgx), float(vgy), float(vgx + 44), float(vgy + 8), 2.6, 6.0, 3)
	carve_road(float(vgx), float(vgy), float(vgx - 6), float(vgy + 34), 2.4, 4.0, 2)
	carve_road(float(vgx + 10), float(vgy - 40), float(vgx + 46), float(vgy - 14), 2.2, 6.0, 4)

func color_of(x: int, y: int) -> Color:
	var t := get_tile(x, y)
	var s := seed_per_cell[idx(x, y)]
	var k := 0.0
	if s > 0.5:
		k = 1.0
	match t:
		PATH:
			return Cfg.COL_PATH_A if k < 0.5 else Cfg.COL_PATH_B
		DARK:
			return Cfg.COL_DARK_A if k < 0.5 else Cfg.COL_DARK_B
		MOSS:
			return Cfg.COL_MOSS_A if k < 0.5 else Cfg.COL_MOSS_B
		ROCK:
			return Color(0.30, 0.295, 0.278) if k < 0.5 else Color(0.265, 0.258, 0.243)
		_:
			return Cfg.COL_GRASS_A if k < 0.5 else Cfg.COL_GRASS_B

## 该格是不是路（怪物刷在路上的判断、道路描边用）
func is_path(x: int, y: int) -> bool:
	return get_tile(x, y) == PATH

## 整片刷成同一种地形（洞窟不需要草皮噪声，直接铺岩地）
func fill_all(t: int) -> void:
	for i in range(data.size()):
		data[i] = t

## 圆形区域填色：洞窟大厅、广场都用它
func disc(cx: float, cy: float, r: float, t: int) -> void:
	var rr := int(ceil(r))
	for y in range(int(cy) - rr, int(cy) + rr + 1):
		for x in range(int(cx) - rr, int(cx) + rr + 1):
			var dx := float(x) - cx
			var dy := float(y) - cy
			if sqrt(dx * dx + dy * dy) < r:
				set_tile(float(x), float(y), t)
