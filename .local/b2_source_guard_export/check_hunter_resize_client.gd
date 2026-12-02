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
	var expected := {"hunt_107001":0.3,"hunt_107024":0.3,"hunt_107032":0.54,"hunt_113015":0.36,"hunt_101102":0.45,"hunt_107009":0.36,"hunt_107010":0.48}
	var until := Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < until:
		await process_frame
		if client.world_3d_view == null:
			continue
		var seen := {}
		for entry: Dictionary in client.world_3d_view.monster_views.values():
			if not expected.has(entry.role):
				continue
			var player: AnimationPlayer = entry.model.player
			if entry.model.packed_stage == null or not is_equal_approx(entry.model.scale.y, expected[entry.role]) \
					or player == null or player.get_animation_list().size() < 5:
				printerr("MODEL FAIL ", entry.role)
				quit(1)
				return
			seen[entry.role] = true
		if seen.size() == expected.size():
			await create_timer(2.0).timeout
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("D:/分光剑影/.local/hunter_resize_live.png")
			print("HUNTER GRAPHICS PASS ", seen)
			await create_timer(23.0).timeout
			quit()
			return
	printerr("HUNTER GRAPHICS TIMEOUT ",client.status.text)
	quit(1)


