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
			if view.role != "book_119104":
				continue
			if view.model.monster != "creepwarrior" or "黑克里普" not in view.label.text:
				continue
			await RenderingServer.frame_post_draw
			var file := "D:/分光剑影/.local/b2_staged_monster_live.png"
			if root.get_texture().get_image().save_png(file) != OK:
				quit(1)
				return
			print("STAGED LIVE VISUAL PASS ", view.label.text)
			quit(0)
			return
	printerr("NO STAGED MONSTER IN VIEW ",client.status.text)
	quit(1)
