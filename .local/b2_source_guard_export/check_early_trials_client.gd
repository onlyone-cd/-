extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var world: Node = load("res://main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var client: Control
	for child: Node in world.get_children():
		if child.get_script() == load("res://playable_client.gd"):
			client = child
	client.start_weapon = "W_0001"
	client.connect_to_test_server()
	var until := Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < until:
		await process_frame
		if client.world_3d_view == null:
			continue
		for entry: Dictionary in client.world_3d_view.monster_views.values():
			if entry.role != "trial_10" or not entry.label.text.contains("870"):
				continue
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("D:/分光剑影/.local/early_30_trials_live.png")
			print("EARLY TRIAL GRAPHICS PASS ",entry.label.text)
			quit()
			return
	printerr("EARLY TRIAL GRAPHICS FAILED ",client.status.text)
	quit(1)
