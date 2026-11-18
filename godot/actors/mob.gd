## 怪物
## ─────────────────────────────────────────────────────────────
## 状态机：idle → chase → attack → stagger → dead
## 两种骨架：human 走 HumanDraw，beast 走本文件内的四足/蛇形绘制。
## 数值全部来自 Mobs.TABLE，改表即改行为，不用碰代码。
class_name MobNode
extends Node2D

const CHASE_RANGE := 330.0
const LOSE_RANGE := 620.0
const ATTACK_GAP := 1.55
const DAMAGE_SCALE := 0.26       # 表里的 atk 是设计值，实战要打折
const VILLAGE_PEACE := 2.4       # 追到村界内这么多格就收兵

var key := ""
var data: Dictionary = {}
var world: WorldBase = null

var hp := 0.0
var hp_max := 0.0
var dead := false
var state := "idle"

var _t := 0.0
var _walk := 0.0
var _atk_t := -1.0
var _atk_gap := 0.0
var _stagger := 0.0
var _dead_t := 0.0
var _knock := Vector2.ZERO
var _face_left := false
var _home := Vector2.ZERO
var _wander := Vector2.ZERO
var _wander_t := 0.0
var _flash := 0.0
var _spawn_born := 0.0
## 伤害飘字。没有这个，玩家砍半天不知道有没有打中——这是"不能攻击"的观感来源之一。
var _pops: Array = []

func setup(mob_key: String, w: WorldBase) -> void:
	key = mob_key
	data = Mobs.get_mob(mob_key)
	world = w

func _ready() -> void:
	add_to_group("mob")
	hp_max = float(data.get("hp", 300.0))
	hp = hp_max
	_home = position
	_wander_t = randf_range(1.0, 3.0)
	_spawn_born = 0.0
	var sc: float = data.get("scale", 1.0)
	scale = Vector2.ONE
	z_as_relative = true

func is_beast() -> bool:
	return String(data.get("body", "human")) == "beast"

func _physics_process(delta: float) -> void:
	_t += delta
	_spawn_born += delta
	_flash = maxf(0.0, _flash - delta * 4.0)
	_atk_gap = maxf(0.0, _atk_gap - delta)
	for p in _pops:
		p["t"] = float(p["t"]) + delta
	while not _pops.is_empty() and float(_pops[0]["t"]) > 0.95:
		_pops.pop_front()

	if dead:
		_dead_t += delta
		modulate.a = maxf(0.0, 1.0 - _dead_t / 1.2)
		if _dead_t > 1.3:
			queue_free()
		queue_redraw()
		return

	# 出场那一下不做任何事，避免"一出现就贴脸"
	if _spawn_born < 0.4:
		queue_redraw()
		return

	var pl := world.player() if world != null else null
	var ppos: Vector2 = pl.global_position if pl != null else Vector2.ZERO
	var dist := global_position.distance_to(ppos)

	# ── 受击硬直 ──
	if _stagger > 0.0:
		_stagger -= delta
		if _knock.length() > 1.0:
			global_position = world.move_with_collide(
				global_position, _knock * delta * 7.0, 12.0)
			_knock = _knock.lerp(Vector2.ZERO, delta * 9.0)
		queue_redraw()
		return

	# ── 仇恨 ──
	# 洞里没有村子，所以"进村收兵"这条只在有村子的图上生效
	var in_peace := world != null and world.has_village \
		and Cfg.in_village(global_position.x, global_position.y, VILLAGE_PEACE)
	if in_peace:
		state = "idle"

	if state == "idle" and pl != null and not in_peace and dist < CHASE_RANGE:
		state = "chase"
	elif state == "chase" and (dist > LOSE_RANGE or in_peace):
		state = "idle"

	var spd: float = data.get("spd", 120.0)
	var atk_range: float = 62.0 if is_beast() else 70.0
	atk_range += float(data.get("scale", 1.0)) * 12.0

	match state:
		"idle":
			_do_idle(delta, spd)
		"chase":
			if dist > atk_range * 0.86:
				var dir := (ppos - global_position).normalized()
				_move_dir(dir, spd * 0.92 * delta)
				_face_left = dir.x < 0.0
				_walk += delta * 10.0
			else:
				state = "attack"
		"attack":
			if _atk_t < 0.0:
				if _atk_gap <= 0.0:
					_atk_t = 0.0
					_face_left = (ppos.x - global_position.x) < 0.0
			else:
				_advance_attack(delta, ppos, atk_range)
			if dist > atk_range * 1.25:
				state = "chase"

	queue_redraw()

func _do_idle(delta: float, spd: float) -> void:
	_wander_t -= delta
	if _wander_t <= 0.0:
		_wander_t = randf_range(1.6, 4.2)
		var a := randf() * TAU
		_wander = Vector2(cos(a), sin(a)) * randf_range(40.0, 120.0)
	var to := _home + _wander - global_position
	if to.length() > 8.0:
		_move_dir(to.normalized(), spd * 0.30 * delta)
		_walk += delta * 5.0
		_face_left = to.x < 0.0

func _move_dir(dir: Vector2, step: float) -> void:
	if world == null:
		position += dir * step
		return
	global_position = world.move_with_collide(global_position, dir * step, 12.0)

func _advance_attack(delta: float, ppos: Vector2, atk_range: float) -> void:
	_atk_t += delta
	var wind := 0.42
	var active := 0.13
	# 判定帧：只打一次
	if _atk_t >= wind and _atk_t - delta < wind:
		if global_position.distance_to(ppos) < atk_range * 1.18:
			var pl := world.player()
			if pl != null and pl.has_method("take_damage"):
				var dmg: float = float(data.get("atk", 30.0)) * DAMAGE_SCALE
				pl.call("take_damage", dmg, (ppos - global_position).normalized())
				Sfx.play("hit", -12.0, randf_range(0.8, 0.95))
	if _atk_t > wind + active + 0.42:
		_atk_t = -1.0
		_atk_gap = ATTACK_GAP * randf_range(0.85, 1.2)
		if global_position.distance_to(ppos) > atk_range * 1.4:
			state = "chase"

func take_damage(amount: float, from_dir: Vector2) -> void:
	if dead:
		return
	var def: float = float(data.get("def", 10.0))
	var real := maxf(1.0, amount - def * 0.18)
	hp -= real
	_flash = 1.0
	_add_pop(int(round(real)), real >= amount * 1.02)
	var poise: float = float(data.get("poise", 4.0))
	if real > poise * 1.6:
		_stagger = 0.26
		_knock = from_dir.normalized() * 42.0
	if hp <= 0.0:
		_die()
	queue_redraw()

func _add_pop(n: int, crit: bool) -> void:
	_pops.append({"txt": str(n), "t": 0.0,
		"ox": randf_range(-14.0, 14.0), "crit": crit})
	if _pops.size() > 8:
		_pops.pop_front()

func _die() -> void:
	if dead:
		return
	dead = true
	state = "dead"
	_dead_t = 0.0
	# 掉落：铜钱 + 元气 + 物品
	var coin: Array = data.get("coin", [0.6, 10, 30])
	if randf() < float(coin[0]):
		GameData.add_money(randi_range(int(coin[1]), int(coin[2])))
	GameData.add_qi(int(float(data.get("prof", 40)) / 24.0))
	_drop_items()
	Sfx.play("coin", -14.0, randf_range(0.95, 1.15))
	if world != null:
		world.on_mob_died(key, global_position)

## 掉落表按 key 分档：越硬的怪越容易掉丹药，材料也越值钱。
## 概率压在 20% 以下，避免背包被垃圾塞满——背包只有 24 格。
func _drop_items() -> void:
	var tier := String(data.get("tier", "普通"))
	var boss: bool = data.get("boss", false)
	var elite: bool = data.get("elite", false)

	# 材料：野兽掉皮，人形掉碎石（人身上没有皮）
	if is_beast():
		if randf() < 0.34:
			GameData.bag_add("hide", 1)
	else:
		if randf() < 0.18:
			GameData.bag_add("stone", 1)
	if randf() < 0.12:
		GameData.bag_add("bamboo", 1)

	# 丹药：普通怪 8%，精英 22%，头目必掉
	var pill_p := 0.08
	if elite:
		pill_p = 0.22
	if boss:
		pill_p = 1.0
	if randf() < pill_p:
		GameData.bag_add("pill_hp", 1 if not boss else 3)
	if randf() < pill_p * 0.55:
		GameData.bag_add("pill_qi", 1)

# ══════════════════════════════════════════════════════════════
#  绘制
# ══════════════════════════════════════════════════════════════
func _draw() -> void:
	# 视口剔除。场上四十来只怪，每只每帧都 draw_string 排一次名字，
	# 光文字排版就能吃掉 5ms 以上——屏幕外的直接不画，一帧只处理看得见的那几只。
	if not _in_view(140.0):
		return
	var sc: float = float(data.get("scale", 1.0))
	if not _draw_sprite(sc):
		if is_beast():
			_draw_beast(sc)
		else:
			_draw_human(sc)
	_draw_nameplate(sc)
	_draw_pops(sc)

func _in_view(margin: float) -> bool:
	var vp := get_viewport()
	if vp == null:
		return true
	var cam := vp.get_camera_2d()
	if cam == null:
		return true
	var half := vp.get_visible_rect().size / (cam.zoom * 2.0)
	var r := Rect2(cam.get_screen_center_position() - half,
		half * 2.0).grow(margin)
	return r.has_point(global_position)

## 有美术图就直接画图。单张静态图塞不进挥刀这类动作，
## 所以只保留走路起伏和朝向——要动作就得换多帧图集，那是下一阶段。
func _draw_sprite(sc: float) -> bool:
	var look: Dictionary = data.get("look", {})
	var bob := 0.0
	if state == "chase":
		bob = absf(sin(_walk)) * -1.4
	if _atk_t >= 0.0:
		bob = 1.0
	if _stagger > 0.0:
		bob = 2.0
	var tint := Color.WHITE
	if _flash > 0.0:
		tint = Color.WHITE.lerp(Color(1.0, 0.42, 0.36), _flash * 0.85)

	# 三级优先级：静态美术图 → 横条像素动画 → 矢量画。
	# 静态图排最前，是为了让「水墨一套」能整体盖掉像素动画；
	# 哪天想切回像素，把 assets/units/<key>.png 删掉就自动回落到动画条。
	if UnitSprites.draw(self, key, {
		"scale": sc,
		"build": look.get("build", 1.0),
		"bob": bob,
		"face_left": _face_left,
		"tint": tint,
	}):
		return true

	if UnitSprites.has_anim(key):
		var act := "run" if state == "chase" else "idle"
		var fps := 0.85 if state == "chase" else 0.55
		return UnitSprites.draw_anim(self, key, act, {
			"frame": int(_walk * fps),
			"scale": sc,
			"bob": bob,
			"face_left": _face_left,
			"tint": tint,
		})

	return false

func _draw_human(sc: float) -> void:
	var look: Dictionary = data.get("look", {})
	var pal := Mobs.palette(String(data.get("pal", "bandit")))

	if _flash > 0.0:
		pal = pal.duplicate()
		pal["robe"] = pal["robe"].lerp(Color(1.0, 0.6, 0.5), _flash * 0.7)

	var leg := 0.0
	var bob := 0.0
	var sw := 0.10
	if state == "chase" or (state == "idle" and _walk > 0.0 and _wander_t > 0.0):
		leg = sin(_walk) * 0.52
		bob = absf(sin(_walk)) * -1.6
	if _atk_t >= 0.0:
		if _atk_t < 0.42:
			sw = -0.65 * (_atk_t / 0.42)
		else:
			sw = -0.65 + 2.3 * clampf((_atk_t - 0.42) / 0.2, 0.0, 1.0)
		leg = 0.10
		bob = 1.0
	if _stagger > 0.0:
		leg = -0.3
		bob = 2.0

	HumanDraw.draw(self, {
		"pal": pal,
		"look": look,
		"leg_swing": leg,
		"bob": bob,
		"sword_angle": sw,
		"scale": sc,
		"face_left": _face_left,
		"shadow_w": 16.0,
	})

func _draw_beast(sc: float) -> void:
	var species := String(data.get("species", "wilddog"))
	var pal := Mobs.palette(String(data.get("pal", "dog")))
	var body_col: Color = pal["robe"]
	var dark: Color = body_col.darkened(0.35)
	var leg := sin(_walk) * 0.5
	var bob := absf(sin(_walk)) * -1.2

	draw_set_transform(Vector2.ZERO, 0.0, Vector2(sc, sc))
	# 影子
	draw_set_transform(Vector2(0, 4), 0.0, Vector2(sc, sc * 0.40))
	draw_circle(Vector2.ZERO, 20.0, Color(0.09, 0.11, 0.09, 0.24))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(sc, sc))

	match species:
		"snake":
			_draw_snake(body_col, dark)
		"boar":
			_draw_boar(body_col, dark, leg, bob)
		"bear":
			_draw_bear(body_col, dark, leg, bob)
		_:
			_draw_wolf(body_col, dark, leg, bob)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_wolf(body_col: Color, dark: Color, leg: float, bob: float) -> void:
	var y := -18.0 + bob
	# 腿
	for i in range(4):
		var lx := -12.0 + float(i) * 9.0
		var sw := leg * (1.0 if i % 2 == 0 else -1.0)
		draw_line(Vector2(lx, y + 4), Vector2(lx + sw * 3.0, 0), dark, 3.4)
	# 身体（横向拉成椭圆，读起来才像四足）
	draw_set_transform(Vector2(0, 0), 0.0, Vector2(1.35, 0.82))
	draw_circle(Vector2(0, y), 15.0, body_col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 脖子与头
	var hx := -18.0 if _face_left else 18.0
	draw_line(Vector2(0, y - 2), Vector2(hx, y - 9), body_col, 8.0)
	draw_circle(Vector2(hx, y - 10), 7.2, body_col)
	# 口鼻
	draw_colored_polygon(PackedVector2Array([
		Vector2(hx + (-6.0 if _face_left else 6.0), y - 12),
		Vector2(hx + (-15.0 if _face_left else 15.0), y - 9),
		Vector2(hx + (-6.0 if _face_left else 6.0), y - 6)
	]), dark)
	# 耳
	draw_colored_polygon(PackedVector2Array([
		Vector2(hx - 3, y - 16), Vector2(hx + 2, y - 16), Vector2(hx, y - 22)
	]), dark)
	# 眼
	draw_circle(Vector2(hx + (-3.0 if _face_left else 3.0), y - 11), 1.3,
		Color(0.95, 0.85, 0.45))
	# 尾
	draw_line(Vector2(-14 if not _face_left else 14, y - 4),
		Vector2(-30 if not _face_left else 30, y - 16 + leg * 2.0), body_col, 3.6)

func _draw_boar(body_col: Color, dark: Color, leg: float, bob: float) -> void:
	var y := -20.0 + bob
	for i in range(4):
		var lx := -11.0 + float(i) * 8.0
		var sw := leg * (1.0 if i % 2 == 0 else -1.0)
		draw_line(Vector2(lx, y + 5), Vector2(lx + sw * 2.0, 0), dark, 4.2)
	draw_set_transform(Vector2(0, 0), 0.0, Vector2(1.5, 0.95))
	draw_circle(Vector2(0, y), 18.0, body_col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var hx := -22.0 if _face_left else 22.0
	draw_circle(Vector2(hx, y + 2), 10.0, body_col)
	# 獠牙
	var sgn := -1.0 if _face_left else 1.0
	draw_line(Vector2(hx + sgn * 6, y + 4), Vector2(hx + sgn * 12, y - 6), Color(0.93, 0.92, 0.86), 2.6)
	draw_line(Vector2(hx + sgn * 6, y + 6), Vector2(hx + sgn * 10, y - 2), Color(0.88, 0.87, 0.80), 2.0)
	# 鬃毛
	for i in range(5):
		var bx := -8.0 + float(i) * 5.0
		draw_line(Vector2(bx, y - 14), Vector2(bx + 1.5, y - 22), dark, 2.4)

func _draw_bear(body_col: Color, dark: Color, leg: float, bob: float) -> void:
	var y := -24.0 + bob
	for i in range(4):
		var lx := -14.0 + float(i) * 10.0
		var sw := leg * (1.0 if i % 2 == 0 else -1.0)
		draw_line(Vector2(lx, y + 6), Vector2(lx + sw * 2.0, 0), dark, 6.0)
	# 躯干（带肩峰，否则像牛）
	draw_set_transform(Vector2(0, 0), 0.0, Vector2(1.6, 1.05))
	draw_circle(Vector2(0, y), 21.0, body_col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_circle(Vector2(0, y - 14), 12.0, body_col.lightened(0.05))
	var hx := -22.0 if _face_left else 22.0
	draw_circle(Vector2(hx, y - 4), 11.0, body_col)
	# 圆耳
	draw_circle(Vector2(hx - 5, y - 14), 4.2, dark)
	draw_circle(Vector2(hx + 5, y - 14), 4.2, dark)
	# 口鼻
	draw_colored_polygon(PackedVector2Array([
		Vector2(hx + (-4.0 if _face_left else 4.0), y - 8),
		Vector2(hx + (-16.0 if _face_left else 16.0), y - 2),
		Vector2(hx + (-4.0 if _face_left else 4.0), y + 2)
	]), dark)
	draw_circle(Vector2(hx + (-2.0 if _face_left else 2.0), y - 6), 1.4,
		Color(0.95, 0.85, 0.45))

func _draw_snake(body_col: Color, dark: Color) -> void:
	var sgn := -1.0 if _face_left else 1.0
	var pts := PackedVector2Array()
	var n := 16
	for i in range(n + 1):
		var t := float(i) / float(n)
		var x := lerpf(-30.0 * sgn, 22.0 * sgn, t)
		var y := -12.0 + sin(t * PI * 3.0 + _walk) * 9.0
		pts.append(Vector2(x, y))
	# 先粗后细：用两层 stroke，比一串圆连起来没有接缝
	draw_polyline(pts, dark, 11.0)
	draw_polyline(pts, body_col, 8.0)
	# 环纹
	for i in range(1, n, 3):
		draw_circle(pts[i], 3.2, dark.lerp(Color(0.85, 0.82, 0.45), 0.45))
	# 头
	var head := pts[n]
	draw_circle(head, 8.0, body_col)
	draw_colored_polygon(PackedVector2Array([
		head + Vector2(0, -6), head + Vector2(-7.0 * sgn, 0), head + Vector2(0, 6)
	]), body_col.darkened(0.15))
	draw_circle(head + Vector2(-2.5 * sgn, -1.5), 1.6, Color(0.95, 0.85, 0.35))

## 头顶名字 + 血条。
## 原来只有精英和头目画名字、且必须掉血才出现，普通怪砍上去毫无标识；
## 现在名字常驻，血条只在自己受伤后出现（满血时不占画面）。
func _draw_nameplate(sc: float) -> void:
	if dead:
		return
	var nm := String(data.get("name", ""))
	if nm == "":
		return
	var boss: bool = data.get("boss", false)
	var elite: bool = data.get("elite", false)
	var f := Cfg.font_kai()
	var fs := 13 if boss else 12
	var name_y := -112.0 * sc
	var tw := f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x

	var col := Color.html("#f2e8d4")
	if boss:
		col = Color.html("#ffd98a")
	elif elite:
		col = Color.html("#f3c98c")
	# 描边：地表从深绿到浅灰都有，只画亮字在某些地面上会糊掉
	for off in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		draw_string(f, Vector2(-tw * 0.5, name_y) + off, nm,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.04, 0.05, 0.04, 0.80))
	draw_string(f, Vector2(-tw * 0.5, name_y), nm,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

	# 等级：名字左侧的小字，一眼分辨能不能打
	var lv := "Lv%d" % int(data.get("lvl", 1))
	var fl := Cfg.font_ui()
	var lw := fl.get_string_size(lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var lv_col := Color(0.86, 0.86, 0.80, 0.72)
	if int(data.get("lvl", 1)) >= 5:
		lv_col = Color(0.95, 0.72, 0.45, 0.85)
	draw_string(fl, Vector2(-tw * 0.5 - lw - 5.0, name_y), lv,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, lv_col)

	if hp >= hp_max:
		return
	var w := 42.0 * sc
	var y := name_y + 5.0
	if boss:
		w = 68.0 * sc
	draw_rect(Rect2(-w * 0.5 - 1, y - 1, w + 2, 6), Color(0.05, 0.06, 0.05, 0.58))
	draw_rect(Rect2(-w * 0.5, y, w, 4), Color(0.22, 0.13, 0.12, 0.85))
	var k := clampf(hp / hp_max, 0.0, 1.0)
	var bar := Color(0.82, 0.29, 0.22) if not boss else Color(0.95, 0.78, 0.35)
	draw_rect(Rect2(-w * 0.5, y, w * k, 4), bar)

## 伤害飘字：向上飘并淡出。暴击（伤害接近未减免值）用更大更亮的字。
func _draw_pops(sc: float) -> void:
	if _pops.is_empty():
		return
	var f := Cfg.font_ui()
	for p in _pops:
		var t: float = p["t"]
		var a := clampf(1.0 - t / 0.95, 0.0, 1.0)
		if a <= 0.01:
			continue
		var crit: bool = p["crit"]
		var fs := 21 if crit else 16
		var txt: String = p["txt"]
		var x: float = float(p["ox"])
		var y := -96.0 * sc - t * 52.0
		var col := Color(1.0, 0.93, 0.78, a)
		if crit:
			col = Color(1.0, 0.80, 0.36, a)
		var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(x - tw * 0.5 + 1.0, y + 1.0), txt,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.05, 0.04, 0.03, a * 0.7))
		draw_string(f, Vector2(x - tw * 0.5, y), txt,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
