## 中式建筑
## ─────────────────────────────────────────────────────────────
## 中式屋顶的三条命：檐口出挑宽、屋脊偏低、两端上翘。
## 少一条就像欧式斜顶。再加上台基和台阶，房子才"坐"在地上而不是浮着。
class_name BuildingNode
extends Node2D

var data: Dictionary = {}
var bname := ""
var tex: Texture2D = null

const LABEL_SIZE := 13

func setup(b: Dictionary) -> void:
	data = b
	position = Vector2(float(b["x"]), float(b["y"]))
	bname = String(b.get("name", ""))
	# 有贴图就用贴图，没有就回落矢量画法（两套可以并存，删掉 tex 字段即还原）
	var key := String(b.get("tex", ""))
	if key != "":
		var p := "res://assets/props/%s.png" % key
		if ResourceLoader.exists(p):
			tex = load(p)

func _draw() -> void:
	if data.is_empty():
		return
	var w: float = data.get("w", 220.0)
	var h: float = data.get("h", 170.0)

	if tex != null:
		_draw_sprite(w)
		_draw_plaque(w, h)
		return

	var roof := Color.html(String(data.get("roof", "#5b6663")))
	var wall := Color.html(String(data.get("wall", "#d2c8b2")))

	var wall_h := h * 0.34
	var eave_w := w * 0.56
	var ridge_w := w * 0.25
	var ridge_y := -h * 0.93
	var eave_y := -wall_h
	var dip := (eave_y - ridge_y) * 0.34

	# ① 地面投影
	draw_set_transform(Vector2(0, 4), 0.0, Vector2(1.0, 0.30))
	draw_circle(Vector2.ZERO, w * 0.50, Color(0.188, 0.220, 0.173, 0.16))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# ② 墙身
	draw_rect(Rect2(-w * 0.40, -wall_h, w * 0.80, wall_h), wall)
	# 墙头阴影
	draw_rect(Rect2(-w * 0.40, -wall_h, w * 0.80, wall_h * 0.20),
		Color(0.361, 0.337, 0.267, 0.10))
	# 墙脚（略深，落地感）
	draw_rect(Rect2(-w * 0.40, -wall_h * 0.16, w * 0.80, wall_h * 0.16),
		wall.darkened(0.08))

	# ③ 门与窗
	draw_rect(Rect2(-w * 0.075, -wall_h * 0.92, w * 0.15, wall_h * 0.92),
		Color.html("#7d5c40"))
	draw_rect(Rect2(-w * 0.075, -wall_h * 0.92, w * 0.15, wall_h * 0.06),
		Color.html("#5e432e"))
	draw_rect(Rect2(-w * 0.30, -wall_h * 0.80, w * 0.10, wall_h * 0.32),
		Color.html("#a68a63"))
	draw_rect(Rect2(w * 0.20, -wall_h * 0.80, w * 0.10, wall_h * 0.32),
		Color.html("#a68a63"))
	# 窗棂
	for i in range(2):
		var wx := -w * 0.30 + w * 0.05 + float(i) * w * 0.05
		draw_line(Vector2(wx, -wall_h * 0.78), Vector2(wx, -wall_h * 0.48),
			Color(0.357, 0.290, 0.204, 0.55), 1.0)
		draw_line(Vector2(w * 0.20 + w * 0.05 + float(i) * w * 0.05, -wall_h * 0.78),
			Vector2(w * 0.20 + w * 0.05 + float(i) * w * 0.05, -wall_h * 0.48),
			Color(0.357, 0.290, 0.204, 0.55), 1.0)

	# ④ 屋顶主体（左右两片凹曲面 + 平屋脊）
	var left := _quad(Vector2(-eave_w, eave_y),
		Vector2(-ridge_w * 1.30, ridge_y + dip), Vector2(-ridge_w, ridge_y), 14)
	var right := _quad(Vector2(ridge_w, ridge_y),
		Vector2(ridge_w * 1.30, ridge_y + dip), Vector2(eave_w, eave_y), 14)
	var roof_poly := PackedVector2Array()
	roof_poly.append_array(left)
	roof_poly.append_array(right)
	draw_colored_polygon(roof_poly, roof)

	# 左坡受光：两档明暗沿屋脊分开，纯平的屋面看起来像纸片
	var lit_poly := PackedVector2Array()
	lit_poly.append_array(left)
	lit_poly.append(Vector2(-eave_w, eave_y))
	draw_colored_polygon(lit_poly, roof.lightened(0.11))
	# 屋面反光：檐口上方一条淡亮光，把瓦的"坡度"顶出来
	draw_line(Vector2(-eave_w * 0.96, eave_y - h * 0.030),
		Vector2(ridge_w * 0.92, ridge_y + h * 0.030),
		roof.lightened(0.22), 1.6)

	# ⑤ 瓦垄
	var seam := Color(0.110, 0.133, 0.125, 0.16)
	for i in range(1, 8):
		var t := float(i) / 8.0
		var x0 := -eave_w + eave_w * 2.0 * t
		var x1 := -ridge_w + ridge_w * 2.0 * t
		draw_line(Vector2(x0, eave_y), Vector2(x1, ridge_y), seam, 1.2)

	# ⑥ 檐口压条（最重的一道暗边，屋顶才"压"得住）
	draw_rect(Rect2(-eave_w * 1.05, eave_y - h * 0.012, eave_w * 2.10, h * 0.050),
		Color(0.102, 0.125, 0.118, 0.55))
	# ⑦ 屋脊
	draw_rect(Rect2(-ridge_w - w * 0.022, ridge_y - h * 0.028,
		ridge_w * 2.0 + w * 0.044, h * 0.048),
		Color(0.086, 0.110, 0.102, 0.78))

	# ⑧ 翘角：檐口两端向上勾，这是"中式"最省事的一个信号
	var ink := Color(0.086, 0.110, 0.102, 0.78)
	var lift_l := _quad(Vector2(-eave_w * 1.06, eave_y + h * 0.028),
		Vector2(-eave_w * 1.19, eave_y - h * 0.030),
		Vector2(-eave_w * 1.03, eave_y - h * 0.098), 10)
	draw_polyline(lift_l, ink, 3.0)
	var lift_r := _quad(Vector2(eave_w * 1.06, eave_y + h * 0.028),
		Vector2(eave_w * 1.19, eave_y - h * 0.030),
		Vector2(eave_w * 1.03, eave_y - h * 0.098), 10)
	draw_polyline(lift_r, ink, 3.0)

	# ⑨ 鸱吻：屋脊两头的小钩
	var oq_l := _quad(Vector2(-ridge_w + 2.0, ridge_y - h * 0.012),
		Vector2(-ridge_w - w * 0.026, ridge_y - h * 0.045),
		Vector2(-ridge_w - w * 0.008, ridge_y - h * 0.082), 8)
	draw_polyline(oq_l, ink, 2.6)
	var oq_r := _quad(Vector2(ridge_w - 2.0, ridge_y - h * 0.012),
		Vector2(ridge_w + w * 0.026, ridge_y - h * 0.045),
		Vector2(ridge_w + w * 0.008, ridge_y - h * 0.082), 8)
	draw_polyline(oq_r, ink, 2.6)

	# ⑩ 台基与台阶
	draw_rect(Rect2(-w * 0.455, -h * 0.035, w * 0.910, h * 0.035),
		Color.html("#b3aa99"))
	draw_rect(Rect2(-w * 0.455, -h * 0.012, w * 0.910, h * 0.012),
		Color.html("#9c927f"))
	draw_rect(Rect2(-w * 0.055, -h * 0.052, w * 0.110, h * 0.052),
		Color.html("#a49b8b"))

	_draw_plaque(w, h)

# ── 贴图模式：按目标宽度等比缩放，底边贴地 ──
func _draw_sprite(w: float) -> void:
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	if tw <= 0.0:
		return
	var sc := w / tw
	var dh := th * sc
	# 地面投影（素材自带光影，但这层让它"坐"在地上）
	draw_set_transform(Vector2(0, 2), 0.0, Vector2(1.0, 0.26))
	draw_circle(Vector2.ZERO, w * 0.46, Color(0.188, 0.220, 0.173, 0.20))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_texture_rect(tex, Rect2(-w * 0.5, -dh, w, dh), false)

func _draw_plaque(w: float, h: float) -> void:
	if bname == "":
		return
	var f := Cfg.font_kai()
	var tw := f.get_string_size(bname, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE).x
	var top := -h - 34.0
	if tex != null:
		top = -h * 1.02 - 26.0
	draw_rect(Rect2(-tw * 0.5 - 9.0, top, tw + 18.0, 21.0),
		Color(0.149, 0.173, 0.141, 0.50))
	draw_string(f, Vector2(-tw * 0.5, top + 15.0), bname,
		HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, Color.html("#f0e9d8"))

static func _quad(p0: Vector2, c: Vector2, p1: Vector2, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(n + 1):
		var t := float(i) / float(n)
		var it := 1.0 - t
		out.append(p0 * it * it + c * 2.0 * it * t + p1 * t * t)
	return out
