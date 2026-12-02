extends Node3D

var rig: Skeleton3D
var sword: Node3D
var trial_bow: Node3D
var training_shield: Node3D
var extra_weapon_meshes := {}
var data: Dictionary
var library: AnimationLibrary
var player: AnimationPlayer
var base_parts: Dictionary
var armor_parts: Dictionary
var monster: String
var warning_mesh: MeshInstance3D
var workshop_stats: Label
var embedded := false
var player_rig_path := "res://rig_probe.json"
var packed_stage: PackedScene


static func monster_json_path(kind: String) -> String:
	return "res://b2_%s_rig.json" % kind


static func monster_scene_path(kind: String) -> String:
	return "res://b2_%s_rig.scn" % kind


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not embedded:
		for name: String in ["creepwarrior", "darkbinder"]:
			if "--" + name in args:
				monster = name
	if embedded and packed_stage != null:
		install_monster_stage()
		player.play("idle")
		return
	var path := player_rig_path if monster.is_empty() else monster_json_path(monster)
	data = JSON.parse_string(FileAccess.get_file_as_string(path))
	build_stage()
	if embedded:
		player.play("idle")
		return
	run_probe(args)


func build_stage() -> Node3D:
	var stage := Node3D.new()
	stage.name = "RigStage"
	var size := 1.0 / float(data.units)
	# 在源坐标里计算骨骼，展示根统一换成 Godot 的 Y 向上。
	stage.transform.basis = Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP).scaled(Vector3.ONE * size)
	add_child(stage)
	rig = Skeleton3D.new()
	rig.name = "HunterRig"
	stage.add_child(rig)
	for bone: Dictionary in data.bones:
		rig.add_bone(bone.name)
		var index := rig.get_bone_count() - 1
		rig.set_bone_parent(index, int(bone.parent))
		var rows: Array = bone.rest
		rig.set_bone_rest(index, Transform3D(Basis(vec(rows[0]), vec(rows[1]), vec(rows[2])), vec(rows[3])))
	rig.reset_bone_poses()
	var skin := Skin.new()
	for index in range(rig.get_bone_count()):
		skin.add_bind(index, rig.get_bone_global_rest(index).affine_inverse())
	for part: Dictionary in data.parts:
		var mesh := add_mesh(stage, part, skin)
		mesh.set_meta("base_part", part.name)
		base_parts[part.name] = mesh
		if part.name.contains("_frag_"):
			base_parts[part.name].hide()
	for part: Dictionary in data.get("armor", []):
		var slot: String = part.name.trim_suffix("_item")
		armor_parts[slot] = add_mesh(stage, part, skin)
		if not part.has("surfaces"):
			armor_parts[slot].material_override.albedo_color = Color(0.55, 0.41, 0.27)
		set_armor_piece(slot, false)
	if data.has("mount"):
		var mount := BoneAttachment3D.new()
		rig.add_child(mount)
		mount.bone_name = rig.get_bone_name(int(data.mount))
		sword = Node3D.new()
		mount.add_child(sword)
		for part: Dictionary in data.sword:
			add_mesh(sword, part)
	if data.has("trial_bow"):
		var bow_mount := BoneAttachment3D.new()
		rig.add_child(bow_mount)
		bow_mount.bone_name = rig.get_bone_name(int(data.trial_bow.mount))
		trial_bow = Node3D.new()
		bow_mount.add_child(trial_bow)
		for part: Dictionary in data.trial_bow.parts:
			add_mesh(trial_bow, part)
		trial_bow.hide()
	if data.has("training_shield"):
		var shield_mount := BoneAttachment3D.new()
		rig.add_child(shield_mount)
		shield_mount.bone_name = rig.get_bone_name(int(data.training_shield.mount))
		training_shield = Node3D.new()
		shield_mount.add_child(training_shield)
		for part: Dictionary in data.training_shield.parts:
			add_mesh(training_shield, part)
		training_shield.hide()
	for weapon: String in data.get("extra_weapons", {}):
		var pieces := []
		for piece: Dictionary in data.extra_weapons[weapon]:
			var attachment := BoneAttachment3D.new()
			rig.add_child(attachment)
			attachment.bone_name = rig.get_bone_name(int(piece.mount))
			pieces.append(add_mesh(attachment, piece.part))
			pieces.back().hide()
		extra_weapon_meshes[weapon] = pieces
	player = AnimationPlayer.new()
	player.name = "RigAnimation"
	stage.add_child(player)
	library = AnimationLibrary.new()
	for name: String in data.clips:
		var animation := make_animation(data.clips[name])
		var swing: Dictionary = data.clips[name].get("swing", {})
		if not swing.is_empty():
			add_swing_audio(stage, animation, name, swing)
		if name in ["idle", "run", "weapon_guard_idle", "shield_guard_idle", "weapon_guard_run_f", "shield_guard_run_f"]:
			animation.loop_mode = Animation.LOOP_LINEAR
		library.add_animation(name, animation)
	player.add_animation_library("", library)
	return stage


func add_swing_audio(stage: Node3D, animation: Animation, clip: String, swing: Dictionary) -> void:
	if not FileAccess.file_exists(swing.path):
		return
	var stream := AudioStreamWAV.load_from_file(swing.path)
	if stream == null or float(swing.seconds) >= animation.length:
		return
	var emitter := AudioStreamPlayer3D.new()
	emitter.name = "Swing_" + clip
	emitter.volume_db = linear_to_db(float(swing.volume))
	stage.add_child(emitter)
	var track := animation.add_track(Animation.TYPE_AUDIO)
	animation.track_set_path(track, NodePath(str(emitter.name)))
	animation.audio_track_insert_key(track, float(swing.seconds), stream)


func install_monster_stage() -> void:
	var stage := packed_stage.instantiate() as Node3D
	rig = stage.get_node("HunterRig")
	player = stage.get_node("RigAnimation")
	library = player.get_animation_library("")
	for node: Node in stage.get_children():
		if node is MeshInstance3D and node.has_meta("base_part"):
			base_parts[node.get_meta("base_part")] = node
	add_child(stage)


func run_probe(args: PackedStringArray) -> void:
	setup_view()
	if "--c1-tutorial" in args:
		var overlay := CanvasLayer.new()
		add_child(overlay)
		workshop_stats = Label.new()
		workshop_stats.position = Vector2(24, 20)
		workshop_stats.add_theme_font_size_override("font_size", 24)
		overlay.add_child(workshop_stats)
		sample_clip("idle", float(data.clips.idle.duration) * 0.4)
		return
	if "--b2-test-rig" in args:
		get_tree().quit(0 if verify_monster() else 1)
		return
	if "--b2-test-horn-effect" in args:
		get_tree().quit(0 if verify_horn_effect() else 1)
		return
	if "--a2-test-armor" in args:
		verify_armor()
		return
	if "--armor" in args:
		for slot: String in armor_parts:
			set_armor_piece(slot, true)
	if "--a2-test-ani" in args:
		await verify_animation()
		return
	var chosen := "idle"
	for name: String in data.clips:
		if "--" + name in args:
			chosen = name
	if monster == "darkbinder" and "--broken" in args:
		apply_monster_event({"type": "part_break", "part": "M_111034_horn"})
	if "--a2-shot-ani" in args:
		sample_clip(chosen, float(data.clips[chosen].duration) * 0.4)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var suffix := "_armor" if "--armor" in args else ""
		var prefix := "a2" if monster.is_empty() else "b2_" + monster
		if "--broken" in args:
			suffix = "_broken"
		var result := get_viewport().get_texture().get_image().save_png("res://" + prefix + "_" + chosen + suffix + ".png")
		get_tree().quit(0 if result == OK else 1)
	else:
		player.play(chosen)


func add_mesh(parent: Node3D, part: Dictionary, skin: Skin = null) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var geometry := ArrayMesh.new()
	var materials: Array[StandardMaterial3D] = []
	var surfaces: Array = part.get("surfaces", [{"corners": part.faces, "texture": "", "cutout": 0.0}])
	for definition: Dictionary in surfaces:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for corner: Variant in definition.corners:
			var index := int(corner[0]) if corner is Array else int(corner)
			var row: Array = part.points[index]
			if corner is Array:
				surface.set_uv(Vector2(float(corner[1]), float(corner[2])))
			if skin != null:
				surface.set_bones(PackedInt32Array(row[1]))
				surface.set_weights(PackedFloat32Array(row[2]))
			surface.add_vertex(vec(row[0]))
		surface.generate_normals()
		surface.commit(geometry)
		var material := StandardMaterial3D.new()
		# 怪物遮挡淡出会修改材质。每个网格实例保有自己的材质。
		material.resource_local_to_scene = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		if not String(definition.texture).is_empty():
			if ResourceLoader.exists(definition.texture):
				material.albedo_texture = load(definition.texture) as Texture2D
			elif FileAccess.file_exists(definition.texture):
				var image := Image.load_from_file(definition.texture)
				if image != null and not image.is_empty():
					material.albedo_texture = ImageTexture.create_from_image(image)
			if float(definition.cutout) > 0.0:
				material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				material.alpha_scissor_threshold = float(definition.cutout)
		else:
			material.albedo_color = Color(0.42, 0.57, 0.68) if skin != null else Color(0.87, 0.90, 0.95)
		materials.append(material)
	mesh.mesh = geometry
	if materials.size() == 1:
		mesh.material_override = materials[0]
		mesh.set_meta("base_transparency", materials[0].transparency)
	else:
		for index in range(materials.size()):
			mesh.set_surface_override_material(index, materials[index])
	parent.add_child(mesh)
	if skin != null:
		mesh.skin = skin
		mesh.skeleton = mesh.get_path_to(rig)
	return mesh


func verify_horn_effect() -> bool:
	var config: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://b2_combat_config.json"))
	if monster != "darkbinder" or not config is Dictionary:
		return false
	var effect: Dictionary = config.definitions.elite.horn_effect
	var top := rig.find_bone(effect.top_bone)
	var bottom := rig.find_bone(effect.bottom_bone)
	if top < 0 or bottom < 0:
		push_error("B2 原角特效胶囊的骨骼未找到")
		return false
	# 偏移在源骨骼局部空间，随采样姿势变换；仅验证客户端视觉锚点。
	sample_clip("attack", 0.0)
	var base_top := rig.to_global(rig.get_bone_global_pose(top) * vec(effect.top))
	var base_bottom := rig.to_global(rig.get_bone_global_pose(bottom) * vec(effect.bottom))
	sample_clip("attack", float(data.clips.attack.duration) * 0.4)
	var moved_top := base_top.distance_to(rig.to_global(rig.get_bone_global_pose(top) * vec(effect.top)))
	var moved_bottom := base_bottom.distance_to(rig.to_global(rig.get_bone_global_pose(bottom) * vec(effect.bottom)))
	var ok := is_finite(moved_top) and is_finite(moved_bottom) and moved_top > 0.01 and moved_bottom > 0.01
	print("B2_HORN_EFFECT ", "PASS" if ok else "FAIL", " top_motion=", moved_top, " bottom_motion=", moved_bottom)
	return ok


func apply_monster_event(event: Dictionary) -> void:
	if event.type == "monster_windup":
		player.play("attack")
		show_attack_warning(event)
	if event.type == "monster_resolve" and is_instance_valid(warning_mesh):
		warning_mesh.queue_free()
		warning_mesh = null
	if event.type == "part_break" and event.part == "M_111034_horn" and base_parts.has("b_parts_01"):
		base_parts.b_parts_01.hide()
		print("B2_VIEW_HORN ", not base_parts.b_parts_01.visible)
	if event.type == "death":
		player.play("death")
		print("B2_VIEW_DEATH ", player.current_animation)


func show_attack_warning(event: Dictionary) -> void:
	if is_instance_valid(warning_mesh):
		warning_mesh.queue_free()
	# 预览使用服务端朝向与范围，在原点展示前方的 120 度预警扇区。
	var angle := atan2(float(event.facing[1]), float(event.facing[0]))
	var radius := float(event.range_cm) / 100.0
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(24):
		surface.add_vertex(Vector3.UP * 0.04)
		for corner in [index, index + 1]:
			var theta := angle + lerpf(-PI / 3, PI / 3, float(corner) / 24.0)
			surface.add_vertex(Vector3(cos(theta) * radius, 0.04, sin(theta) * radius))
	var material := StandardMaterial3D.new()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color.ORANGE_RED
	warning_mesh = MeshInstance3D.new()
	warning_mesh.mesh = surface.commit()
	warning_mesh.material_override = material
	add_child(warning_mesh)
	print("B2_VIEW_WARNING ", event.attack)


func verify_monster() -> bool:
	var ok := not monster.is_empty()
	for clip: String in ["idle", "attack", "death"]:
		sample_clip(clip, 0.0)
		var starting: Array[Transform3D] = []
		for index in range(rig.get_bone_count()):
			starting.append(rig.get_bone_global_pose(index))
		sample_clip(clip, float(data.clips[clip].duration) * 0.4)
		var moved := 0
		for index in range(rig.get_bone_count()):
			var pose := rig.get_bone_global_pose(index)
			ok = ok and pose.is_finite()
			if not pose.is_equal_approx(starting[index]):
				moved += 1
		ok = ok and moved > 0
		print("B2_RIG ", monster, " ", clip, " moved_bones=", moved)
	if monster == "darkbinder":
		ok = ok and base_parts.b_parts_01.visible
		apply_monster_event({"type": "part_break", "part": "M_111034_horn"})
		ok = ok and not base_parts.b_parts_01.visible and base_parts.b_parts_02.visible
		print("B2_HORN hidden=", not base_parts.b_parts_01.visible)
	print("B2_RIG ", "PASS" if ok else "FAIL")
	return ok


func set_armor_piece(slot: String, equipped: bool) -> void:
	armor_parts[slot].visible = equipped
	# 探针换上头盔时隐藏头发，其余部位替换同槽的基体网格。
	var base_name := "hair" if slot == "hat" else slot
	for part_name: String in [base_name, slot + "_item"]:
		if base_parts.has(part_name):
			base_parts[part_name].visible = not equipped


func apply_workshop_equipment(result: Dictionary) -> bool:
	if result.item_id != "I_62134900" or result.slot != "hands" or not armor_parts.has("hands"):
		return false
	set_armor_piece(result.slot, true)
	show_workshop_stats(result.stats)
	return armor_parts[result.slot].visible


func show_workshop_stats(stats: Dictionary) -> void:
	if workshop_stats != null:
		workshop_stats.text = "攻击  %d\n防御  %d" % [stats.attack, stats.defense]


func verify_armor() -> void:
	sample_clip("attack", 0)
	var rest: Array[Transform3D] = []
	for index in range(rig.get_bone_count()):
		rest.append(rig.get_bone_global_pose(index) * rig.get_bone_global_rest(index).affine_inverse())
	sample_clip("attack", float(data.clips.attack.duration) * 0.4)
	var ok := true
	for part: Dictionary in data.armor:
		var slot: String = part.name.trim_suffix("_item")
		var mesh: MeshInstance3D = armor_parts[slot]
		var base: MeshInstance3D = base_parts["hair" if slot == "hat" else slot]
		set_armor_piece(slot, true)
		var equipped := mesh.visible and not base.visible and mesh.get_node(mesh.skeleton) == rig
		var moving := 0
		for row: Array in part.points:
			var point := vec(row[0])
			var before := Vector3.ZERO
			var after := Vector3.ZERO
			for index in range(4):
				var bone: int = int(row[1][index])
				var weight: float = row[2][index]
				before += (rest[bone] * point) * weight
				var bind := mesh.skin.get_bind_pose(bone)
				after += (rig.get_bone_global_pose(bone) * bind * point) * weight
			if before.distance_to(after) / float(data.units) > 0.001:
				moving += 1
		set_armor_piece(slot, false)
		var restored := not mesh.visible and base.visible
		print("A2 armor ", slot, ": equipped ", equipped, ", restored ", restored, ", moving vertices ", moving, "/", part.points.size())
		ok = ok and equipped and restored and moving > 0
	get_tree().quit(0 if ok and armor_parts.size() == 5 else 1)


func make_animation(clip: Dictionary) -> Animation:
	var animation := Animation.new()
	animation.length = clip.duration
	for id: String in clip.bones:
		var target := NodePath("HunterRig:" + rig.get_bone_name(int(id)))
		var track: Dictionary = clip.bones[id]
		for kind: int in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
			var index := animation.add_track(kind)
			animation.track_set_path(index, target)
			if kind == Animation.TYPE_ROTATION_3D:
				for key: Array in track.rotation:
					var q: Array = key[1]
					animation.rotation_track_insert_key(index, key[0], Quaternion(q[0], q[1], q[2], q[3]).normalized())
			elif kind == Animation.TYPE_POSITION_3D:
				for key: Array in track.position:
					animation.position_track_insert_key(index, key[0], vec(key[1]))
			else:
				for key: Array in track.scale:
					animation.scale_track_insert_key(index, key[0], vec(key[1]))
	return animation


func sample_clip(name: String, seconds: float) -> void:
	rig.reset_bone_poses()
	player.play(name)
	player.seek(seconds, true)
	player.pause()
	rig.force_update_all_bone_transforms()


func verify_animation() -> void:
	var ok := true
	for name: String in data.clips:
		var advance := float(data.clips[name].duration) * 0.4
		sample_clip(name, 0)
		var initial := rig.get_bone_global_pose(int(data.mount)).origin
		sample_clip(name, advance)
		# 骨骼先更新，挂点在后续帧接收骨骼变换。
		await get_tree().process_frame
		await get_tree().process_frame
		var target := rig.get_bone_global_pose(int(data.mount))
		var expected := rig.global_transform * target
		var distance := initial.distance_to(target.origin) / float(data.units)
		var error := sword.global_position.distance_to(expected.origin)
		var rotation_ok := sword.global_transform.basis.is_equal_approx(expected.basis)
		print("A2 ", name, " hand displaced ", distance, " m, sword mount error ", error, " m, basis matches ", rotation_ok)
		ok = ok and distance > 0.001 and error < 0.001 and rotation_ok
	get_tree().quit(0 if ok else 1)


func setup_view() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.65, 0.72, 0.80)
	environment.ambient_light_energy = 0.85
	world.environment = environment
	add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, -20, 0)
	light.light_energy = 1.35
	add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.0
	camera.position = Vector3(-3, 2.1, 4)
	add_child(camera)
	camera.look_at(Vector3(0, 0.9, 0), Vector3.UP)
	camera.current = true
	if not monster.is_empty():
		camera.size = 12.0 if monster == "darkbinder" else 5.0
		camera.position = Vector3(-10, 7, 13)
		camera.look_at(Vector3(0, 1.4, 0), Vector3.UP)


func vec(value: Array) -> Vector3:
	return Vector3(value[0], value[1], value[2])
