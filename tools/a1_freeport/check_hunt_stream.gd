extends SceneTree

const WORLD = preload("res://playable_world.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var envelope: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://shared_collision.json"))
	var terrain: Dictionary = JSON.parse_string(envelope.payload).terrain
	var view := WORLD.new()
	root.add_child(view)
	view.scene = Node3D.new()
	view.add_child(view.scene)
	view.hunt_data = terrain
	var seam := float(terrain.z_offset)
	view.update_hunt(seam + 21.0)
	var cancelled: Node3D = view.hunt
	var ok := verify(not view.hunt_ready and view.hunt_loads == 0, "预加载分帧开始")
	view.update_hunt(seam + 33.0)
	await process_frame
	ok = verify(view.hunt == null and not is_instance_valid(cancelled), "途中退出取消构建") and ok
	for cycle in range(2):
		for frame in range(8):
			view.update_hunt(seam + (21.0 if frame == 0 else 25.0))
			ok = verify(view.hunt_ready == (frame == 7), "八帧构建并在滞回区保持") and ok
			await process_frame
		var children: Array[Node] = view.hunt.get_children()
		var instances := 0
		var batches := 0
		for child in children:
			if child is MultiMeshInstance3D:
				instances += child.multimesh.instance_count
				batches += 1
		ok = verify(children.size() == 4 and batches == 2 and instances == 211, "装饰批次完整") and ok
		view.update_hunt(seam + 33.0)
		await process_frame
		ok = verify(view.scene.get_child_count() == 0, "卸载无遗留节点") and ok
	ok = verify(view.hunt_loads == 2 and view.hunt_unloads == 3, "完整加载次数与中止次数") and ok
	print("REED HUNT STREAM ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func verify(condition: bool, label: String) -> bool:
	if not condition:
		push_error(label)
	return condition
