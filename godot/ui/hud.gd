## 抬头显示
## 左上气血/元气/境界/钱，右上小地图，底部操作提示，中间飘字。
## 全部自绘，不用 Control 主题，省得调样式。
extends Control

const MAP_W := 210.0
const MAP_H := 186.0
const MAP_MARGIN := 18.0

## 技能栏：键位 → 名称 → 单字图标。图标素材到位后把 glyph 换成 texture 即可。
const SKILLS := [
	{"key": "1", "name": "丹药", "glyph": "丹", "col": "#b4462f"},
	{"key": "2", "name": "重击", "glyph": "斩", "col": "#c08a3e"},
	{"key": "3", "name": "翻滚", "glyph": "闪", "col": "#6d8b98"},
	{"key": "4", "name": "打坐", "glyph": "息", "col": "#6f8a68"},
]
const SLOT := 54.0
const SLOT_GAP := 9.0

## 背包
const BAG_COLS := 6
const BAG_ROWS := 4
const BAG_CELL := 58.0
const BAG_GAP := 5.0

var bag_open := false
var _hover_slot := -1

var _mini_tex: ImageTexture = null
var _mini_world_id := ""
var _toast_text := ""
var _toast_t := 0.0
var _hp_shown := 1.0
var _t := 0.0
var _player: Node = null

func _ready() -> void:
	add_to_group("hud")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	GameData.hp_changed.connect(func(_c, _m): queue_redraw())
	GameData.bag_changed.connect(func(): queue_redraw())

func toast(msg: String, dur: float = 2.6) -> void:
	_toast_text = msg
	_toast_t = dur
	queue_redraw()

## HUD 平时吃掉零输入（mouse_filter=IGNORE），只有背包打开时才接管鼠标，
## 否则玩家点格子会被当成"点地走路"。
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_B:
			_toggle_bag()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE and bag_open:
			_toggle_bag()
			get_viewport().set_input_as_handled()

func _toggle_bag() -> void:
	bag_open = not bag_open
	mouse_filter = Control.MOUSE_FILTER_STOP if bag_open \
		else Control.MOUSE_FILTER_IGNORE
	_hover_slot = -1
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if not bag_open:
		return
	if event is InputEventMouseMotion:
		var s := _bag_slot_at(event.position)
		if s != _hover_slot:
			_hover_slot = s
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		var s := _bag_slot_at(event.position)
		if s >= 0:
			var msg := GameData.bag_use_slot(s)
			if msg != "":
				toast(msg)
			queue_redraw()
		accept_event()

func _bag_rect() -> Rect2:
	var vp := get_viewport_rect().size
	var w := BAG_COLS * BAG_CELL + (BAG_COLS - 1) * BAG_GAP
	var h := BAG_ROWS * BAG_CELL + (BAG_ROWS - 1) * BAG_GAP
	return Rect2(vp.x * 0.5 - w * 0.5, vp.y * 0.5 - h * 0.5 - 20.0, w, h)

func _bag_slot_at(p: Vector2) -> int:
	var r := _bag_rect()
	if not r.has_point(p):
		return -1
	var lx := p.x - r.position.x
	var ly := p.y - r.position.y
	var c := int(lx / (BAG_CELL + BAG_GAP))
	var rw := int(ly / (BAG_CELL + BAG_GAP))
	if c < 0 or c >= BAG_COLS or rw < 0 or rw >= BAG_ROWS:
		return -1
	# 落在格子之间的缝隙里不算命中
	if fmod(lx, BAG_CELL + BAG_GAP) > BAG_CELL:
		return -1
	if fmod(ly, BAG_CELL + BAG_GAP) > BAG_CELL:
		return -1
	return rw * BAG_COLS + c

func _get_player() -> Node:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
	return _player

func _process(delta: float) -> void:
	_t += delta
	if _toast_t > 0.0:
		_toast_t = maxf(0.0, _toast_t - delta)
	var target := GameData.hp / maxf(1.0, GameData.hp_max)
	_hp_shown = lerpf(_hp_shown, target, delta * 8.0)
	queue_redraw()

func _current_world() -> WorldBase:
	var root := SceneMan.world_root()
	if root == null:
		return null
	for c in root.get_children():
		if c is WorldBase:
			return c as WorldBase
	return null

func _draw() -> void:
	var world := _current_world()
	if world != null and _mini_world_id != world.world_id:
		_build_minimap(world)
		_mini_world_id = world.world_id

	_draw_vitals()
	_draw_minimap(world)
	# 背包的压暗层要压在技能栏下面，否则技能栏也被糊暗了看不出来
	if bag_open:
		var vp0 := get_viewport_rect().size
		draw_rect(Rect2(Vector2.ZERO, vp0), Color(0.03, 0.04, 0.03, 0.48))
	_draw_skillbar()
	_draw_hints()
	_draw_bag()
	_draw_toast()
	if GameData.hp <= 0.0:
		_draw_dead()

# ── 左上：气血 / 元气 / 境界 / 钱 ────────────────────────────
func _draw_vitals() -> void:
	var x := 22.0
	var y := 26.0
	var f := Cfg.font_kai()
	var fu := Cfg.font_ui()

	# 底板：不加这层，建筑匾额的字会从半透明血条里透出来，像 UI 花了
	draw_rect(Rect2(12, 12, 268, 78), Color(0.05, 0.06, 0.05, 0.30))

	# 气血条
	var w := 236.0
	draw_rect(Rect2(x - 2, y, w + 4, 16), Color(0.06, 0.07, 0.06, 0.42))
	var k := clampf(_hp_shown, 0.0, 1.0)
	var bar := Color(0.706, 0.275, 0.184).lerp(Color(0.82, 0.36, 0.22), k)
	draw_rect(Rect2(x, y + 2, w * k, 12), bar)
	draw_rect(Rect2(x, y + 2, w * k, 4), Color(1, 1, 1, 0.13))
	draw_string(f, Vector2(x + 6, y + 12), "气血 %d / %d" % [int(GameData.hp), int(GameData.hp_max)],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.96, 0.94, 0.90, 0.95))

	# 元气条（细，压在气血下面）
	y += 19.0
	var need := GameData.qi_need()
	var qk := clampf(float(GameData.qi) / float(maxi(1, need)), 0.0, 1.0)
	draw_rect(Rect2(x - 2, y, w + 4, 9), Color(0.06, 0.07, 0.06, 0.34))
	draw_rect(Rect2(x, y + 1, w * qk, 6), Color(0.478, 0.588, 0.443))

	# 境界与钱
	y += 26.0
	draw_string(f, Vector2(x, y), GameData.realm_name(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.96, 0.92, 0.82))
	draw_string(fu, Vector2(x + 62, y), "元气 %d/%d" % [GameData.qi, need],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.90, 0.89, 0.84, 0.78))
	draw_string(fu, Vector2(x + 168, y), GameData.money_text(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.93, 0.83, 0.55))

# ── 右上：小地图 ────────────────────────────────────────────
func _build_minimap(world: WorldBase) -> void:
	if world.terrain == null:
		return
	var ter := world.terrain
	var img := Image.create(ter.w, ter.h, false, Image.FORMAT_RGBA8)
	for y in range(ter.h):
		for x in range(ter.w):
			img.set_pixel(x, y, ter.color_of(x, y))
	_mini_tex = ImageTexture.create_from_image(img)

func _draw_minimap(world: WorldBase) -> void:
	if _mini_tex == null or world == null:
		return
	var vp := get_viewport_rect().size
	var ox := vp.x - MAP_W - MAP_MARGIN
	var oy := MAP_MARGIN
	# 底板
	draw_rect(Rect2(ox - 4, oy - 4, MAP_W + 8, MAP_H + 8), Color(0.06, 0.07, 0.06, 0.55))
	draw_texture_rect(_mini_tex, Rect2(ox, oy, MAP_W, MAP_H), false)

	# 暗层，让点位浮出来
	draw_rect(Rect2(ox, oy, MAP_W, MAP_H), Color(0.03, 0.04, 0.03, 0.10))

	var sx := MAP_W / float(Cfg.WORLD_W)
	var sy := MAP_H / float(Cfg.WORLD_H)

	# 怪物点位
	for c in world.get_children():
		if not (c is MobNode):
			continue
		var m := c as MobNode
		if m.dead:
			continue
		var p := Vector2(ox + m.global_position.x * sx, oy + m.global_position.y * sy)
		var col := Color(0.784, 0.337, 0.235)
		var r := 2.0
		if m.data.get("boss", false):
			col = Color(1.0, 0.820, 0.400)
			r = 3.4
		elif m.data.get("elite", false):
			col = Color(0.941, 0.627, 0.376)
			r = 2.6
		draw_circle(p, r, col)

	# 洞口
	if not world.cave.is_empty():
		var cp := Vector2(ox + float(world.cave["x"]) * sx,
			oy + float(world.cave["y"]) * sy)
		draw_circle(cp, 3.2, Color(0.706, 0.549, 0.878))

	# 玩家
	var pl := world.player()
	if pl != null:
		var pp := Vector2(ox + pl.global_position.x * sx, oy + pl.global_position.y * sy)
		draw_circle(pp, 4.0, Color(0.02, 0.03, 0.02, 0.7))
		draw_circle(pp, 3.0, Color(1.0, 0.973, 0.902))

	# 边框
	draw_rect(Rect2(ox, oy, MAP_W, MAP_H), Color(0.35, 0.38, 0.32, 0.55), false, 1.2)

# ── 底部技能栏 ──────────────────────────────────────────────
## 冷却返回 0~1 的"剩余比例"，0 表示可用。
func _skill_cd(pl: Node, i: int) -> float:
	if pl == null:
		return 0.0
	match i:
		1:
			return clampf(float(pl.get("heavy_cd")) / float(pl.HEAVY_CD), 0.0, 1.0)
		2:
			return clampf(float(pl.get("dodge_cd")) / float(pl.DODGE_CD), 0.0, 1.0)
		3:
			# 打坐不是冷却，是"持续中"，用剩余时间当进度
			return clampf(float(pl.get("meditate_t")) / float(pl.MEDITATE_TIME), 0.0, 1.0)
	return 0.0

func _skill_cd_sec(pl: Node, i: int) -> float:
	if pl == null:
		return 0.0
	match i:
		1:
			return float(pl.get("heavy_cd"))
		2:
			return float(pl.get("dodge_cd"))
		3:
			return float(pl.get("meditate_t"))
	return 0.0

func _draw_skillbar() -> void:
	var vp := get_viewport_rect().size
	var n := SKILLS.size()
	var total := float(n) * SLOT + float(n - 1) * SLOT_GAP
	var x0 := vp.x * 0.5 - total * 0.5
	var y0 := vp.y - 86.0
	var f := Cfg.font_kai()
	var fu := Cfg.font_ui()
	var pl := _get_player()

	for i in range(n):
		var x := x0 + float(i) * (SLOT + SLOT_GAP)
		var r := Rect2(x, y0, SLOT, SLOT)
		var sk: Dictionary = SKILLS[i]
		var cd := _skill_cd(pl, i)
		var busy := cd > 0.001
		# 打坐的"剩余"是正在进行，其余是冷却
		var ready := (cd <= 0.001) if i != 3 else (cd > 0.001)

		draw_rect(r, Color(0.07, 0.085, 0.07, 0.82))
		draw_rect(r, Color(0.62, 0.64, 0.53, 0.60), false, 1.2)
		if ready:
			draw_rect(Rect2(r.position.x, r.position.y, SLOT, 1.6),
				Color(0.96, 0.88, 0.68, 0.52))

		# 本色在深底上会发闷，统一提亮一档才读得出来
		var col := Color.html(String(sk["col"])).lerp(Color(1.0, 0.98, 0.92), 0.45)
		if busy and i != 3:
			col = col.lerp(Color(0.42, 0.43, 0.40), 0.55)
		var g := String(sk["glyph"])
		var gw := f.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x
		draw_string(f, Vector2(x + SLOT * 0.5 - gw * 0.5, y0 + 36.0), g,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 25, col)

		# 冷却/进度遮罩
		if busy:
			var hh := SLOT * cd
			draw_rect(Rect2(x, y0 + SLOT - hh, SLOT, hh),
				Color(0.02, 0.03, 0.02, 0.55))
			if i != 3:
				var st := "%.1f" % _skill_cd_sec(pl, i)
				var sw := fu.get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
				draw_string(fu, Vector2(x + SLOT * 0.5 - sw * 0.5, y0 + SLOT * 0.5 + 5.0),
					st, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.96, 0.93, 0.86, 0.92))

		draw_string(fu, Vector2(x + 4.0, y0 + 13.0), String(sk["key"]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.96, 0.93, 0.82, 0.86))

		var nm := String(sk["name"])
		var nw := fu.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string(fu, Vector2(x + SLOT * 0.5 - nw * 0.5, y0 + SLOT + 14.0), nm,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.94, 0.92, 0.84, 0.80))

		# 第一格显示丹药总数，避免玩家不知道还剩几颗
		if i == 0:
			var cnt := GameData.bag_count("pill_hp") + GameData.bag_count("pill_qi")
			if cnt > 0:
				var ct := str(cnt)
				var cw := fu.get_string_size(ct, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
				draw_string(fu, Vector2(x + SLOT - cw - 5.0, y0 + SLOT - 6.0), ct,
					HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.98, 0.92, 0.72))

# ── 背包 ────────────────────────────────────────────────────
func _draw_bag() -> void:
	if not bag_open:
		return
	var r := _bag_rect()
	var panel := Rect2(r.position.x - 22.0, r.position.y - 46.0,
		r.size.x + 44.0, r.size.y + 96.0)
	draw_rect(panel, Color(0.075, 0.090, 0.075, 0.94))
	draw_rect(panel, Color(0.56, 0.59, 0.49, 0.78), false, 1.6)
	draw_rect(Rect2(panel.position.x, panel.position.y, panel.size.x, 2.0),
		Color(0.72, 0.60, 0.42, 0.55))

	var f := Cfg.font_kai()
	var fu := Cfg.font_ui()
	draw_string(f, Vector2(panel.position.x + 22.0, panel.position.y + 31.0), "行囊",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color(0.96, 0.92, 0.82))
	draw_string(fu, Vector2(panel.position.x + 78.0, panel.position.y + 31.0),
		GameData.money_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
		Color(0.93, 0.83, 0.55))
	draw_string(fu, Vector2(panel.end.x - 62.0, panel.position.y + 31.0), "B 关闭",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.88, 0.86, 0.78, 0.55))

	var hover_id := ""
	for i in range(BAG_COLS * BAG_ROWS):
		var c := i % BAG_COLS
		var rw := i / BAG_COLS
		var x := r.position.x + float(c) * (BAG_CELL + BAG_GAP)
		var y := r.position.y + float(rw) * (BAG_CELL + BAG_GAP)
		var cell := Rect2(x, y, BAG_CELL, BAG_CELL)
		var slot = GameData.bag[i] if i < GameData.bag.size() else null

		draw_rect(cell, Color(0.10, 0.115, 0.10, 0.88))
		draw_rect(cell, Color(0.42, 0.45, 0.38, 0.55), false, 1.0)

		if slot != null:
			var id := String(slot["id"])
			var info: Dictionary = GameData.ITEMS.get(id, {})
			var ic := Color.html(String(info.get("color", "#888888")))
			# 深底上直接用本色会发闷，提亮一档再画
			var ic_lt := ic.lerp(Color(1, 0.98, 0.92), 0.34)
			draw_rect(cell.grow(-2.0), Color(ic.r, ic.g, ic.b, 0.18))
			var g := String(info.get("glyph", "?"))
			var gw := f.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
			draw_string(f, Vector2(x + BAG_CELL * 0.5 - gw * 0.5, y + 38.0), g,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 26, ic_lt)
			var n := int(slot["n"])
			if n > 1:
				var nt := str(n)
				var nw := fu.get_string_size(nt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
				draw_string(fu, Vector2(x + BAG_CELL - nw - 5.0, y + BAG_CELL - 6.0),
					nt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.97, 0.95, 0.88))

		if i == _hover_slot:
			draw_rect(cell, Color(0.98, 0.90, 0.70, 0.85), false, 2.0)
			if slot != null:
				hover_id = String(slot["id"])

	# 悬停说明
	var hint := "左键点击丹药服用　B 或 Esc 收起"
	if hover_id != "":
		var info2: Dictionary = GameData.ITEMS.get(hover_id, {})
		hint = "%s — %s" % [String(info2.get("name", "")),
			String(info2.get("desc", ""))]
	var hw := fu.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	draw_string(fu, Vector2(panel.position.x + panel.size.x * 0.5 - hw * 0.5,
		panel.end.y - 18.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
		Color(0.92, 0.90, 0.82, 0.72))

# ── 底部提示 ────────────────────────────────────────────────
func _draw_hints() -> void:
	var vp := get_viewport_rect().size
	var fu := Cfg.font_ui()
	if bag_open:
		return
	var txt := "左键点怪追击　右键挥击　空格翻滚　B 行囊　E 交互"
	var tw := fu.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(fu, Vector2(vp.x * 0.5 - tw * 0.5, vp.y - 100.0), txt,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.98, 0.96, 0.90, 0.55))

func _draw_toast() -> void:
	if _toast_t <= 0.0 or _toast_text == "":
		return
	var vp := get_viewport_rect().size
	var f := Cfg.font_kai()
	var a := clampf(_toast_t, 0.0, 0.35) / 0.35
	var tw := f.get_string_size(_toast_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var bx := vp.x * 0.5 - tw * 0.5 - 18.0
	var by := vp.y - 128.0
	draw_rect(Rect2(bx, by, tw + 36.0, 36.0), Color(0.06, 0.07, 0.06, 0.62 * a))
	draw_rect(Rect2(bx, by, 3.0, 36.0), Color(0.706, 0.275, 0.184, 0.9 * a))
	draw_string(f, Vector2(bx + 18.0, by + 24.0), _toast_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.96, 0.94, 0.88, a))

func _draw_dead() -> void:
	var vp := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.06, 0.05, 0.05, 0.55))
	var f := Cfg.font_kai()
	var t1 := "力竭倒地"
	var t2 := "按 R 重来"
	var w1 := f.get_string_size(t1, HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
	var w2 := f.get_string_size(t2, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	draw_string(f, Vector2(vp.x * 0.5 - w1 * 0.5, vp.y * 0.5 - 6.0), t1,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color(0.85, 0.42, 0.34))
	draw_string(f, Vector2(vp.x * 0.5 - w2 * 0.5, vp.y * 0.5 + 34.0), t2,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.90, 0.88, 0.82, 0.75))
