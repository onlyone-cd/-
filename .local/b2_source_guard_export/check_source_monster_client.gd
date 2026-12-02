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
	client.connect_to_test_server()
	var until := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < until:
		await process_frame
		if client.world_3d_view == null:
			continue
		var render: Node = client.world_3d_view
		for view: Dictionary in render.monster_views.values():
			if view.role != "elite" or "76140 HP" not in view.label.text:
				continue
			render.camera_yaw = 0.0
			await create_timer(1.8).timeout
			await RenderingServer.frame_post_draw
			var saved := root.get_texture().get_image().save_png("D:/分光剑影/.local/b2_source_monster_elite_live.png")
			print("SOURCE MONSTER LIVE VISUAL PASS ", view.label.text)
			quit(0 if saved == OK else 1)
			return
	printerr("SOURCE ELITE NOT VISIBLE ",client.status.text)
	quit(1)

