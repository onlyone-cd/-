extends SceneTree

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var world: Node = load("res://main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var client: Control
	for child in world.get_children():
		if child.get_script() == load("res://playable_client.gd"):
			client = child
	if client == null:
		quit(1)
		return
	client.connect_to_test_server()
	var until := Time.get_ticks_msec() + 9000
	while not client.assets.has("growth") and Time.get_ticks_msec() < until:
		await process_frame
	if not client.assets.has("growth") or client.assets.growth.definition.has("source_growth_catalog"):
		printerr("GROWTH SNAPSHOT FAIL")
		quit(1)
		return
	client.open_skill_tree()
	for sample in [["defender", "11601"], ["common", "70002"], ["sorcerer", "50501"], ["assassin", "33320"]]:
		var entries: Array = client.source_skill_catalog.trees[sample[0]]
		var found: Array = entries.filter(func(entry): return entry.line == sample[1])
		if found.size() != 1:
			quit(1)
			return
		client.show_skill_tree_details(found[0])
		until = Time.get_ticks_msec() + 2500
		while client.source_learning_status.text == "正在查询修习条件…" and Time.get_ticks_msec() < until:
			await process_frame
		if "正式阶书尚未配置" not in client.source_learning_status.text:
			printerr("GROWTH WIRE FAIL ", sample, " ", client.source_learning_status.text)
			quit(1)
			return
		print("GROWTH WIRE PASS ", sample)
	await RenderingServer.frame_post_draw
	var saved := root.get_texture().get_image().save_png("D:/分光剑影/.local/b2_all_growth_tree.png")
	quit(0 if saved == OK else 1)
