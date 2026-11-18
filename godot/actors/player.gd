## 玩家
## ─────────────────────────────────────────────────────────────
## 双操作并存：WASD 即时移动 + 鼠标点地寻路移动。
## 左键点地走路，右键挥击。空格翻滚。
## 数据全部走 GameData，角色节点本身可以被场景重建，切图不丢档。
class_name Player
extends Node2D

const SPEED := 186.0
const RADIUS := 13.0
const RUN_ACCEL := 18.0

# 轻攻击三段参数（攻速封顶后最快 0.46s/轮）
const ATK_STARTUP := 0.12
const ATK_ACTIVE := 0.07
const ATK_RECOVERY := 0.29
const ATK_RANGE := 76.0
const ATK_ARC := 1.30
const ATK_DMG := 38.0
const ATK_COST_HP := 0.0

const DODGE_TIME := 0.26
const DODGE_SPEED := 470.0
const DODGE_CD := 0.55

# ── 武学 ────────────────────────────────────────────────────
## 重击：慢、耗元气、伤害翻倍。给"右键连点"之外一个需要判断的选择。
const HEAVY_CD := 3.2
const HEAVY_COST := 5
const HEAVY_MULT := 2.3
const HEAVY_STARTUP := 0.26
const HEAVY_ACTIVE := 0.09
const HEAVY_RECOVERY := 0.42
const HEAVY_RANGE_MULT := 1.22
const HEAVY_ARC_MULT := 1.5

## 打坐：原地回气血，移动或挨打即中断。前期没药时的保命手段。
const MEDITATE_TIME := 3.0
const MEDITATE_RATE := 0.085      # 每秒回最大气血的 8.5%

var heavy_cd := 0.0
var meditate_t := 0.0
var atk_heavy := false

var world: WorldBase = null
var cam: Camera2D = null

var vel := Vector2.ZERO
var walk := 0.0
var moving := false
var face_left := false
var move_target = null          # Vector2 或 null
## 点怪之后锁定的目标。有它就不再要 move_target，自己判断"该走还是该砍"。
## 之前左键点怪只会走过去站着，玩家会以为「不能攻击」——这是主要观感来源。
var atk_target: MobNode = null
var _stuck_t := 0.0
var _stuck_pos := Vector2.ZERO

var atk_phase := 0.0            # 0=空闲，>0 表示攻击计时
var atk_t := 0.0
var atk_dir := Vector2.RIGHT
var hit_set := {}
var atk_swing := 0.0

var dodge_t := 0.0
var dodge_cd := 0.0
var dodge_dir := Vector2.ZERO

var hit_flash := 0.0
var _t := 0.0
var _invuln := 0.0
var _e_cd := 0.0
var _hud_ref: Node = null

func _hud() -> Node:
	if _hud_ref == null or not is_instance_valid(_hud_ref):
		_hud_ref = get_tree().get_first_node_in_group("hud")
	return _hud_ref

func _ready() -> void:
	add_to_group("player")
	world = get_parent() as WorldBase
	cam = Camera2D.new()
	cam.zoom = Vector2(Cfg.ZOOM, Cfg.ZOOM)
	# 不用 Camera2D 的平滑：开启后只要角色瞬移过一次（切场景、--at），
	# 平滑位置就会被 limit 钳死在世界角落，镜头直接跟丢人。
	# 表现为"人不见了、画面停在地图边上"。硬跟随反而最稳，也没有滞后漂移。
	cam.position_smoothing_enabled = false
	add_child(cam)
	cam.make_current()
	setup_camera()

## 相机边界依赖世界尺寸，而世界尺寸要等父节点 configure() 跑完才准。
## 所以世界加载后由 Main 再叫一次。
func setup_camera() -> void:
	if cam == null:
		return
	var ws := Vector2(Cfg.WORLD_W, Cfg.WORLD_H)
	if world != null:
		ws = world.world_size()
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = int(ws.x)
	cam.limit_bottom = int(ws.y)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			var wp := get_global_mouse_position()
			var mob := _mob_at(wp)
			if mob != null:
				# 点中怪：锁定它，自己走过去砍
				atk_target = mob
				move_target = null
			else:
				atk_target = null
				move_target = _clamp_to_world(wp)
				_stuck_t = 0.0
				_stuck_pos = global_position
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			# 右键是"朝鼠标方向空挥"，用来打断/试探，不需要目标
			atk_target = null
			_try_attack(get_global_mouse_position() - global_position)
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				_use_pill()
				get_viewport().set_input_as_handled()
			KEY_2:
				_try_heavy()
				get_viewport().set_input_as_handled()
			KEY_3:
				_try_dodge(Vector2.ZERO)
				get_viewport().set_input_as_handled()
			KEY_4:
				_toggle_meditate()
				get_viewport().set_input_as_handled()

## 嗑药：优先吃掉背包里第一格能用的
func _use_pill() -> void:
	var i := GameData.first_usable_slot()
	if i < 0:
		_toast("背包里没有可用的丹药")
		return
	var msg := GameData.bag_use_slot(i)
	if msg != "":
		_toast(msg)

func _toast(msg: String) -> void:
	var hud := _hud()
	if hud != null and hud.has_method("toast"):
		hud.call("toast", msg)

func _try_heavy() -> void:
	if atk_phase > 0.0 or dodge_t > 0.0 or GameData.hp <= 0.0:
		return
	if heavy_cd > 0.0:
		_toast("重击尚在收势（%.1f 秒）" % heavy_cd)
		return
	if GameData.qi < HEAVY_COST:
		_toast("元气不足，重击需 %d 点" % HEAVY_COST)
		return
	GameData.add_qi(-HEAVY_COST)
	heavy_cd = HEAVY_CD
	atk_heavy = true
	var aim := get_global_mouse_position() - global_position
	if aim.length() < 1.0:
		aim = Vector2(-1.0 if face_left else 1.0, 0.0)
	atk_dir = aim.normalized()
	face_left = atk_dir.x < -0.05
	atk_phase = 1.0
	atk_t = 0.0
	hit_set.clear()
	meditate_t = 0.0
	Sfx.play("swing", -3.0, 0.72)

func _toggle_meditate() -> void:
	if GameData.hp <= 0.0 or atk_phase > 0.0 or dodge_t > 0.0:
		return
	if meditate_t > 0.0:
		meditate_t = 0.0
		return
	if GameData.hp >= GameData.hp_max:
		_toast("气血充盈，无需调息")
		return
	meditate_t = MEDITATE_TIME
	atk_target = null
	move_target = null
	_toast("入定调息……")

## 鼠标底下有没有怪。判的是脚底位置，不是贴图包围盒——
## 贴图很高（野猪 1060×919），按包围盒判会让玩家在怪头顶上点也选中。
func _mob_at(p: Vector2) -> MobNode:
	if world == null:
		return null
	var best: MobNode = null
	var bd := 9999.0
	for c in world.get_children():
		var m := c as MobNode
		if m == null or m.dead:
			continue
		var foot := m.global_position
		var d := foot.distance_to(p)
		# 竖直方向放宽一点：等距视角下"看起来点到身体"其实落在脚上方
		if p.y > foot.y - 110.0 and p.y < foot.y + 26.0:
			d *= 0.6
		var sc: float = float(m.data.get("scale", 1.0))
		if d < 46.0 * sc and d < bd:
			bd = d
			best = m
	return best

func _clamp_to_world(p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, 32.0, Cfg.WORLD_W - 32.0),
		clampf(p.y, 32.0, Cfg.WORLD_H - 32.0))

func _physics_process(delta: float) -> void:
	_t += delta
	_invuln = maxf(0.0, _invuln - delta)
	hit_flash = maxf(0.0, hit_flash - delta * 3.0)
	dodge_cd = maxf(0.0, dodge_cd - delta)
	heavy_cd = maxf(0.0, heavy_cd - delta)

	if world == null:
		world = get_parent() as WorldBase
	if world == null:
		return

	# 背包/面板打开时冻住角色：否则玩家一边翻包一边被怪打死，
	# 或者点背包格子被当成点地走路。
	var hud := _hud()
	if hud != null and bool(hud.get("bag_open")):
		moving = false
		meditate_t = 0.0
		queue_redraw()
		return

	# ── 打坐：原地回血，一动就散 ──
	if meditate_t > 0.0:
		var any_move := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_A) \
			or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_D) \
			or Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_DOWN) \
			or Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_RIGHT)
		if any_move:
			meditate_t = 0.0
			_toast("起身，调息中断")
		elif GameData.hp >= GameData.hp_max:
			meditate_t = 0.0
		else:
			meditate_t -= delta
			GameData.heal(GameData.hp_max * MEDITATE_RATE * delta)
			walk += delta * 1.1
			queue_redraw()
			return

	# ── 闪避 ──
	if dodge_t > 0.0:
		dodge_t -= delta
		var step := dodge_dir * DODGE_SPEED * delta
		global_position = world.move_with_collide(global_position, step, RADIUS)
		walk += delta * 22.0
		queue_redraw()
		return

	# ── 输入方向 ──
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1.0

	# 键盘一动就放弃自动追击，否则玩家想走却被锁在原地打
	if dir != Vector2.ZERO:
		atk_target = null
		dir = dir.normalized()
		move_target = null
	elif atk_target != null and (not is_instance_valid(atk_target) or atk_target.dead):
		atk_target = null
	elif atk_target != null:
		# 目标还活着：远了就走过去，够近就原地砍
		var to: Vector2 = atk_target.global_position - global_position
		var reach := ATK_RANGE * 0.72
		if to.length() > reach:
			dir = to.normalized()
		else:
			# 站定输出。攻击推进在下面统一处理，这里只负责转向
			face_left = to.x < -0.1
			_try_attack(to)
	elif move_target != null:
		var to2: Vector2 = move_target - global_position
		if to2.length() < 8.0:
			move_target = null
		else:
			dir = to2.normalized()
			# 卡住检测：贴着树滑行时目标永远到不了，会一直原地抖。
			# 半秒内几乎没位移就放弃，比加完整 A* 省事且够用。
			_stuck_t += delta
			if _stuck_t > 0.45:
				if global_position.distance_to(_stuck_pos) < 6.0:
					move_target = null
				_stuck_t = 0.0
				_stuck_pos = global_position

	# ── 攻击中降速 ──
	var spd := SPEED
	if atk_phase > 0.0:
		spd *= 0.30
	if GameData.hp <= 0.0:
		spd = 0.0

	moving = dir != Vector2.ZERO
	if moving:
		if atk_phase <= 0.0:
			face_left = dir.x < -0.1
		var want := dir * spd * delta
		var before := global_position
		global_position = world.move_with_collide(global_position, want, RADIUS)
		# 步频跟着"实际走了多远"走，而不是按时间累加。
		# 时间驱动在贴墙滑行、被怪挡住时会继续摆腿，看起来就是在原地打滑。
		var moved := global_position.distance_to(before)
		walk += maxf(moved / 14.6, delta * 3.2)
		GameData.last_dir = dir

	# ── 攻击推进 ──
	if atk_phase > 0.0:
		atk_t += delta
		var su := HEAVY_STARTUP if atk_heavy else ATK_STARTUP
		var ac := HEAVY_ACTIVE if atk_heavy else ATK_ACTIVE
		var rc := HEAVY_RECOVERY if atk_heavy else ATK_RECOVERY
		var total := su + ac + rc
		if atk_t >= su and atk_t <= su + ac:
			_resolve_hit()
		if atk_t >= total:
			atk_phase = 0.0
			atk_t = 0.0
			atk_swing = 0.0
			atk_heavy = false
		else:
			atk_swing = clampf(atk_t / (su + ac), 0.0, 1.0)

	# ── 空格翻滚 ──
	if Input.is_key_pressed(KEY_SPACE) and dodge_cd <= 0.0 and GameData.hp > 0.0:
		_try_dodge(dir)

	# ── E 交互 ──
	_e_cd = maxf(0.0, _e_cd - delta)
	if Input.is_key_pressed(KEY_E) and _e_cd <= 0.0:
		_e_cd = 0.45
		_try_interact()

	modulate.a = 0.55 if dodge_t > 0.0 else 1.0
	queue_redraw()

func _try_dodge(dir: Vector2) -> void:
	if dodge_cd > 0.0 or GameData.hp <= 0.0:
		return
	meditate_t = 0.0
	dodge_dir = dir if dir != Vector2.ZERO else Vector2(-1 if face_left else 1, 0)
	dodge_t = DODGE_TIME
	dodge_cd = DODGE_CD
	Sfx.play("swing", -10.0, 0.75)

func _try_attack(aim: Vector2) -> void:
	if atk_phase > 0.0 or GameData.hp <= 0.0 or dodge_t > 0.0:
		return
	if aim.length() < 1.0:
		aim = Vector2(-1.0 if face_left else 1.0, 0.0)
	atk_dir = aim.normalized()
	face_left = atk_dir.x < -0.05
	atk_phase = 1.0
	atk_t = 0.0
	hit_set.clear()
	Sfx.play("swing", -6.0, randf_range(0.94, 1.08))

## 判定：扇形范围内的怪，每只每次只吃一下
func _resolve_hit() -> void:
	if world == null:
		return
	var rng := ATK_RANGE * (HEAVY_RANGE_MULT if atk_heavy else 1.0)
	var arc := ATK_ARC * (HEAVY_ARC_MULT if atk_heavy else 1.0)
	var base := ATK_DMG * (HEAVY_MULT if atk_heavy else 1.0)
	var origin := global_position
	for c in world.get_children():
		var mob := c as MobNode
		if mob == null or mob.dead:
			continue
		var to := mob.global_position - origin
		var d := to.length()
		if d > rng + 14.0:
			continue
		if hit_set.has(mob.get_instance_id()):
			continue
		var ang := absf(atan2(to.y, to.x) - atan2(atk_dir.y, atk_dir.x))
		ang = absf(fposmod(ang + PI, TAU) - PI)
		if ang > arc * 0.5:
			continue
		hit_set[mob.get_instance_id()] = true
		var dmg := base * randf_range(0.92, 1.12)
		mob.take_damage(dmg, atk_dir)
		if atk_heavy:
			Sfx.play("hit", -1.0, randf_range(0.78, 0.88))
		else:
			Sfx.play("hit", -4.0, randf_range(0.95, 1.10))

func _try_interact() -> void:
	if world == null:
		return
	var hud := get_tree().get_first_node_in_group("hud")

	# ① 先看出口：站到洞口/城门上按 E 直接切场景
	for e in world.exits:
		var ep: Vector2 = e["pos"]
		var rad: float = e.get("radius", 80.0)
		if global_position.distance_to(ep) < rad:
			var nm := String(e.get("name", ""))
			if hud != null and hud.has_method("toast"):
				hud.call("toast", "进入 %s……" % nm)
			SceneMan.load_world(String(e["to"]), String(e.get("entry", "default")))
			return

	# ② 再找最近村民
	var best: NpcNode = null
	var bd := 9999.0
	for c in world.get_children():
		if not (c is NpcNode):
			continue
		var d: float = (c as NpcNode).global_position.distance_to(global_position)
		if d < bd:
			bd = d
			best = c as NpcNode
	if best != null and bd < 92.0:
		if hud != null and hud.has_method("toast"):
			hud.call("toast", "%s：%s" % [best.nname, _npc_line(best.npc_id)])

func _npc_line(id: String) -> String:
	match id:
		"smith":
			return "刀口卷了就拿来，我这儿火候还够。"
		"herb":
			return "山里雾重，先在药庐坐坐再出去。"
		"elder":
			return "东边林子不干净，一个人别往深处去。"
		"inn":
			return "住店十文，热汤随时有。"
		"master":
			return "出手前先看清楚对面抬的是哪只手。"
		_:
			return "……"

func take_damage(amount: float, from_dir: Vector2) -> void:
	if _invuln > 0.0 or GameData.hp <= 0.0:
		return
	_invuln = 0.35
	hit_flash = 1.0
	meditate_t = 0.0
	GameData.damage(amount)
	Sfx.play("hurt", -4.0, randf_range(0.92, 1.06))
	if world != null:
		var push := from_dir.normalized() * 14.0
		global_position = world.move_with_collide(global_position, push, RADIUS)

func _draw() -> void:
	var look := {"weapon": "sword", "blade": [36.0, "#dfe6ea", 4.6]}

	var leg := 0.0
	var bob := 0.0
	var sw := 0.10
	var squash := 0.0
	var lean := 0.0
	if meditate_t > 0.0:
		# 没有坐姿的帧，靠整体下沉 + 轻微压扁把"盘膝"读出来
		bob = 6.5
		squash = 0.05
		sw = 0.42
	elif dodge_t > 0.0:
		leg = 0.5
		bob = 2.4
	elif atk_phase > 0.0:
		# 起手收刀 → 挥出 → 收势
		var su := HEAVY_STARTUP if atk_heavy else ATK_STARTUP
		var ac := HEAVY_ACTIVE if atk_heavy else ATK_ACTIVE
		var rc := HEAVY_RECOVERY if atk_heavy else ATK_RECOVERY
		if atk_t < su:
			sw = -0.55 * (atk_t / su)
		elif atk_t < su + ac:
			sw = -0.55 + 2.15 * atk_swing
		else:
			sw = 1.60 * (1.0 - (atk_t - su - ac) / rc)
		leg = 0.14
		bob = 1.2
	else:
		leg = sin(walk) * 0.58 if moving else sin(walk * 1.2) * 0.05
		if moving:
			# 单张静态图没有走帧，只能靠"起伏 + 落地压扁 + 左右微摆"造节奏。
			# absf(sin) 的周期是 π，也就是每约 46px 落地一次，跟步幅对得上。
			var k := absf(sin(walk))
			bob = -3.6 * k
			squash = 0.026 * (1.0 - k)
			lean = cos(walk) * 1.1
		else:
			bob = sin(walk * 1.2) * 0.8
		sw = 0.08 + sin(walk * 1.2) * 0.04

	var pal := Mobs.player_palette()
	if hit_flash > 0.0:
		pal = pal.duplicate()
		pal["robe"] = pal["robe"].lerp(Color(0.85, 0.30, 0.25), 0.35)

	# 有美术图时用染色表达受击/闪避，没图时上面改 pal 的写法照旧生效
	var tint := Color.WHITE
	if hit_flash > 0.0:
		tint = tint.lerp(Color(1.0, 0.45, 0.40), 0.75)
	if dodge_t > 0.0:
		tint.a = 0.55

	HumanDraw.draw(self, {
		"pal": pal,
		"look": look,
		"leg_swing": leg,
		"bob": bob,
		"sword_angle": sw,
		"scale": 1.0,
		"face_left": face_left,
		"shadow_w": 17.0,
		"sprite_key": "player",
		"tint": tint,
		"squash": squash,
		"lean": lean,
	})

	# 挥击弧光
	if atk_phase > 0.0 and atk_t >= ATK_STARTUP * 0.6:
		var arc_w: float = ATK_ARC * (HEAVY_ARC_MULT if atk_heavy else 1.0)
		var rng_w: float = ATK_RANGE * (HEAVY_RANGE_MULT if atk_heavy else 1.0)
		var k := clampf((atk_t - ATK_STARTUP * 0.6) / (ATK_ACTIVE + 0.14), 0.0, 1.0)
		var a0 := atan2(atk_dir.y, atk_dir.x) - arc_w * 0.5
		var a1 := a0 + arc_w * k
		var pts := PackedVector2Array()
		var n := 16
		for i in range(n + 1):
			var a := lerpf(a0, a1, float(i) / float(n))
			pts.append(Vector2(cos(a), sin(a) * 0.72) * rng_w * 0.86 + Vector2(0, -42))
		var c := Color(0.95, 0.97, 1.0, 0.55 * (1.0 - k * 0.65))
		if atk_heavy:
			c = Color(1.0, 0.86, 0.52, 0.72 * (1.0 - k * 0.55))
		draw_polyline(pts, c, 3.4 if not atk_heavy else 5.2)
		var pts2 := PackedVector2Array()
		for i in range(n + 1):
			var a := lerpf(a0, a1, float(i) / float(n))
			pts2.append(Vector2(cos(a), sin(a) * 0.72) * rng_w * 0.94 + Vector2(0, -42))
		draw_polyline(pts2, Color(0.75, 0.85, 0.95, 0.28 * (1.0 - k)), 1.8)

	# 入定：脚下淡淡的呼吸光圈，给"正在回血"一个可读的反馈
	if meditate_t > 0.0:
		var k2 := 0.5 + 0.5 * sin(walk * 2.4)
		for i in range(3):
			var rr := (30.0 + float(i) * 9.0) * (0.92 + k2 * 0.12)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.42))
			draw_arc(Vector2.ZERO, rr, 0.0, TAU, 28,
				Color(0.72, 0.86, 0.72, 0.16 - float(i) * 0.04), 2.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
