extends SubViewportContainer

const REED_HUNT = preload("res://reed_hunt.gd")
const PLAINS_ENTRY = preload("res://plains_entry.gd")
const PLAINS_STREAM = preload("res://plains_chunk_stream.gd")
const PLAINS_LOOK = preload("res://plains_render_profile.gd")
const MONSTER_INTEREST = preload("res://monster_interest.gd")

const CAMERA_DISTANCE := 4.8
const CAMERA_MASK := 1 | 2 | 4 | 8 | 16
const CAMERA_MARGIN := 0.22
const SNAPSHOT_BUFFER_TICKS := 8.0
const SERVER_TICKS_PER_SECOND := 60.0
const CAMERA_HEIGHT_RESPONSE := 10.0
const STAIR_VISUAL_HEIGHT_RESPONSE := 16.0
const STAIR_VISUAL_MAX_OFFSET := 0.14
const RUN_START_SPEED := 0.9
const RUN_STOP_SPEED := 0.65
const RUN_REFERENCE_SPEED := 7.0
var scene: Node3D
var camera: Camera3D
var rig_script: GDScript
var local_player_rig_path := "res://rig_probe.json"
var saw_local_source_bow := false
var monster_stages := {}
var pirate_sword_parts: Array
var monster_size_multiplier := 1.0
var actors := {}
var monster_views := {}
var basic_hit_feedback := {}
var hit_streams := {}
var hit_textures := {}
var selected_monster := ""
var monster_id := ""
var retiring_monsters := {}
var monster_reuses := 0
var monster_releases := 0
var identity := ""
var seen_run := false
var seen_attack := false
var seen_break := false
var seen_death := false
var saw_peer := false
var newest_tick := -1.0
var render_tick := 0.0
var camera_focus_height := NAN
var camera_yaw := PI
var camera_pitch := deg_to_rad(16.0)
var camera_distance := CAMERA_DISTANCE
var has_predicted_move := false
var predicted_previous := Vector3.ZERO
var predicted_current := Vector3.ZERO
var predicted_offset := Vector3.ZERO
var hunt_data := {}
var hunt: Node3D
var hunt_loads := 0
var hunt_unloads := 0
var hunt_ready := false
var plains: Node3D
var plains_ready := false
var plains_loads := 0
var plains_unloads := 0
var plains_prop_meshes := {}
var plains_chunks: Node3D
var plains_digest := ""
var frame_times_enabled := false
var render_timers_enabled := false
var frame_times := {}
var frame_started_usec := 0
var frame_tags := PackedStringArray()
var stream_tail_frames := 0
var combat_sample_until := 0
var frame_origin_usec := 0
var sample_viewport := RID()
var sample_window := RID()
var frame_position := Vector3.ZERO
var frame_world_usec := 0
var frame_network_usec := 0
var frame_physics_usec := 0
var frame_physics_steps := 0
var frame_slowest_message := ""
var frame_slowest_message_usec := 0
var frame_rig_kind := ""
var frame_rig_usec := 0
var rig_mounts := {}
var last_sample_event := ""
var last_sample_event_usec := 0
var render_draw_started_usec := 0
var render_draw_finished_usec := 0
var frame_draw_usec := 0
var long_frames: Array[Dictionary] = []
var render_cpu_observed := 0
var render_gpu_observed := 0


func setup(map: Node3D, terrain: Dictionary) -> void:
	const FEEDBACK := "res://basic_hit_feedback.json"
	if FileAccess.file_exists(FEEDBACK):
		var feedback: Variant = JSON.parse_string(FileAccess.get_file_as_string(FEEDBACK))
		if feedback is Dictionary:
			basic_hit_feedback = feedback
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	add_child(viewport)
	if frame_times_enabled:
		RenderingServer.frame_pre_draw.connect(begin_frame_draw)
		RenderingServer.frame_post_draw.connect(end_frame_draw)
		if render_timers_enabled:
			sample_viewport = viewport.get_viewport_rid()
			sample_window = get_viewport().get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(sample_viewport, true)
			RenderingServer.viewport_set_measure_render_time(sample_window, true)
	scene = Node3D.new()
	viewport.add_child(scene)
	map.data = terrain
	map.add_terrain(0, int(terrain.height) - 1, scene, true, "--play-field" in OS.get_cmdline_user_args())
	map.add_source_meshes(scene, true)
	if "--play-field" in OS.get_cmdline_user_args():
		hunt_data = terrain
		if terrain.has("plains"):
			if terrain.plains.has("quest_markers"):
				plains_chunks = PLAINS_STREAM.new()
				plains_chunks.configure(terrain, plains_digest)
				scene.add_child(plains_chunks)
			else:
				plains_prop_meshes = PLAINS_ENTRY.prepare_prop_meshes(map, terrain)
		camera_yaw = 0.0
		var connector := REED_HUNT.new()
		scene.add_child(connector)
		connector.add_city_ramp(true)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_energy = 1.25
	scene.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("36464c")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("cfdbdc")
	world.environment.ambient_light_energy = 0.65
	if "--play-hunt-demo" in OS.get_cmdline_user_args():
		var sky_material := ProceduralSkyMaterial.new()
		sky_material.sky_top_color = Color("526c88")
		sky_material.sky_horizon_color = Color("b9c1c0")
		sky_material.ground_horizon_color = Color("b9c1c0")
		sky_material.ground_bottom_color = Color("515851")
		var sky := Sky.new()
		sky.sky_material = sky_material
		world.environment.sky = sky
		world.environment.background_mode = Environment.BG_SKY
	scene.add_child(world)
	camera = Camera3D.new()
	camera.fov = 66.0
	camera.near = 0.05
	if plains_chunks != null:
		PLAINS_LOOK.configure(world.environment, sun, camera)
	scene.add_child(camera)
	camera.position = camera_direction() * CAMERA_DISTANCE
	camera.look_at(Vector3.ZERO)
	camera.current = true
	var smith: Array = terrain.markers.smith.position
	var marker := Label3D.new()
	marker.position = Vector3(smith[0], smith[1] + 1.6, smith[2])
	marker.text = "板甲工匠"
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.font_size = 36
	marker.modulate = Color("edcf8c")
	scene.add_child(marker)
	rig_script = load("res://b2_rig_view.gd")
	if "--play-hunt-demo" in OS.get_cmdline_user_args():
		add_hunt_npc(Vector3(smith[0], smith[1], smith[2]))
		var guide: Vector3 = map.b2_floor_at(float(terrain.walk_x) + 1.5, REED_HUNT.START_Z)
		if guide.is_finite():
			add_hunt_npc(guide)
			var guide_label := marker.duplicate() as Label3D
			guide_label.position = guide + Vector3.UP * 1.85
			guide_label.text = "城门向导"
			scene.add_child(guide_label)
	var kinds := ["creepwarrior", "darkbinder"]
	if "--play-plains-source-quest" in OS.get_cmdline_user_args():
		kinds.append("spider03")
		var point: Vector3 = map.as_vector(terrain.plains.quest_markers.quest_npc.position)
		add_source_randy(point)
	if "--play-early-guide" in OS.get_cmdline_user_args():
		kinds.append_array(["wolf2", "wolf_boss", "goblin_pawn", "walking_tree", "skeleton_fighter", "bear"])
	for kind: String in kinds:
		var path: String = rig_script.monster_scene_path(kind)
		if not ResourceLoader.exists(path, "PackedScene"):
			continue
		var baked := ResourceLoader.load(path, "PackedScene") as PackedScene
		if baked != null and baked.can_instantiate() and baked.get_meta("source_sha256", "") == FileAccess.get_sha256(rig_script.monster_json_path(kind)):
			monster_stages[kind] = baked
		else:
			push_warning("怪物预制资源需要重建：%s" % path)


func add_hunt_npc(point: Vector3) -> void:
	# 先使用已导入的共用基体验证人物站位和交互。各 NPC 专属基体另接。
	var model := add_rig("", point)
	if model.sword != null:
		model.sword.hide()
	for slot in ["chest", "legs", "feet"]:
		model.set_armor_piece(slot, true)
	model.player.play("idle")


func add_source_randy(point: Vector3) -> void:
	var model := add_rig("", point, "res://plains_randy_rig.json")
	var label := Label3D.new()
	label.position.y = 1.85
	label.text = "兰迪 · 泰雷斯任务"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color("edcf8c")
	label.visibility_range_end = 35.0
	model.add_child(label)


func setup_copper_route(route: Dictionary) -> void:
	pirate_sword_parts = JSON.parse_string(FileAccess.get_file_as_string("res://pirate_sword_mesh.json"))
	var point := world_point(route.smith)
	add_hunt_npc(point)
	add_copper_label(scene, point + Vector3.UP * 1.9, "武器工匠 · 艾因德尔")
	if route.has("vendor"):
		var vendor := world_point(route.vendor)
		add_hunt_npc(vendor)
		add_copper_label(scene, vendor + Vector3.UP * 1.9, "武器商人 · 诺亚")
	for smith: Dictionary in route.get("outfit_smiths", {}).values():
		var smith_point := world_point(smith.position)
		add_hunt_npc(smith_point)
		add_copper_label(scene, smith_point + Vector3.UP * 1.9, smith.title)
	var ore_parts: Array = JSON.parse_string(FileAccess.get_file_as_string("res://copper_vein_mesh.json"))
	var builder: Node3D = rig_script.new()
	for site: String in route.sites:
		var position: Array = route.sites[site]
		var title: String = route.get("titles", {}).get(site, "泰雷斯矿点")
		if title not in ["泰雷斯矿点", "泰雷斯富矿点"]:
			add_copper_label(scene, world_point(position) + Vector3.UP, title + " · F")
			continue
		var ore := Node3D.new()
		ore.position = world_point(position)
		# 源静态分件采用与人物相同的厘米、Z 向上换算。
		ore.basis = Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP).scaled(Vector3.ONE * 0.01)
		scene.add_child(ore)
		for part: Dictionary in ore_parts:
			builder.add_mesh(ore, part)
		add_copper_label(scene, ore.position + Vector3.UP * 1.2, title + " · F")
	builder.free()


func add_copper_label(parent: Node3D, point: Vector3, title: String) -> void:
	var label := Label3D.new()
	label.position = point
	label.text = title
	label.modulate = Color("edcf8c")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.visibility_range_end = 28.0
	parent.add_child(label)


func sync_state(state: Dictionary, local_id: String) -> void:
	identity = local_id
	var tick := float(state.tick)
	if tick <= newest_tick:
		return
	if newest_tick < 0.0:
		render_tick = tick - SNAPSHOT_BUFFER_TICKS
	newest_tick = tick
	for actor: String in actors.keys():
		if not state.positions.has(actor):
			actors[actor].model.queue_free()
			actors.erase(actor)
			if actor == identity:
				camera_focus_height = NAN
	for actor: String in state.positions:
		var point := world_point(state.positions[actor])
		if not actors.has(actor):
			var model := add_rig("", point, local_player_rig_path if actor == identity else "res://rig_probe.json")
			if "--play-hunt-demo" in OS.get_cmdline_user_args():
				# 开局服装只用于角色外观，制作所得手套继续由装备快照控制。
				for slot in ["chest", "feet"]:
					model.set_armor_piece(slot, true)
			var label := Label3D.new()
			label.text = "你" if actor == identity else "队友"
			label.position.y = 2.1
			label.modulate = Color("9defd9") if actor == identity else Color("b1c4ff")
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			# 穿过城门时屋顶可能挡住模型，仍显示本人位置标记。
			label.no_depth_test = actor == identity
			model.add_child(label)
			actors[actor] = {"model": model, "samples": [], "attack_until": 0, "source_attack": false, "hands": false}
		var entry: Dictionary = actors[actor]
		set_weapon(entry, state.get("weapons", {}).get(actor, ""), state.get("pirate_sword_equipped", {}).get(actor, false))
		if actor == identity:
			update_local_guard(entry, state.get("guard_action_id", ""), state.get("guard_shield_item_id", ""))
		var samples: Array = entry.samples
		samples.append({"position": point, "tick": tick})
		if samples.size() > 12:
			samples.pop_front()
		var wearing: bool = state.get("hands_equipped", {}).get(actor, false)
		if wearing != entry.hands:
			entry.model.set_armor_piece("hands", wearing)
			entry.hands = wearing
	saw_peer = saw_peer or actors.size() == 2
	monster_id = state.combat_target
	if state.has("visible_monsters"):
		for id: String in monster_views.keys():
			if not state.visible_monsters.has(id):
				remove_monster_view(id, false)
		for view: Dictionary in state.visible_monsters.values():
			sync_monster(view)
	else:
		# 旧版单怪快照仍可用于本机连接校验。
		for id: String in monster_views.keys():
			if id != monster_id:
				remove_monster_view(id, true)
		if not monster_id.is_empty():
			sync_monster(state)


func sync_monster(state: Dictionary) -> void:
	var id: String = state.combat_target
	var position := world_point(state.monster_position_cm)
	if not monster_views.has(id):
		monster_views[id] = mount_monster_view(id, state.monster_role, position, float(state.get("rig_scale", 1.0)),
			float(state.get("size_multiplier", monster_size_multiplier)), state.get("rig", ""))
	var entry: Dictionary = monster_views[id]
	var model: Node3D = entry.model
	if state.get("regional", false):
		var samples: Array = entry.get_or_add("samples", [])
		if samples.is_empty() or samples.back().tick < newest_tick:
			samples.append({"position": position, "tick": newest_tick})
		if samples.size() > 12:
			samples.pop_front()
	else:
		model.position = position
	if state.monster_broken and model.base_parts.has("b_parts_01"):
		model.base_parts.b_parts_01.hide()
	var title := "精英 · 角已破" if state.monster_broken else ("精英" if state.monster_role == "elite" else "狩猎目标")
	if state.get("regional", false):
		title = "苔蜘蛛" if state.monster_role == "spider03" else "猎物 " + id
	if not String(state.get("monster_title", "")).is_empty():
		title = state.monster_title
	var health_text := "%s  %d HP" % [title, state.monster_hp]
	if entry.label.text != health_text:
		entry.label.text = health_text


func mount_monster_view(id: String, role: String, position: Vector3, rig_scale := 1.0,
		size_multiplier := -1.0, source_rig := "") -> Dictionary:
	var parked: Dictionary = retiring_monsters.get(id, {})
	if not parked.is_empty():
		parked.tween.kill()
		retiring_monsters.erase(id)
		parked.erase("tween")
		parked.erase("samples")
		parked.model.position = position
		parked.model.show()
		set_monster_opacity(1.0, parked.model)
		monster_reuses += 1
		return parked
	var kind := "darkbinder" if role == "elite" else "creepwarrior"
	if role == "spider03" or role.begins_with("trial_"):
		kind = "spider03"
	if not source_rig.is_empty():
		kind = source_rig
	if size_multiplier <= 0.0:
		size_multiplier = monster_size_multiplier
	var model := add_rig(kind, position)
	model.scale = Vector3.ONE * size_multiplier * rig_scale
	var label := Label3D.new()
	label.position.y = 4.2 if kind == "darkbinder" else 2.8
	if kind == "spider03":
		label.position.y = 1.35
	# 标签跟随头顶落点，文字保持原有阅读大小。
	label.scale = Vector3.ONE / (size_multiplier * rig_scale)
	label.modulate = Color("ffc9a9")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	model.add_child(label)
	return {"model": model, "label": label, "role": role, "occluding": false}


func remove_monster_view(id: String, keep_death: bool) -> void:
	if not monster_views.has(id):
		return
	var entry: Dictionary = monster_views[id]
	monster_views.erase(id)
	if monster_id == id:
		monster_id = ""
	var model: Node3D = entry.model
	entry.label.hide()
	if keep_death:
		get_tree().create_timer(0.8).timeout.connect(model.queue_free)
		return
	var tween := create_tween()
	entry.tween = tween
	retiring_monsters[id] = entry
	tween.tween_method(set_monster_opacity.bind(model), 0.30 if entry.occluding else 1.0, 0.0, MONSTER_INTEREST.FADE_SECONDS)
	entry.occluding = false
	tween.tween_callback(model.hide)
	tween.tween_interval(MONSTER_INTEREST.RELEASE_SECONDS - MONSTER_INTEREST.FADE_SECONDS)
	tween.tween_callback(release_monster_view.bind(id))


func monster_model(id: String) -> Node3D:
	return monster_views.get(id, {}).get("model")


func select_monster(id: String) -> void:
	if monster_views.has(selected_monster):
		monster_views[selected_monster].label.modulate = Color("ffc9a9")
	selected_monster = id
	if monster_views.has(id):
		monster_views[id].label.modulate = Color("ffe374")


func pick_monster(mouse: Vector2, targets: Array[String]) -> String:
	var point := get_global_transform_with_canvas().affine_inverse() * mouse
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return ""
	# 子视口可能按窗口大小缩放，点击位置转换到相机的像素坐标。
	point *= camera.get_viewport().get_visible_rect().size / size
	var selected := ""
	var best := INF
	for id: String in targets:
		var entry: Dictionary = monster_views.get(id, {})
		if entry.is_empty() or entry.occluding or not entry.model.visible:
			continue
		var feet: Vector3 = entry.model.global_position
		var overhead: Vector3 = entry.label.global_position
		var center := feet.lerp(overhead, 0.5)
		if camera.is_position_behind(center):
			continue
		var top := camera.unproject_position(overhead)
		var bottom := camera.unproject_position(feet)
		var height := top.distance_to(bottom)
		var radius := clampf(height * 0.5, 16.0, 75.0)
		var distance := Geometry2D.get_closest_point_to_segment(point, top, bottom).distance_to(point) / radius
		if distance > 1.0 or distance >= best:
			continue
		var ray := PhysicsRayQueryParameters3D.create(camera.global_position, center, CAMERA_MASK)
		if not camera.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			continue
		best = distance
		selected = id
	return selected


func release_monster_view(id: String) -> void:
	var parked: Dictionary = retiring_monsters[id]
	parked.model.queue_free()
	retiring_monsters.erase(id)
	monster_releases += 1


func set_monster_opacity(alpha: float, model: Node3D) -> void:
	for mesh: MeshInstance3D in model.base_parts.values():
		var material := mesh.material_override as StandardMaterial3D
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if alpha < 1.0 \
			else int(mesh.get_meta("base_transparency", BaseMaterial3D.TRANSPARENCY_DISABLED))
		var color := material.albedo_color
		color.a = alpha
		material.albedo_color = color


func add_rig(kind: String, point: Vector3, player_rig_path := "res://rig_probe.json") -> Node3D:
	var started := Time.get_ticks_usec() if frame_times_enabled else 0
	var model := rig_script.new() as Node3D
	model.embedded = true
	model.monster = kind
	model.player_rig_path = player_rig_path
	model.packed_stage = monster_stages.get(kind)
	model.position = point
	scene.add_child(model)
	if frame_times_enabled:
		frame_rig_kind = "player" if kind.is_empty() else kind
		var elapsed := Time.get_ticks_usec() - started
		frame_rig_usec += elapsed
		if not rig_mounts.has(frame_rig_kind):
			rig_mounts[frame_rig_kind] = {"count": 0, "baked": 0, "max_ms": 0.0}
		var mounts: Dictionary = rig_mounts[frame_rig_kind]
		mounts.count += 1
		mounts.baked += int(model.packed_stage != null)
		mounts.max_ms = maxf(mounts.max_ms, elapsed / 1000.0)
	return model


func set_weapon(entry: Dictionary, weapon: String, pirate := false) -> void:
	if weapon == entry.get("weapon", "") and pirate == entry.get("pirate", false):
		return
	entry.weapon = weapon
	entry.pirate = pirate
	var model: Node3D = entry.model
	for extra: String in model.extra_weapon_meshes:
		for piece: MeshInstance3D in model.extra_weapon_meshes[extra]:
			piece.visible = extra == weapon
	if model.sword != null:
		if weapon == "W_0001" and pirate and not entry.has("pirate_mesh"):
			var blade := Node3D.new()
			model.sword.get_parent().add_child(blade)
			for part: Dictionary in pirate_sword_parts:
				model.add_mesh(blade, part)
			entry.pirate_mesh = blade
		model.sword.visible = weapon in ["", "W_0001"] and not pirate
		if entry.has("pirate_mesh"):
			entry.pirate_mesh.visible = weapon == "W_0001" and pirate
	if model.trial_bow != null:
		model.trial_bow.visible = weapon == "W_0002"
		if actors.get(identity, {}).get("model") == model and model.trial_bow.visible \
				and model.trial_bow.get_child_count() > 0:
			saw_local_source_bow = true
		return
	if not entry.has("bow") and weapon == "W_0002":
		var bow := Node3D.new()
		var wood := Color("ad703b")
		var string_color := Color("e7d9b8")
		var top := Vector3(0, 0.54, -0.10)
		var bottom := Vector3(0, -0.54, -0.10)
		var shoulder := Vector3(0, 0.30, 0.015)
		var foot := Vector3(0, -0.30, 0.015)
		for points: Array in [[top, shoulder], [shoulder, Vector3.ZERO], [Vector3.ZERO, foot], [foot, bottom]]:
			add_rod(bow, points[0], points[1], 0.019, wood)
		add_rod(bow, top, bottom, 0.004, string_color)
		model.add_child(bow)
		entry.bow = bow
		entry.bow_hand = model.rig.find_bone("Bip01 L Hand")
	if entry.has("bow"):
		entry.bow.visible = weapon == "W_0002"


func add_rod(parent: Node3D, from: Vector3, to: Vector3, radius: float, color: Color) -> Node3D:
	var display := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = from.distance_to(to)
	mesh.radial_segments = 8
	display.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	display.material_override = material
	display.position = (from + to) * 0.5
	display.quaternion = Quaternion(Vector3.UP, (to - from).normalized())
	parent.add_child(display)
	return display


func show_arrow(event: Dictionary) -> void:
	var from := world_point(event.from_cm)
	var to := world_point(event.to_cm)
	var element: String = event.get("spell_element", "")
	if (event.get("source_action_id") == "190540" or not element.is_empty()) and actors.has(event.actor):
		var model: Node3D = actors[event.actor].model
		var socket: int = model.rig.find_bone("dummy_ef_proj_02")
		if socket >= 0:
			from = model.rig.to_global(model.rig.get_bone_global_pose(socket).origin)
	var direction := from.direction_to(to)
	if direction.is_zero_approx():
		return
	var arrow := Node3D.new()
	scene.add_child(arrow)
	if element.is_empty():
		add_rod(arrow, -direction * 0.55, Vector3.ZERO, 0.015, Color("f4c872"))
	else:
		var color := Color("89ddff") if element == "CR" else Color("ff742c")
		add_rod(arrow, -direction * 0.65, Vector3.ZERO, 0.065, color)
	arrow.position = from
	var fly := arrow.create_tween()
	if event.get("guided", false):
		var target_id: String = event.instance
		var target := monster_model(target_id)
		var target_offset := to - target.position if is_instance_valid(target) else Vector3.ZERO
		fly.tween_method(func(ratio: float) -> void:
			var current := monster_model(target_id)
			var destination := current.position + target_offset if is_instance_valid(current) else to
			arrow.position = from.lerp(destination, ratio),
			0.0, 1.0, float(event.flight_seconds))
	else:
		fly.tween_property(arrow, "position", to, float(event.flight_seconds))
	fly.tween_callback(arrow.queue_free)


func show_hit_damage(event: Dictionary) -> Label3D:
	var monster := monster_model(event.instance)
	if not is_instance_valid(monster):
		return null
	var label := Label3D.new()
	label.text = str(int(event.damage))
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 42
	label.outline_size = 9
	label.modulate = Color("ffdb86")
	scene.add_child(label)
	label.global_position = monster.global_position + Vector3.UP * (0.8 + 2.7 * monster.scale.y)
	var drift := label.create_tween().set_parallel()
	drift.tween_property(label, "position:y", label.position.y + 0.65, 0.85)
	drift.tween_property(label, "modulate:a", 0.0, 0.35).set_delay(0.5)
	drift.chain().tween_callback(label.queue_free)
	return label


func play_massive_strike_hit(monster: Node3D) -> void:
	var point := monster.global_position + Vector3.UP * monster.scale.y
	play_hit_flash("res://hunt_textures/massive_strike_impact.png", point, 0.1,
		Color(1.0, 0.984, 0.851), "MassiveStrikeImpactFlash")
	play_hit_audio("res://hunt_audio/massive_strike_hit.wav", point, 1.0, "MassiveStrikeHitAudio")


func play_source_hit(event: Dictionary, monster: Node3D) -> void:
	var action: String = event.get("source_action_id", "")
	var profile: Dictionary = basic_hit_feedback.get(action, {})
	var point := monster.global_position + Vector3.UP * monster.scale.y
	var role: String = monster_views.get(event.instance, {}).get("role", "")
	var prefix := "BasicHit" if event.get("skill_id", "").is_empty() else "SkillHit"
	var audio_by_weapon: Dictionary = profile.get("audio_by_weapon", {})
	var audio: Dictionary = audio_by_weapon.get(event.get("weapon_id", ""), profile.get("audio_by_role", {})).get(role, {})
	if not audio.is_empty():
		play_hit_audio(audio.path, point, float(audio.volume), prefix + "Audio_" + action)
	for layer: Dictionary in profile.get("sounds", []):
		play_hit_audio(layer.path, point, float(layer.volume), prefix + "EffectAudio_" + action)
	var flash: Dictionary = profile.get("flash", {})
	if flash.is_empty():
		return
	# 单张精灵放在朝镜头的受击面，避免埋进模型内部。
	var surface := point + point.direction_to(camera.global_position) * (0.8 * monster.scale.y)
	var flash_name := prefix + "Flash_" + action
	var delay := float(flash.start_seconds)
	if delay > 0.001:
		get_tree().create_timer(delay).timeout.connect(
			play_hit_flash.bind(flash.path, surface, float(flash.seconds), Color.WHITE, flash_name))
	else:
		play_hit_flash(flash.path, surface, float(flash.seconds), Color.WHITE, flash_name)


func play_hit_audio(path: String, point: Vector3, volume: float, node_name: String) -> void:
	if not hit_streams.has(path) and FileAccess.file_exists(path):
		hit_streams[path] = AudioStreamWAV.load_from_file(path)
	var stream: AudioStreamWAV = hit_streams.get(path)
	if stream == null:
		return
	var sound := AudioStreamPlayer3D.new()
	sound.name = node_name
	sound.stream = stream
	sound.volume_db = linear_to_db(volume)
	scene.add_child(sound)
	sound.global_position = point
	sound.finished.connect(sound.queue_free)
	sound.play()


func play_hit_flash(path: String, point: Vector3, seconds: float, color: Color, node_name: String) -> void:
	if not hit_textures.has(path) and FileAccess.file_exists(path):
		var image := Image.load_from_file(path)
		if image != null and not image.is_empty():
			hit_textures[path] = ImageTexture.create_from_image(image)
	var texture: Texture2D = hit_textures.get(path)
	if texture == null:
		return
	var flash := Sprite3D.new()
	flash.name = node_name
	flash.texture = texture
	flash.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	flash.shaded = false
	flash.pixel_size = 1.0 / float(texture.get_height())
	flash.material_override = StandardMaterial3D.new()
	var material: StandardMaterial3D = flash.material_override
	material.albedo_texture = flash.texture
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	scene.add_child(flash)
	flash.global_position = point
	var fade := flash.create_tween()
	fade.tween_property(material, "albedo_color:a", 0.0, seconds)
	fade.tween_callback(flash.queue_free)


func play_source_spell(entry: Dictionary, event: Dictionary) -> void:
	var player: AnimationPlayer = entry.model.player
	var release := String(event.weapon_id) + "_spell_" + String(event.get("spell_motion", "fire"))
	var casting := String(event.weapon_id) + "_spell_cast"
	if not player.has_animation(release):
		return
	entry.source_attack = true
	entry.spell_tick = int(event.tick)
	var cast := float(event.cast_seconds)
	if cast > 0.0 and player.has_animation(casting):
		player.play(casting, 0.0, player.get_animation(casting).length / cast)
		await get_tree().create_timer(cast).timeout
		if not is_instance_valid(player) or entry.get("spell_tick") != int(event.tick):
			return
	entry.source_attack = true
	player.play(release, 0.0, player.get_animation(release).length / float(event.act_seconds))


func combat_event(event: Dictionary) -> void:
	if frame_times_enabled:
		combat_sample_until = Time.get_ticks_msec() + 1000
	if event.type == "arrow_fired":
		show_arrow(event)
	var monster := monster_model(event.get("instance", ""))
	if event.type == "hit" and event.get("skill_id") == "S_10601" and event.get("weapon_id") == "W_0001" \
			and is_instance_valid(monster):
		play_massive_strike_hit(monster)
	if (event.type == "hit" and int(event.damage) > 0
			and is_instance_valid(monster) and basic_hit_feedback.has(event.get("source_action_id", ""))):
		play_source_hit(event, monster)
	if event.type == "monster_resolve" and event.has("guard") and event.get("target") == identity and actors.has(identity):
		var entry: Dictionary = actors[identity]
		var guard_prefix: String = guard_animation_prefix(event.get("guard_action_id", ""))
		var clip := guard_prefix + "_block"
		if not guard_prefix.is_empty() and not entry.source_attack and entry.model.player.has_animation(clip):
			entry.guard_prefix = guard_prefix
			entry.erase("guard_release")
			entry.model.player.speed_scale = 1.0
			entry.model.player.stop()
			entry.model.player.play(clip)
	if event.type in ["bow_basic_aim", "bow_basic_aim_end"] and actors.has(event.actor):
		var bow_entry: Dictionary = actors[event.actor]
		if bow_entry.model.trial_bow != null:
			if event.type == "bow_basic_aim":
				bow_entry.bow_basic_aim = true
				if is_instance_valid(monster):
					var offset: Vector3 = monster.position - bow_entry.model.position
					if Vector2(offset.x, offset.z).length_squared() > 0.0001:
						bow_entry.model.rotation.y = player_yaw(offset)
				bow_entry.model.player.play("bow_cast", 0.0, bow_entry.model.data.trial_bow.speed.cast)
			else:
				bow_entry.erase("bow_basic_aim")
				bow_entry.model.player.stop()
		return
	if event.type == "attack_started" and actors.has(event.actor):
		var entry: Dictionary = actors[event.actor]
		if event.has("aim"):
			entry.model.rotation.y = player_yaw(Vector3(event.aim[0], 0.0, event.aim[1]))
		elif is_instance_valid(monster):
			var offset: Vector3 = monster.position - entry.model.position
			if Vector2(offset.x, offset.z).length_squared() > 0.0001:
				entry.model.rotation.y = player_yaw(offset)
		entry.model.player.stop()
		entry.model.player.clear_queue()
		entry.model.player.speed_scale = 1.0
		entry.erase("guard_prefix")
		entry.erase("guard_release")
		if (event.get("source_action_id") == "190540" or event.get("project_bow", false)) and entry.model.trial_bow != null:
			entry.bow_trial_elapsed = 0.0
			entry.bow_trial_cast = float(event.cast_seconds)
			entry.bow_trial_end = float(event.cast_seconds) + float(event.act_seconds)
			entry.source_attack = true
			entry.model.player.play("bow_cast", 0.0, entry.model.data.trial_bow.speed.cast)
			seen_attack = true
			return
		if event.get("source_action_id") == "106001" and entry.model.trial_bow != null:
			entry.erase("bow_basic_aim")
			entry.bow_trial_elapsed = 0.0
			entry.bow_trial_cast = 0.0
			entry.bow_trial_end = float(event.act_seconds)
			entry.source_attack = true
			entry.model.player.play("bow_fire", 0.0, entry.model.data.trial_bow.speed.fire)
			seen_attack = true
			return
		var weapon: String = event.get("weapon_id", "")
		var basic_clip := weapon + "_atk1"
		if event.get("skill_id", "").is_empty() and entry.model.player.has_animation(basic_clip):
			var length: float = entry.model.player.get_animation(basic_clip).length
			entry.source_attack = true
			entry.model.player.play(basic_clip, 0.0, length / float(event.act_seconds))
			entry.model.player.queue(basic_clip + "_r")
			seen_attack = true
			return
		if event.get("skill_id") == "S_10601" and weapon in ["W_0001", "W_0003"] \
				and entry.model.player.has_animation("massive_strike"):
			entry.source_attack = true
			entry.model.player.play("massive_strike")
			seen_attack = true
			return
		if event.has("spell_element"):
			play_source_spell(entry, event)
			seen_attack = true
			return
		entry.erase("spell_tick")
		var defender_clip := "defender_" + String(event.get("source_motion", ""))
		if weapon in ["W_0005", "W_0007", "W_0008"]:
			defender_clip = weapon + "_" + String(event.get("source_motion", ""))
		if entry.model.player.has_animation(defender_clip):
			var clip_length: float = entry.model.player.get_animation(defender_clip).length
			entry.source_attack = true
			entry.model.player.play(defender_clip, 0.0, clip_length / float(event.act_seconds))
			seen_attack = true
			return
		var clip := "guard" if event.get("weapon_id") == "W_0002" else "attack"
		match event.get("source_action_id"):
			"101002": clip = "attack_second"
			"101003": clip = "attack_third"
			"101004": clip = "attack_fourth"
			"101005": clip = "attack_fifth"
		entry.model.player.play(clip)
		entry.source_attack = event.has("source_action_id") and entry.model.player.has_animation(clip + "_recovery")
		if entry.source_attack:
			entry.model.player.queue(clip + "_recovery")
		entry.attack_until = Time.get_ticks_msec() + 550
		seen_attack = true
	if is_instance_valid(monster):
		if event.type == "monster_windup" and monster.player.has_animation("attack"):
			if event.has("facing"):
				monster.rotation.y = player_yaw(Vector3(event.facing[0], 0, event.facing[1]))
			monster.player.play("attack")
		if event.type in ["part_break", "death"]:
			monster.apply_monster_event(event)
			seen_break = seen_break or event.type == "part_break"
			seen_death = seen_death or event.type == "death"


func sync_predicted_move(previous: Vector3, current: Vector3, correction: Vector3) -> void:
	has_predicted_move = true
	predicted_previous = previous
	predicted_current = current
	# 小误差在画面上衰减，碰撞胶囊立即使用校正后的坐标。
	predicted_offset = (predicted_offset + correction) if correction.length() < 1.0 else Vector3.ZERO


func _process(delta: float) -> void:
	if scene == null or not actors.has(identity):
		return
	if frame_times_enabled:
		sample_frame_interval()
	# 用服务端时刻匀速播放快照。网络短暂晚到时消耗缓冲，不对每个包重新减速。
	var buffered_ticks := newest_tick - render_tick
	var playback_rate := 1.0
	if buffered_ticks < 3.0:
		playback_rate = 0.85
	elif buffered_ticks > 12.0:
		playback_rate = 1.15
	render_tick = minf(render_tick + delta * SERVER_TICKS_PER_SECOND * playback_rate, newest_tick)
	for entry: Dictionary in monster_views.values():
		if not entry.has("samples"):
			continue
		var model: Node3D = entry.model
		var movement := interpolate_actor(entry.samples, model)
		if Vector2(movement.x, movement.z).length_squared() > 0.0004 and model.player.current_animation != "attack":
			model.rotation.y = lerp_angle(model.rotation.y, player_yaw(movement), 1.0 - exp(-22.0 * delta))
			if model.player.has_animation("run") and model.player.current_animation != "run":
				model.player.play("run")
		elif model.player.current_animation == "run":
			model.player.play("idle")
		if not model.player.is_playing():
			model.player.play("idle")
	predicted_offset *= exp(-16.0 * delta)
	var local_ground_height := 0.0
	for entry: Dictionary in actors.values():
		var model: Node3D = entry.model
		var previous_position := model.position
		var local: bool = model == actors[identity].model
		var movement: Vector3
		var locomotion_delta: Vector3
		if local and has_predicted_move:
			var fraction := Engine.get_physics_interpolation_fraction()
			model.position = predicted_previous.lerp(predicted_current, fraction) + predicted_offset
			movement = predicted_current - predicted_previous
			# 校正前后画面可能在移动。动画取该物理步的实际速度。
			locomotion_delta = movement * (delta * SERVER_TICKS_PER_SECOND)
		else:
			movement = interpolate_actor(entry.samples, model)
			locomotion_delta = model.position - previous_position
		if local:
			local_ground_height = model.position.y
		model.position.y = step_display_height(previous_position.y, model.position.y, movement.y, delta)
		if entry.has("bow_basic_aim"):
			if not model.player.is_playing():
				model.player.play("bow_idle", 0.0, model.data.trial_bow.speed.idle)
		elif entry.has("bow_trial_elapsed"):
			advance_bow_trial_pose(entry, delta)
		elif entry.source_attack and not model.player.is_playing():
			entry.source_attack = false
		var guard_anim := update_guard_pose(entry, locomotion_delta, delta)
		if not guard_anim and not entry.has("bow_basic_aim") and not entry.source_attack and Time.get_ticks_msec() >= entry.attack_until:
			update_locomotion(model, locomotion_delta, delta)
		if entry.has("bow") and entry.bow.visible and entry.bow_hand >= 0:
			var hand: Transform3D = model.rig.get_bone_global_pose(entry.bow_hand)
			entry.bow.position = model.to_local(model.rig.to_global(hand.origin))
	var focus: Vector3 = actors[identity].model.position + Vector3.UP * 1.25
	var player_position: Vector3 = actors[identity].model.position
	for entry: Dictionary in monster_views.values():
		entry.label.visible = player_position.distance_squared_to(entry.model.position) <= MONSTER_INTEREST.NAME_METRES ** 2
	update_hunt(focus.z)
	update_plains(Vector2(focus.x, focus.z))
	focus.y = local_ground_height + 1.25
	# 脚底保持权威坡面高度，镜头单独缓冲高度，减弱坡口和台阶的突然下沉。
	if is_nan(camera_focus_height) or absf(camera_focus_height - focus.y) > 2.0:
		camera_focus_height = focus.y
	else:
		camera_focus_height = lerpf(camera_focus_height, focus.y, 1.0 - exp(-CAMERA_HEIGHT_RESPONSE * delta))
	focus.y = camera_focus_height
	update_camera(focus, delta)

	if frame_times_enabled:
		var seam := float(hunt_data.z_offset)
		if absf(focus.z - seam) <= 6.0:
			frame_tags.append("seam")
		else:
			frame_tags.append("city" if focus.z > seam else "hunt")
		if hunt_data.has("plains") and absf(focus.z - REED_HUNT.south_edge(hunt_data)) <= 6.0:
			frame_tags.append("plains_seam")
		if Time.get_ticks_msec() < combat_sample_until:
			frame_tags.append("combat")
		frame_position = Vector3(focus.x, local_ground_height, focus.z)
		frame_world_usec = Time.get_ticks_usec() - frame_started_usec


func advance_bow_trial_pose(entry: Dictionary, delta: float) -> void:
	var player: AnimationPlayer = entry.model.player
	var speed: Dictionary = entry.model.data.trial_bow.speed
	var before: float = entry.bow_trial_elapsed
	entry.bow_trial_elapsed += delta
	if entry.bow_trial_elapsed >= entry.bow_trial_end:
		entry.erase("bow_trial_elapsed")
		entry.source_attack = false
		player.stop()
	elif before < entry.bow_trial_cast and entry.bow_trial_elapsed >= entry.bow_trial_cast:
		player.play("bow_fire", 0.0, speed.fire)
	elif entry.bow_trial_elapsed < entry.bow_trial_cast and not player.is_playing():
		player.play("bow_idle", 0.0, speed.idle)

func begin_frame_draw() -> void:
	render_draw_started_usec = Time.get_ticks_usec()


func end_frame_draw() -> void:
	render_draw_finished_usec = Time.get_ticks_usec()
	frame_draw_usec = render_draw_finished_usec - render_draw_started_usec


func sample_server_message(message: Dictionary, elapsed_usec: int) -> void:
	var kind: String = message.get("type", "")
	if kind == "S2C_CombatResult":
		kind += "/" + str(message.event.get("type", ""))
	if elapsed_usec > frame_slowest_message_usec:
		frame_slowest_message = kind
		frame_slowest_message_usec = elapsed_usec
	if kind not in ["S2C_StateSync", "S2C_AssetSnapshot", "S2C_Pong"]:
		last_sample_event = kind
		last_sample_event_usec = Time.get_ticks_usec()


func sample_frame_interval() -> void:
	var now := Time.get_ticks_usec()
	if frame_started_usec > 0:
		var elapsed := now - frame_started_usec
		for tag: String in frame_tags:
			if not frame_times.has(tag):
				frame_times[tag] = []
			frame_times[tag].append(elapsed)
		var render_cpu: Array[float] = []
		var render_gpu: Array[float] = []
		if render_timers_enabled:
			render_cpu.assign([RenderingServer.viewport_get_measured_render_time_cpu(sample_viewport),
				RenderingServer.viewport_get_measured_render_time_cpu(sample_window)])
			render_gpu.assign([RenderingServer.viewport_get_measured_render_time_gpu(sample_viewport),
				RenderingServer.viewport_get_measured_render_time_gpu(sample_window)])
			render_cpu_observed += int(render_cpu[0] > 0.0 or render_cpu[1] > 0.0)
			render_gpu_observed += int(render_gpu[0] > 0.0 or render_gpu[1] > 0.0)
		if elapsed > 33333:
			# 绘制信号之间有独立耗时，信号外的等待也要归入同一帧区间。
			var saw_draw := render_draw_finished_usec >= render_draw_started_usec and render_draw_started_usec >= frame_started_usec
			long_frames.append({
				"route_ms": (frame_started_usec - frame_origin_usec) / 1000.0,
				"frame_ms": elapsed / 1000.0,
				"tags": frame_tags,
				"position_m": [frame_position.x, frame_position.y, frame_position.z],
				"last_event": last_sample_event,
				"event_age_ms": (now - last_sample_event_usec) / 1000.0 if last_sample_event_usec > 0 else null,
				"slowest_message": frame_slowest_message,
				"slowest_message_ms": frame_slowest_message_usec / 1000.0,
				"rig_kind": frame_rig_kind,
				"rig_ms": frame_rig_usec / 1000.0,
				"world_ms": frame_world_usec / 1000.0,
				"network_ms": frame_network_usec / 1000.0,
				"physics_ms": frame_physics_usec / 1000.0,
				"physics_steps": frame_physics_steps,
				"draw_callbacks_ms": frame_draw_usec / 1000.0,
				"before_draw_ms": (render_draw_started_usec - frame_started_usec) / 1000.0 if saw_draw else null,
				"after_draw_ms": (now - render_draw_finished_usec) / 1000.0 if saw_draw else null,
				"render_setup_cpu_ms": RenderingServer.get_frame_setup_time_cpu(),
				"render_cpu_ms": render_cpu,
				"render_gpu_ms": render_gpu,
				"focused": DisplayServer.window_is_focused(),
			})
	else:
		frame_origin_usec = now
	frame_network_usec = 0
	frame_physics_usec = 0
	frame_physics_steps = 0
	frame_slowest_message = ""
	frame_slowest_message_usec = 0
	frame_rig_kind = ""
	frame_rig_usec = 0
	frame_draw_usec = 0
	# 这一帧的工作会反映在下一次 _process 到来时的间隔。
	frame_started_usec = now
	frame_tags = PackedStringArray(["route"])
	if stream_tail_frames > 0:
		frame_tags.append("after_stream")
		stream_tail_frames -= 1


func report_frame_times() -> void:
	frame_times_enabled = false
	RenderingServer.frame_pre_draw.disconnect(begin_frame_draw)
	RenderingServer.frame_post_draw.disconnect(end_frame_draw)
	if render_timers_enabled:
		RenderingServer.viewport_set_measure_render_time(sample_viewport, false)
		RenderingServer.viewport_set_measure_render_time(sample_window, false)
	var report := {}
	for tag: String in frame_times:
		var samples: Array = frame_times[tag]
		samples.sort()
		var count := samples.size()
		var over_33 := 0
		var over_50 := 0
		for sample: int in samples:
			over_33 += int(sample > 33333)
			over_50 += int(sample > 50000)
		report[tag] = {
			"frames": count,
			"p50_ms": samples[ceili(count * 0.50) - 1] / 1000.0,
			"p95_ms": samples[ceili(count * 0.95) - 1] / 1000.0,
			"p99_ms": samples[ceili(count * 0.99) - 1] / 1000.0,
			"max_ms": samples.back() / 1000.0,
			"over_33ms": over_33,
			"over_50ms": over_50,
		}
	print("PLAYABLE FRAME TIMES ", JSON.stringify(report))
	print("PLAYABLE FRAME TRACE ", JSON.stringify({
		"render_timers_enabled": render_timers_enabled,
		"rig_mounts": rig_mounts,
		"render_cpu_observed": render_cpu_observed,
		"render_gpu_observed": render_gpu_observed,
		"long_frames": long_frames,
	}))


func update_hunt(z: float) -> void:
	if hunt_data.is_empty():
		return
	var seam := float(hunt_data.z_offset)
	if hunt == null and z < seam + 22.0:
		hunt = REED_HUNT.new()
		scene.add_child(hunt)
	elif hunt != null and z > seam + 32.0:
		hunt.queue_free()
		hunt = null
		hunt_ready = false
		hunt_unloads += 1
		if frame_times_enabled:
			frame_tags.append("unload")
			stream_tail_frames = 8
	if hunt != null and not hunt_ready:
		if frame_times_enabled:
			frame_tags.append("build")
			frame_tags.append("build_%d" % hunt.scenery_stage)
		hunt_ready = hunt.advance_scenery(hunt_data)
		if hunt_ready:
			hunt_loads += 1
			if frame_times_enabled:
				stream_tail_frames = 8


func update_plains(point: Vector2) -> void:
	if not hunt_data.has("plains"):
		return
	if plains_chunks != null:
		var changes: int = plains_chunks.mounted_ground + plains_chunks.mounted_detail
		var released: int = plains_chunks.unloaded
		var lod_before: int = plains_chunks.lod_changes
		var overview_before: int = plains_chunks.overview_loads
		plains_chunks.advance(point)
		if frame_times_enabled:
			if changes != plains_chunks.mounted_ground + plains_chunks.mounted_detail:
				frame_tags.append("plains_chunk_mount")
			if released != plains_chunks.unloaded:
				frame_tags.append("plains_chunk_unload")
			if lod_before != plains_chunks.lod_changes:
				frame_tags.append("plains_prop_lod")
			if overview_before != plains_chunks.overview_loads:
				frame_tags.append("plains_overview_mount")
		return
	var z := point.y
	var seam := REED_HUNT.south_edge(hunt_data)
	if plains == null and z < seam + PLAINS_ENTRY.PRELOAD_DISTANCE:
		plains = PLAINS_ENTRY.new()
		plains.prop_meshes = plains_prop_meshes
		scene.add_child(plains)
	elif plains != null and z > seam + PLAINS_ENTRY.RELEASE_DISTANCE:
		plains.queue_free()
		plains = null
		plains_ready = false
		plains_unloads += 1
		if frame_times_enabled:
			frame_tags.append("plains_unload")
	if plains != null and not plains_ready:
		if frame_times_enabled:
			frame_tags.append("plains_build")
		plains_ready = plains.advance_scenery(hunt_data)
		plains_loads += int(plains_ready)


func guard_animation_prefix(action: String) -> String:
	return {"101050": "shield_guard", "101060": "weapon_guard",
		"102050": "shield_guard", "102060": "weapon_guard"}.get(action, "")


func update_local_guard(entry: Dictionary, action: String, shield_item_id: String) -> void:
	var model: Node3D = entry.model
	if model.training_shield != null:
		model.training_shield.visible = entry.weapon in ["W_0001", "W_0003"] and shield_item_id == "I_00000007"
	var prefix := guard_animation_prefix(action)
	if not prefix.is_empty() and not model.player.has_animation(prefix + "_idle"):
		prefix = ""
	var previous: String = entry.get("guard_prefix", "")
	if previous == prefix:
		return
	if not prefix.is_empty():
		entry.guard_prefix = prefix
		entry.erase("guard_release")
	else:
		entry.erase("guard_prefix")
		if not entry.source_attack and entry.weapon in ["W_0001", "W_0003"]:
			entry.guard_release = previous + "_end"
			model.player.speed_scale = 1.0
			model.player.play(entry.guard_release)


func update_guard_pose(entry: Dictionary, displacement: Vector3, delta: float) -> bool:
	var model: Node3D = entry.model
	var player: AnimationPlayer = model.player
	if entry.has("guard_release") and player.is_playing():
		return true
	entry.erase("guard_release")
	var prefix: String = entry.get("guard_prefix", "")
	if prefix.is_empty() or entry.source_attack:
		return false
	if player.current_animation == prefix + "_block" and player.is_playing():
		return true
	var speed := Vector2(displacement.x, displacement.z).length() / maxf(delta, 0.0001)
	var moving := speed >= RUN_START_SPEED
	if moving:
		model.rotation.y = lerp_angle(model.rotation.y, player_yaw(displacement), 1.0 - exp(-22.0 * delta))
	player.speed_scale = clampf(speed / RUN_REFERENCE_SPEED, 0.1, 1.2) if moving else 1.0
	var clip := prefix + ("_run_f" if moving else "_idle")
	if player.current_animation != clip:
		player.play(clip)
	return true


func update_locomotion(model: Node3D, displacement: Vector3, delta: float) -> void:
	# 按当前画面的水平位移驱动脚步，避免贴墙和刚停步时仍以全速跑动。
	var speed := Vector2(displacement.x, displacement.z).length() / maxf(delta, 0.0001)
	var current: String = model.player.current_animation
	var moving := speed >= (RUN_STOP_SPEED if current == "run" else RUN_START_SPEED)
	if moving:
		model.rotation.y = lerp_angle(model.rotation.y, player_yaw(displacement), 1.0 - exp(-22.0 * delta))
	model.player.speed_scale = clampf(speed / RUN_REFERENCE_SPEED, 0.1, 1.2) if moving else 1.0
	var clip := "run" if moving else "idle"
	if current != clip:
		model.player.play(clip)
	seen_run = seen_run or moving


func step_display_height(previous: float, ground_height: float, segment_rise: float, delta: float) -> float:
	# 下台阶平滑可见模型的高度，水平推进、上台阶和较大的落差照用插值位置。
	if previous <= ground_height or segment_rise > 0.001 or segment_rise < -0.5:
		return ground_height
	var offset := (previous - ground_height) * exp(-STAIR_VISUAL_HEIGHT_RESPONSE * delta)
	return ground_height + minf(offset, STAIR_VISUAL_MAX_OFFSET) if offset > 0.001 else ground_height


func camera_direction() -> Vector3:
	return Vector3(sin(camera_yaw) * cos(camera_pitch), sin(camera_pitch), cos(camera_yaw) * cos(camera_pitch))


func orbit(relative: Vector2) -> void:
	camera_yaw = wrapf(camera_yaw - relative.x * 0.006, -PI, PI)
	camera_pitch = clampf(camera_pitch + relative.y * 0.006, deg_to_rad(5.0), deg_to_rad(55.0))


func update_camera(focus: Vector3, delta: float) -> void:
	var direction := camera_direction()
	var query := PhysicsRayQueryParameters3D.create(focus, focus + direction * CAMERA_DISTANCE, CAMERA_MASK)
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(query)
	var free_distance := CAMERA_DISTANCE
	if not hit.is_empty():
		free_distance = maxf(0.08, focus.distance_to(hit.position) - CAMERA_MARGIN)
	# 遇墙立即收镜头，障碍消失后再平滑拉远，避免穿墙和反复弹跳。
	camera_distance = minf(free_distance, lerpf(camera_distance, CAMERA_DISTANCE, 1.0 - exp(-7.0 * delta)))
	camera.position = focus + direction * camera_distance
	camera.look_at(focus)
	update_monster_occlusion(focus)


func update_monster_occlusion(focus: Vector3) -> void:
	for entry: Dictionary in monster_views.values():
		update_monster_visibility(entry, focus)


func update_monster_visibility(entry: Dictionary, focus: Vector3) -> void:
	var monster: Node3D = entry.model
	var elite: bool = monster.monster == "darkbinder"
	var center := monster.position + Vector3.UP * (1.7 if elite else 1.0) * monster.scale.y
	var closest := Geometry3D.get_closest_point_to_segment(center, camera.position, focus)
	var occluding := center.distance_squared_to(closest) < (6.25 if elite else 1.21) * monster.scale.y ** 2
	if occluding == entry.occluding:
		return
	entry.occluding = occluding
	# 怪物挡在近机位和角色之间时降低材质遮挡，只影响显示。
	set_monster_opacity(0.30 if occluding else 1.0, monster)


func screen_move(direction: Vector2) -> Vector2:
	var right := camera.global_basis.x
	var back := camera.global_basis.z
	return Vector2(right.x, right.z).normalized() * direction.x + Vector2(back.x, back.z).normalized() * direction.y


func interpolate_actor(samples: Array, model: Node3D) -> Vector3:
	while samples.size() > 2 and float(samples[1].tick) <= render_tick:
		samples.pop_front()
	var first: Dictionary = samples[0]
	if samples.size() == 1 or render_tick < float(first.tick):
		model.position = first.position
		return Vector3.ZERO
	var second: Dictionary = samples[1]
	var weight := clampf(inverse_lerp(float(first.tick), float(second.tick), render_tick), 0.0, 1.0)
	var origin: Vector3 = first.position
	var destination: Vector3 = second.position
	model.position = origin.lerp(destination, weight)
	return destination - origin if render_tick < float(second.tick) else Vector3.ZERO


func verified(require_peer := true, require_break := true) -> bool:
	return (not require_peer or saw_peer) and seen_run and seen_attack \
		and seen_break == require_break and seen_death and actors[identity].hands


func world_point(point: Array) -> Vector3:
	return Vector3(point[0], point[1], point[2]) / 100.0


func player_yaw(direction: Vector3) -> float:
	# A2 男基体转换到 Godot 后，脚尖和面部朝本地正 Z。移动和攻击共用此约定。
	return atan2(direction.x, direction.z)
