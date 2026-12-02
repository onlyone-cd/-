extends SceneTree

const RIG = preload("res://b2_rig_view.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var ok := true
	for kind: String in ["creepwarrior", "darkbinder"]:
		var packed := load(RIG.monster_scene_path(kind)) as PackedScene
		if packed == null or packed.get_meta("source_sha256", "") != FileAccess.get_sha256(RIG.monster_json_path(kind)):
			push_error("怪物预制资源缺失或已过期：%s" % kind)
			quit(1)
			return
		var legacy_times: Array[int] = []
		var packed_times: Array[int] = []
		for _sample in range(5):
			var legacy := mount(kind, null, legacy_times)
			var first := mount(kind, packed, packed_times)
			var second := mount(kind, packed, packed_times)
			var matches := check_instances(kind, legacy, first, second)
			if not matches:
				print("MONSTER RIG INSTANCE MISMATCH ", kind)
			ok = matches and ok
			for model: Node in [legacy, first, second]:
				model.free()
		legacy_times.sort()
		packed_times.sort()
		print("MONSTER RIG ", kind, " legacy_median_ms=", legacy_times[2] / 1000.0,
			" baked_median_ms=", (packed_times[4] + packed_times[5]) / 2000.0,
			" baked_max_ms=", packed_times.back() / 1000.0)
	print("MONSTER RIG ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func mount(kind: String, packed: PackedScene, times: Array[int]) -> Node3D:
	var started := Time.get_ticks_usec()
	var model := RIG.new()
	model.monster = kind
	model.embedded = true
	model.packed_stage = packed
	root.add_child(model)
	times.append(Time.get_ticks_usec() - started)
	return model


func check_instances(kind: String, legacy: Node3D, first: Node3D, second: Node3D) -> bool:
	var ok: bool = (first.rig != second.rig and first.player != second.player
		and first.rig.get_bone_count() == legacy.rig.get_bone_count()
		and first.base_parts.keys() == legacy.base_parts.keys())
	if not ok:
		push_error("预制资源与原骨骼或分件列表不符")
		return false
	for index in range(first.rig.get_bone_count()):
		if not first.rig.get_bone_rest(index).is_equal_approx(legacy.rig.get_bone_rest(index)):
			push_error("骨骼静止姿态不符：%d" % index)
			return false
	for part: String in first.base_parts:
		var mesh: MeshInstance3D = first.base_parts[part]
		var peer: MeshInstance3D = second.base_parts[part]
		if (mesh.get_node_or_null(mesh.skeleton) != first.rig or mesh.mesh != peer.mesh
			or mesh.skin == null or mesh.skin != peer.skin or mesh.material_override == peer.material_override):
			push_error("分件共享或材质隔离不符：%s 路径=%s 分享网格=%s 分享蒙皮=%s 隔离材质=%s" %
				[part, mesh.skeleton, mesh.mesh == peer.mesh, mesh.skin != null and mesh.skin == peer.skin,
					mesh.material_override != peer.material_override])
			return false
	for clip: String in ["idle", "attack", "death"]:
		var animation: Animation = first.player.get_animation(clip)
		if (animation == null or animation != second.player.get_animation(clip)
			or animation.get_track_count() != legacy.player.get_animation(clip).get_track_count()):
			push_error("动画共享或 Track 不符：%s" % clip)
			return false
		var time := animation.length * 0.4
		first.sample_clip(clip, time)
		legacy.sample_clip(clip, time)
		for index in range(first.rig.get_bone_count()):
			var pose: Transform3D = first.rig.get_bone_global_pose(index)
			var expected: Transform3D = legacy.rig.get_bone_global_pose(index)
			# 动画关键帧经二进制存取后允许微小舍入，位移阈值按实际米制比较。
			var position_error: Vector3 = first.rig.global_basis * (pose.origin - expected.origin)
			if (not pose.is_finite() or position_error.length() > 0.0001
				or pose.basis.x.distance_to(expected.basis.x) > 0.0001
				or pose.basis.y.distance_to(expected.basis.y) > 0.0001
				or pose.basis.z.distance_to(expected.basis.z) > 0.0001):
				push_error("动画姿态不符：%s 骨骼=%d 坐标差=%s 基向量差=%s" %
					[clip, index, pose.origin - expected.origin,
						[pose.basis.x - expected.basis.x, pose.basis.y - expected.basis.y, pose.basis.z - expected.basis.z]])
				return false
	if kind == "darkbinder":
		var horn: MeshInstance3D = first.base_parts.b_parts_01
		var peer_horn: MeshInstance3D = second.base_parts.b_parts_01
		horn.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		first.apply_monster_event({"type": "part_break", "part": "M_111034_horn"})
		ok = (ok and not horn.visible and peer_horn.visible
			and peer_horn.material_override.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)
	first.apply_monster_event({"type": "death"})
	return ok and first.player.current_animation == "death" and second.player.current_animation == "idle"
