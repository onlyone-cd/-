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
	client.start_weapon = "W_0006"
	client.connect_to_test_server()
	var until := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < until:
		await process_frame
		if client.world_3d_view == null or not client.uses_regional_hunt():
			continue
		var targets: Array[String] = client.regional_targets()
		if targets.size() != 2:
			continue
		var near := targets[0]
		var far := targets[1]
		var view: Control = client.world_3d_view
		if not view.monster_views.has(near) or not view.monster_views.has(far):
			continue
		if client.attack_target() != near or not is_equal_approx(view.monster_model(far).scale.y, 0.5):
			fail("automatic target or scale")
			return
		var key := InputEventKey.new()
		key.physical_keycode = KEY_E
		key.pressed = true
		Input.parse_input_event(key)
		await process_frame
		if client.attack_target() != far:
			fail("E cycle")
			return
		await create_timer(0.2).timeout
		var entry: Dictionary = view.monster_views[near]
		var label: Label3D = entry.label
		var camera: Camera3D = view.camera
		var mouse := camera.unproject_position(label.global_position) * view.size / camera.get_viewport().get_visible_rect().size
		mouse = view.get_global_transform_with_canvas() * mouse
		if view.pick_monster(mouse, targets) != near:
			fail("projection " + str(mouse))
			return
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = mouse
		Input.parse_input_event(click)
		await process_frame
		if client.attack_target() != near:
			fail("click input " + str(mouse))
			return
		var damage_until := Time.get_ticks_msec() + 4500
		while Time.get_ticks_msec() < damage_until:
			await process_frame
			if client.player_health_bar.value < client.player_health_bar.max_value:
				if client.player_health_bar.max_value != 300 or client.player_health_bar.value <= 0:
					fail("health bar values")
					return
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("D:/分光剑影/.local/regional_hud_live.png")
				print("REGIONAL HUD CLIENT PASS ",client.player_health_text.text)
				quit()
				return
		fail("health never changed")
		return
	fail("targets not visible")

func fail(reason: String) -> void:
	printerr("REGIONAL HUD CLIENT FAIL ",reason)
	quit(1)
