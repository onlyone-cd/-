extends SceneTree

const RIG = preload("res://b2_rig_view.gd")
const KINDS := ["creepwarrior", "darkbinder"]


func _initialize() -> void:
	call_deferred("bake")


func bake() -> void:
	var kinds: Array = ["spider03"] if "--spider03" in OS.get_cmdline_user_args() else KINDS
	if "--additional-hunters" in OS.get_cmdline_user_args():
		var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://b2_combat_config.json"))
		kinds = []
		for hunter: Dictionary in config.additional_hunters.values():
			if not kinds.has(hunter.rig):
				kinds.append(hunter.rig)
	for kind: String in kinds:
		var path := RIG.monster_json_path(kind)
		var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not source is Dictionary or source.get("monster") != kind:
			push_error("怪物转换数据缺失或类型不符：%s" % path)
			quit(1)
			return
		var model := RIG.new()
		model.data = source
		var stage := model.build_stage()
		# Pack 只保存归属于场景根的节点。怪物网格、骨骼与播放器均为直接子节点。
		for node: Node in stage.get_children():
			node.owner = stage
		var scene := PackedScene.new()
		scene.set_meta("source_sha256", FileAccess.get_sha256(path))
		var result := scene.pack(stage)
		model.free()
		var output := RIG.monster_scene_path(kind)
		if result == OK:
			result = ResourceSaver.save(scene, output)
		if result != OK:
			push_error("怪物预制资源保存失败：%s（%s）" % [output, error_string(result)])
			quit(1)
			return
		print("BAKED MONSTER RIG ", kind)
	quit()
