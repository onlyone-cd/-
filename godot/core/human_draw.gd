## 人形绘制（玩家 / NPC / 人形怪共用）
## ─────────────────────────────────────────────────────────────
## 原 Web 版 drawFighter 的移植。参数做了收敛：
## pal 配色 + look 外观（兵器/斗笠/蒙面/围巾/披风/体型/破衣）+ 动作姿态。
## 一个函数画完所有人形，改一处全部生效。
class_name HumanDraw
extends RefCounted

## 墨线描边。全套人物共用同一个颜色和线宽，
## 这是"一群人像同一支笔画出来的"最省力的办法——比抠细节管用得多。
const OL := Color(0.085, 0.10, 0.09, 0.58)
const OLW := 1.25

## 主入口
## o 支持的键：
##   pal(Dictionary)  look(Dictionary)  leg_swing  bob  sword_angle  scale
##   face_left  blocking  alpha
static func draw(ci: CanvasItem, o: Dictionary) -> void:
	var pal: Dictionary = o.get("pal", {})
	var look: Dictionary = o.get("look", {})
	var leg_swing: float = o.get("leg_swing", 0.0)
	var bob: float = o.get("bob", 0.0)
	var sword_angle: float = o.get("sword_angle", 0.10)
	var sc: float = o.get("scale", 1.0)
	var face_left: bool = o.get("face_left", false)
	var blocking: bool = o.get("blocking", false)

	# ── 有美术图就用图，没有继续往下走矢量画 ──
	var skey: String = String(o.get("sprite_key", ""))
	if skey != "" and UnitSprites.draw(ci, skey, {
			"scale": sc,
			"build": look.get("build", 1.0),
			"bob": bob,
			"face_left": face_left,
			"tint": o.get("tint", Color.WHITE),
			"shadow": o.get("shadow", true),
			"squash": o.get("squash", 0.0),
			"lean": o.get("lean", 0.0),
			"h_override": o.get("h_override", 0.0)}):
		return

	var robe: Color = pal.get("robe", Color(0.4, 0.4, 0.4))
	var fold: Color = pal.get("fold", Color(0, 0, 0, 0.45))
	var sash: Color = pal.get("sash", Color(0.6, 0.4, 0.2))
	var pants: Color = pal.get("pants", Color(0.3, 0.3, 0.3))
	var shoe: Color = pal.get("shoe", Color(0.15, 0.15, 0.15))
	var skin: Color = pal.get("skin", Color(0.83, 0.69, 0.56))
	var hair: Color = pal.get("hair", Color(0.13, 0.12, 0.11))
	var band: Color = pal.get("band", Color(0.6, 0.56, 0.4))
	var ink := Color(0.09, 0.11, 0.10, 0.85)

	var build: float = look.get("build", 1.0)

	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2(sc * build, sc))

	# ── 落地阴影（纵向压到 0.42 变成椭圆，读起来才像贴在斜俯视地面上）──
	var shadow_w: float = o.get("shadow_w", 18.0)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2(sc * build, sc * 0.42))
	ci.draw_circle(Vector2(0, 5), shadow_w * 0.62, Color(0.09, 0.11, 0.09, 0.26))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2(sc * build, sc))

	var hip_y := -34.0 + bob
	var shoulder_y := -62.0 + bob
	var head_y := -75.0 + bob

	# ── 腿 ──
	# 两腿分开一点，否则下摆一收就只剩一根柱子
	var swing := leg_swing
	_draw_leg(ci, Vector2(-5.4, hip_y), swing, pants, shoe)
	_draw_leg(ci, Vector2(5.4, hip_y), -swing, pants, shoe)

	# ── 披风（在身后，先画）──
	if look.has("cape"):
		var cape_col := Color.html(String(look["cape"]))
		ci.draw_colored_polygon(PackedVector2Array([
			Vector2(-11, shoulder_y - 2), Vector2(11, shoulder_y - 2),
			Vector2(16 + swing * 3.0, hip_y + 4), Vector2(-16 + swing * 3.0, hip_y + 4)
		]), cape_col)
		ci.draw_polyline(PackedVector2Array([
			Vector2(-11, shoulder_y - 2), Vector2(-16 + swing * 3.0, hip_y + 4),
			Vector2(16 + swing * 3.0, hip_y + 4), Vector2(11, shoulder_y - 2)
		]), cape_col.darkened(0.35), 1.2)

	# ── 躯干：袍子是个上窄下宽的梯形，下摆随步伐摆 ──
	var hem_w := 13.5
	_shape(ci, PackedVector2Array([
		Vector2(-10.5, shoulder_y), Vector2(10.5, shoulder_y),
		Vector2(hem_w, hip_y + 6), Vector2(-hem_w, hip_y + 6)
	]), robe)
	# 褶皱（左侧暗面）
	ci.draw_colored_polygon(PackedVector2Array([
		Vector2(-10.5, shoulder_y), Vector2(-4.0, shoulder_y),
		Vector2(-4.0, hip_y + 6), Vector2(-hem_w, hip_y + 6)
	]), fold)
	# 交领：中式衣襟，这是"一眼认出是古装"的关键，别删
	ci.draw_line(Vector2(-4.0, shoulder_y + 0.5), Vector2(3.0, hip_y - 2.0),
		robe.darkened(0.34), 1.9)
	ci.draw_line(Vector2(-4.0, shoulder_y + 0.5), Vector2(-7.2, hip_y - 2.0),
		robe.darkened(0.20), 1.2)
	# 破衣：下摆撕两道口子
	if look.get("rag", false):
		var tear := robe.darkened(0.28)
		ci.draw_colored_polygon(PackedVector2Array([
			Vector2(-hem_w, hip_y + 6), Vector2(-hem_w + 5, hip_y + 6),
			Vector2(-hem_w + 3, hip_y + 1)
		]), tear)
		ci.draw_colored_polygon(PackedVector2Array([
			Vector2(hem_w - 6, hip_y + 6), Vector2(hem_w, hip_y + 6),
			Vector2(hem_w - 2, hip_y + 0)
		]), tear)
	# 束带
	ci.draw_rect(Rect2(-10.0, hip_y - 3.0, 20.0, 5.0), sash)
	ci.draw_rect(Rect2(-2.0, hip_y - 2.0, 4.0, 4.0), sash.lightened(0.18))

	# ── 围巾 / 蒙面 ──
	if look.get("scarf", false):
		ci.draw_rect(Rect2(-7.0, shoulder_y - 1.0, 14.0, 4.5), band)
	if look.get("mask", false):
		ci.draw_rect(Rect2(-6.5, head_y + 1.0, 13.0, 6.0), Color(0.11, 0.12, 0.13, 0.92))

	# ── 头 ──
	# 脖子：没有脖子时头和身体像两块拼图
	_limb(ci, Vector2(0, shoulder_y - 1.0), Vector2(0, head_y + 4.0),
		skin.darkened(0.12), 5.6)
	# 整颗头先涂发色，再压一个偏前偏下的肤色圆当脸——
	# 露出来的那圈上方就是头发，比"画一个头发圆盖上去"自然得多
	ci.draw_circle(Vector2(0, head_y), 9.9, OL)
	ci.draw_circle(Vector2(0, head_y), 9.0, hair)
	ci.draw_circle(Vector2(1.0, head_y + 3.0), 6.6, skin)
	# 眼（朝左朝右略有偏移）
	var ex := -1.4 if face_left else 1.4
	ci.draw_circle(Vector2(ex, head_y + 0.6), 1.15, ink)
	ci.draw_circle(Vector2(ex + (3.4 if not face_left else -3.4), head_y + 0.6), 1.15, ink)

	# ── 头饰 ──
	var hat := String(look.get("hat", ""))
	match hat:
		"dou":
			# 斗笠
			ci.draw_colored_polygon(PackedVector2Array([
				Vector2(-15, head_y - 2), Vector2(15, head_y - 2),
				Vector2(3.5, head_y - 12), Vector2(-3.5, head_y - 12)
			]), Color.html("#b8a273"))
			ci.draw_line(Vector2(-15, head_y - 2), Vector2(15, head_y - 2),
				Color.html("#8a7549"), 1.6)
		"helmet":
			ci.draw_colored_polygon(PackedVector2Array([
				Vector2(-9.5, head_y - 1), Vector2(9.5, head_y - 1),
				Vector2(7, head_y - 10), Vector2(-7, head_y - 10)
			]), Color.html("#4a4e52"))
			ci.draw_line(Vector2(0, head_y - 10), Vector2(0, head_y - 17),
				Color.html("#b8912f"), 2.0)
		"cap":
			ci.draw_rect(Rect2(-8.0, head_y - 9.0, 16.0, 6.0), band)
		_:
			if look.get("beard", false):
				ci.draw_colored_polygon(PackedVector2Array([
					Vector2(-6, head_y + 5), Vector2(6, head_y + 5),
					Vector2(3, head_y + 15), Vector2(-3, head_y + 15)
				]), Color(0.93, 0.92, 0.88))
			else:
				ci.draw_rect(Rect2(-7.2, head_y - 6.4, 14.4, 3.0), band)

	# ── 手臂与兵器 ──
	var hand := _draw_arms(ci, Vector2(0, shoulder_y), sword_angle, blocking, robe, skin, face_left)
	var weapon := String(look.get("weapon", "fist"))
	_draw_weapon(ci, weapon, hand, sword_angle, look, face_left, blocking)

	# ── 腰侧竹篓（药农）──
	if look.get("basket", false):
		ci.draw_colored_polygon(PackedVector2Array([
			Vector2(-11, hip_y - 6), Vector2(2, hip_y - 6),
			Vector2(0, hip_y + 3), Vector2(-13, hip_y + 3)
		]), Color.html("#a8905c"))
		ci.draw_line(Vector2(-11, hip_y - 6), Vector2(2, hip_y - 6),
			Color.html("#7d6a41"), 1.4)

	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func _draw_leg(ci: CanvasItem, hip: Vector2, swing: float, pants: Color, shoe: Color) -> void:
	var knee := hip + Vector2(swing * 3.2, 17.0)
	var foot := knee + Vector2(swing * 5.6, 16.0) + Vector2(0, -absf(swing) * 2.0)
	_limb(ci, hip, knee, pants, 6.4)
	_limb(ci, knee, foot, pants, 5.6)
	# 鞋（画成一小段横线，比圆点更像鞋）
	_limb(ci, foot + Vector2(-1.5, 0.5), foot + Vector2(4.0, 1.0), shoe, 3.6)

static func _draw_arms(ci: CanvasItem, shoulder: Vector2, ang: float,
		blocking: bool, robe: Color, skin: Color, face_left: bool) -> Vector2:
	# 袖子比袍子暗一档，否则同色叠同色，手臂在身体上完全看不见
	var arm_col := robe.darkened(0.13)
	var base_a := 0.65 if blocking else 2.05 + ang * 0.25
	var hand := shoulder + Vector2(-cos(base_a) * 21.0, sin(base_a) * 21.0)
	# 后手：袖子到肘，肘以下露小臂
	var elbow := shoulder + (hand - shoulder) * 0.52 + Vector2(0, 2.0)
	_limb(ci, shoulder + Vector2(4, 0), elbow, arm_col, 6.0)
	_limb(ci, elbow, hand, skin.darkened(0.10), 4.4)
	ci.draw_circle(hand, 2.9, OL)
	ci.draw_circle(hand, 2.3, skin)
	# 前手：从肩往下垂到腰带前，别画在胸口——那会变成一颗浮在衣服上的扣子
	var front := shoulder + Vector2(1.5, 24.0)
	_limb(ci, shoulder + Vector2(-6.0, 1.0), front, arm_col.darkened(0.08), 5.0)
	ci.draw_circle(front, 2.6, OL)
	ci.draw_circle(front, 2.0, skin.darkened(0.05))
	return hand

static func _draw_weapon(ci: CanvasItem, weapon: String, hand: Vector2,
		ang: float, look: Dictionary, face_left: bool, blocking: bool) -> void:
	var blade_info: Array = look.get("blade", [34.0, "#dfe6ea", 4.4])
	var blen: float = blade_info[0]
	var bcol := Color.html(String(blade_info[1]))
	var bw: float = blade_info[2]

	var dir := 1.0
	if face_left:
		dir = -1.0

	match weapon:
		"sword":
			# 剑：比刀窄、比刀直、刀尖收成一点，护手是十字
			var stip := hand + Vector2(cos(1.15 + ang) * blen * dir,
				sin(1.15 + ang) * blen)
			# 先铺一条墨色底线当描边，纯白剑身直接压在浅色地面上会糊成一片
			ci.draw_line(hand, stip, OL, bw * 0.72 + 2.4)
			ci.draw_line(hand, stip, bcol, bw * 0.72)
			ci.draw_line(hand + (stip - hand) * 0.12, stip, bcol, bw * 0.52)
			# 剑脊高光
			ci.draw_line(hand + (stip - hand) * 0.15, stip.lerp(hand, 0.06),
				bcol.lightened(0.45), 1.1)
			# 十字护手
			var sd := (stip - hand).normalized()
			var sp := sd.orthogonal()
			ci.draw_line(hand - sp * 5.0, hand + sp * 5.0, Color.html("#8a7145"), 2.8)
			# 剑柄缠绳
			ci.draw_line(hand, hand - sd * 7.0, Color.html("#3a2f22"), 3.2)
		"dao":
			var tip := hand + Vector2(cos(1.15 + ang) * blen * dir, sin(1.15 + ang) * blen)
			# 刀身：一道宽线 + 一点弧度（刀背厚、刀尖薄）
			ci.draw_line(hand, tip, OL, bw + 2.4)
			ci.draw_line(hand, tip, bcol, bw)
			ci.draw_line(hand, hand.lerp(tip, 0.6), bcol, bw * 1.25)
			ci.draw_line(hand, hand.lerp(tip, 0.94), bcol.lightened(0.35), 1.2)
			# 护手
			ci.draw_line(hand + Vector2(-3, -3), hand + Vector2(3, 3),
				Color.html("#8a7145"), 3.0)
		"gun":
			var tip2 := hand + Vector2(cos(1.15 + ang) * blen * 1.7 * dir,
				sin(1.15 + ang) * blen * 1.7)
			ci.draw_line(hand, tip2, Color.html("#6b532f"), 4.4)
			ci.draw_line(hand + (tip2 - hand) * 0.25, tip2,
				Color.html("#c9cfd4"), 3.0)
		"club":
			var tip3 := hand + Vector2(cos(1.15 + ang) * 26.0 * dir, sin(1.15 + ang) * 26.0)
			ci.draw_line(hand, tip3, Color.html("#6b5636"), 4.0)
			ci.draw_circle(tip3, 4.6, Color.html("#5a472c"))
		"broken":
			var tip4 := hand + Vector2(cos(1.15 + ang) * blen * 0.55 * dir,
				sin(1.15 + ang) * blen * 0.55)
			ci.draw_line(hand, tip4, bcol, bw)
			# 断口：几个参差的小三角
			var perp := (tip4 - hand).normalized().orthogonal()
			ci.draw_colored_polygon(PackedVector2Array([
				tip4 - perp * bw * 0.5, tip4 + perp * bw * 0.5,
				tip4 + (tip4 - hand).normalized() * 4.0 + perp * 1.5
			]), bcol.darkened(0.3))
		"hammer":
			var tip5 := hand + Vector2(cos(1.15 + ang) * 22.0 * dir, sin(1.15 + ang) * 22.0)
			ci.draw_line(hand, tip5, Color.html("#6b5636"), 3.6)
			ci.draw_rect(Rect2(tip5.x - 6, tip5.y - 4, 12, 8), Color.html("#4e5257"))
		"none":
			pass
		_:
			pass

## 单独的"影子"节点用：只画一个椭圆
static func draw_ground_shadow(ci: CanvasItem, r: float, a: float = 0.24) -> void:
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.42))
	ci.draw_circle(Vector2.ZERO, r, Color(0.09, 0.11, 0.09, a))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## 带墨线的多边形
static func _shape(ci: CanvasItem, pts: PackedVector2Array, fill: Color) -> void:
	ci.draw_colored_polygon(pts, fill)
	var ring := pts.duplicate()
	ring.append(pts[0])
	ci.draw_polyline(ring, OL, OLW)

## 带墨线的"肢体"：先一条深色粗线打底，再压一条本色细线。
## 比逐段算描边简单，效果一样——两端会自然收成圆头。
static func _limb(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, w: float) -> void:
	ci.draw_line(a, b, OL, w + OLW * 2.0)
	ci.draw_line(a, b, col, w)
