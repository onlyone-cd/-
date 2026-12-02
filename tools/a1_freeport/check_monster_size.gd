extends SceneTree

const HIT_VOLUMES = preload("res://b2_hit_volumes.gd")
const WORLD = preload("res://playable_world.gd")
const RIG = preload("res://b2_rig_view.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://b2_combat_config.json"))
	var ratio: float = config.params.hunt_monster_size_multiplier
	var world := WORLD.new()
	root.add_child(world)
	world.set_process(false)
	world.scene = Node3D.new()
	root.add_child(world.scene)
	world.rig_script = RIG
	world.monster_size_multiplier = ratio
	var ok := is_equal_approx(ratio, 0.5)
	for role: String in ["normal", "elite"]:
		var definition: Dictionary = config.definitions[role]
		var source := HIT_VOLUMES.new()
		var scaled := HIT_VOLUMES.new()
		scaled.position.x = 20.0
		world.scene.add_child(source)
		world.scene.add_child(scaled)
		source.add_capsules(definition, role)
		scaled.add_capsules(definition, role, ratio)
		await physics_frame
		await physics_frame
		for index in range(source.volumes.size()):
			var original := source.volumes[index]
			var half := scaled.volumes[index]
			var original_shape: CapsuleShape3D = original.get_child(0).shape
			var half_shape: CapsuleShape3D = half.get_child(0).shape
			ok = ok and half.position.is_equal_approx(original.position * ratio)
			ok = ok and is_equal_approx(half_shape.radius, original_shape.radius * ratio)
			ok = ok and is_equal_approx(half_shape.height, original_shape.height * ratio)
		# 从与身体同高的位置横穿，验证新身体可命中、旧高度空间已释放。
		var old_y := source.volumes[0].position.y + 0.8
		var new_y := scaled.volumes[0].position.y
		ok = ok and side_contact(source, role, old_y) == 0
		ok = ok and side_contact(scaled, role, old_y) == -1
		ok = ok and side_contact(scaled, role, new_y) == 0
		var entry := world.mount_monster_view(role, role, Vector3(0, 0, 10))
		ok = ok and entry.model.scale.is_equal_approx(Vector3.ONE * ratio)
		ok = ok and entry.label.global_basis.get_scale().is_equal_approx(Vector3.ONE)
		var expected_label_y := (2.8 if role == "normal" else 4.2) * ratio
		ok = ok and is_equal_approx(entry.label.global_position.y, expected_label_y)
		print("MONSTER SIZE ", role, " capsules=", scaled.volumes.size(), " label_y=", entry.label.global_position.y)
		entry.model.queue_free()
		source.queue_free()
		scaled.queue_free()
	print("MONSTER SIZE ", "PASS" if ok else "FAIL", " ratio=", ratio)
	quit(0 if ok else 1)


func side_contact(volume: Node3D, target: String, height: float) -> int:
	var center: Vector3 = volume.global_position + Vector3(0, height, volume.volumes[0].position.z)
	return volume.strike(center - Vector3.RIGHT * 5.0, center + Vector3.RIGHT * 5.0, target, true, 0)
