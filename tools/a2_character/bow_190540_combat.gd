extends Node3D

enum Phase { READY, CAST, FIRE }

const TARGETS := [
	Vector3(-2.8, 0, -7.493998),
	Vector3(1.5, 0, -13.919411),
	Vector3(6, 0, -16.970563),
]
const TARGET_HEIGHT := 1.35
const PRACTICE_STAMINA := 30

var model: Node3D
var animation: AnimationPlayer
var rig: Skeleton3D
var arrow_bone: int
var timing: Dictionary
var phase := Phase.READY
var cast_elapsed := 0.0
var act_elapsed := 0.0
var cooldown := 0.0
var cast_clip_seconds := 0.0
var selected := 0
var locked_target := 0
var stamina := PRACTICE_STAMINA
var shots := 0
var hits := 0
var last_hit_target := -1
var arrow: MeshInstance3D
var arrow_destination: Vector3
var arrow_target: int
var chest_faces: Array[MeshInstance3D] = []
var status: Label
var controls: Array[Button] = []
var last_message := "选一个标靶，按空格拉弓。"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var female := "--female" in args
	timing = JSON.parse_string(FileAccess.get_file_as_string("res://bow_timing.json"))
	var rig_path := "res://rig_female.json" if female else "res://rig_probe.json"
	model = preload("res://rig_view.gd").new()
	model.embedded = true
	model.player_rig_path = rig_path
	add_child(model)
	animation = model.player
	rig = model.rig
	arrow_bone = rig.find_bone("dummy_ef_proj_02")
	animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	cast_clip_seconds = animation.get_animation("bow_cast").length / float(timing.speed.cast)
	model.setup_view()
	var camera := get_viewport().get_camera_3d()
	# 摄像机固定在靶场，角色换靶时只旋转模型。
	camera.reparent(self)
	camera.current = true
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 51
	camera.position = Vector3(-3.9, 3.05, 3.4)
	camera.look_at(Vector3(0.7, 1.1, -7.4))
	build_range()
	build_controls(female)
	select_target(0)
	if "--test" in args:
		set_physics_process(false)
		run_checks.call_deferred(female)
	elif "--capture" in args:
		capture_frames.call_deferred(female)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1, KEY_2, KEY_3:
				select_target(int(event.physical_keycode) - KEY_1)
			KEY_SPACE:
				shoot()
			KEY_R:
				reset_range()
			KEY_ESCAPE:
				get_tree().quit()


func select_target(index: int) -> void:
	selected = index
	if phase == Phase.READY:
		face_target(selected)
	update_hud()


func face_target(index: int) -> void:
	# 转换后的角色正面朝本地 +Z。
	model.look_at(TARGETS[index], Vector3.UP, true)


func play_clip(clip: String, speed: float = 1.0) -> void:
	animation.play(clip, 0.0, speed)
	animation.advance(0.0)


func shoot() -> bool:
	if phase != Phase.READY or cooldown > 0.000001:
		return false
	if model.position.distance_to(TARGETS[selected]) > float(timing.range):
		last_message = "超出技能射程（%d 米）。" % int(timing.range)
	elif stamina < int(timing.stamina):
		last_message = "体力不足，按 R 重置练习。"
	else:
		locked_target = selected
		face_target(locked_target)
		stamina -= int(timing.stamina)
		last_hit_target = -1
		cast_elapsed = 0.0
		phase = Phase.CAST
		play_clip("bow_cast", timing.speed.cast)
		last_message = "拉弓中，已锁定 %d 号靶。" % (locked_target + 1)
		update_hud()
		return true
	update_hud()
	return false


func _physics_process(delta: float) -> void:
	advance_combat(delta)


func advance_combat(delta: float) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	if is_instance_valid(arrow):
		advance_arrow(delta)
	match phase:
		Phase.CAST:
			cast_elapsed += delta
			animation.advance(delta)
			if cast_elapsed + 0.000001 >= float(timing.cast):
				act_elapsed = 0.0
				phase = Phase.FIRE
				cooldown = timing.cooldown
				play_clip("bow_fire", timing.speed.fire)
			elif cast_elapsed + 0.000001 >= cast_clip_seconds and animation.current_animation != "bow_idle":
				play_clip("bow_idle", timing.speed.idle)
		Phase.FIRE:
			var previous := act_elapsed
			act_elapsed += delta
			var release := float(timing.projectile)
			if previous < release and act_elapsed >= release:
				animation.advance(release - previous)
				launch_arrow()
				animation.advance(act_elapsed - release)
				advance_arrow(act_elapsed - release)
			else:
				animation.advance(delta)
			if act_elapsed + 0.000001 >= float(timing.fire):
				phase = Phase.READY
				face_target(selected)
				play_clip("idle")
		Phase.READY:
			animation.advance(delta)


func launch_arrow() -> void:
	var origin := rig.to_global(rig.get_bone_global_pose(arrow_bone).origin)
	arrow_target = locked_target
	arrow_destination = TARGETS[arrow_target] + Vector3.UP * TARGET_HEIGHT
	arrow = add_box(Vector3(0.045, 0.045, 0.7), Color("#ffdb8f"))
	arrow.position = origin
	arrow.look_at(arrow_destination)
	shots += 1
	last_message = "箭已离弦，飞向 %d 号靶。" % (arrow_target + 1)
	update_hud()


func advance_arrow(delta: float) -> void:
	arrow.position = arrow.position.move_toward(arrow_destination, float(timing.projectile_speed) * delta)
	if arrow.position.is_equal_approx(arrow_destination):
		hits += 1
		last_hit_target = arrow_target
		last_message = "命中 %d 号靶。" % (arrow_target + 1)
		arrow.queue_free()
		arrow = null
		update_hud()


func reset_range() -> void:
	if is_instance_valid(arrow):
		arrow.queue_free()
		arrow = null
	stamina = PRACTICE_STAMINA
	phase = Phase.READY
	cooldown = 0.0
	hits = 0
	last_hit_target = -1
	shots = 0
	face_target(selected)
	play_clip("idle")
	last_message = "练习已重置。"
	update_hud()


func add_box(size: Vector3, tint: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	node.mesh = shape
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	node.material_override = material
	add_child(node)
	return node


func build_range() -> void:
	add_box(Vector3(28, 0.1, 32), Color("#283932")).position = Vector3(0, -0.06, -9)
	add_box(Vector3(12, 0.02, 26), Color("#43534a")).position = Vector3(0, -0.01, -8)
	add_box(Vector3(9, 0.012, 0.07), Color("#d2b680")).position = Vector3(0, 0.01, 0.55)
	for index in range(TARGETS.size()):
		var base: Vector3 = TARGETS[index]
		add_box(Vector3(0.14, 1.5, 0.14), Color("#665445")).position = base + Vector3.UP * 0.75
		add_box(Vector3(1.10, 1.10, 0.16), Color("#c9ad78")).position = base + Vector3.UP * TARGET_HEIGHT
		var face := add_box(Vector3(0.74, 0.74, 0.03), Color("#4a625c"))
		face.position = base + Vector3(0, TARGET_HEIGHT, 0.09)
		chest_faces.append(face)
		add_box(Vector3(0.24, 0.24, 0.04), Color("#ede0b5")).position = face.position + Vector3.BACK * 0.025
		var label := Label3D.new()
		label.text = "%d  /  %d m" % [index + 1, roundi(base.length())]
		label.font_size = 44
		label.pixel_size = 0.008
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position = base + Vector3.UP * 2.15
		add_child(label)


func build_controls(female: bool) -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var panel := PanelContainer.new()
	panel.position = Vector2(20, 18)
	canvas.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(margin)
	var rows := VBoxContainer.new()
	margin.add_child(rows)
	var title := Label.new()
	title.text = "弓术试射 · 190540  /  %s" % ("女角色" if female else "男角色")
	title.add_theme_font_size_override("font_size", 22)
	rows.add_child(title)
	var buttons := HBoxContainer.new()
	rows.add_child(buttons)
	for index in range(TARGETS.size()):
		var button := Button.new()
		button.text = "%d · %d 米" % [index + 1, roundi(TARGETS[index].length())]
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(select_target.bind(index))
		buttons.add_child(button)
		controls.append(button)
	status = Label.new()
	status.custom_minimum_size.x = 310
	rows.add_child(status)
	var help := Label.new()
	help.text = "1–3 选靶     空格 放箭     R 重置     Esc 退出"
	help.modulate = Color("#b9c8ca")
	rows.add_child(help)


func update_hud() -> void:
	status.text = "体力 %d   ·   发箭 %d   ·   命中 %d\n%s" % [stamina, shots, hits, last_message]
	for index in range(controls.size()):
		var tint := Color("#d39849") if index == selected else Color("#4a625c")
		if index == last_hit_target:
			tint = Color("#80bd87")
		chest_faces[index].material_override.albedo_color = tint
		controls[index].modulate = Color("#ffdc96") if index == selected else Color.WHITE


func run_checks(female: bool) -> void:
	const STEP := 1.0 / 60.0
	var ok := arrow_bone >= 0 and is_instance_valid(model.sword)
	select_target(2)
	ok = not shoot() and shots == 0 and stamina == PRACTICE_STAMINA and "超出技能射程" in last_message and ok
	select_target(0)
	ok = shoot() and not shoot() and ok
	# 施放途中切换标靶，已发起的箭仍属于原目标。
	select_target(1)
	for tick in range(40):
		advance_combat(STEP)
	ok = animation.current_animation == "bow_idle" and shots == 0 and ok
	advance_combat(STEP)
	ok = phase == Phase.CAST and shots == 0 and ok
	advance_combat(STEP)
	ok = phase == Phase.FIRE and shots == 0 and ok
	advance_combat(STEP)
	var launch_ok := shots == 1 and hits == 0 and arrow_target == 0 and is_instance_valid(arrow)
	var launch_ahead := 0.0
	if launch_ok:
		launch_ahead = arrow.position.slide(Vector3.UP).dot(TARGETS[0].normalized())
	ok = launch_ok and launch_ahead > 0.0 and ok
	var flight_ticks := 0
	while is_instance_valid(arrow) and flight_ticks < 60:
		advance_combat(STEP)
		flight_ticks += 1
	ok = hits == 1 and flight_ticks > 0 and flight_ticks < 60 and not shoot() and ok
	for tick in range(60):
		advance_combat(STEP)
	ok = shoot() and locked_target == 1 and ok
	for tick in range(100):
		advance_combat(STEP)
	ok = hits == 2 and shots == 2 and stamina == 20 and ok
	stamina = 4
	ok = not shoot() and shots == 2 and ok
	print("BOW 190540 ", "PASS" if ok else "FAIL", " female=", female, " shots=", shots,
		" hits=", hits, " first_flight_ticks=", flight_ticks, " arrow_bone=", arrow_bone,
		" launch_ahead_m=", snappedf(launch_ahead, 0.001))
	reset_range()
	get_tree().quit(0 if ok else 1)


func capture_frames(female: bool) -> void:
	var prefix := "res://female" if female else "res://male"
	await get_tree().process_frame
	var press := InputEventKey.new()
	press.physical_keycode = KEY_SPACE
	press.pressed = true
	Input.parse_input_event(press)
	await get_tree().create_timer(0.48).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(prefix + "_cast.png")
	await get_tree().create_timer(0.38).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(prefix + "_arrow.png")
	await get_tree().create_timer(0.50).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(prefix + "_hit.png")
	get_tree().quit(0 if hits == 1 else 1)

