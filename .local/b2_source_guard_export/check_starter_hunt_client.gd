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
	var next_attack := 0
	var screenshot := false
	var deadline := Time.get_ticks_msec() + 38500
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if client.regional_test_deaths.size() == 3:
			print("STARTER CLIENT THREE DEATHS PASS")
			quit()
			return
		if client.world_3d_view == null or not client.uses_regional_hunt() or Time.get_ticks_msec() < next_attack:
			continue
		var target: String = client.attack_target()
		var row: Dictionary = client.state.get("visible_monsters", {}).get(target, {})
		if not String(row.get("monster_role", "")).begins_with("starter_"):
			continue
		if client.regional_origin().distance_to(client.flat_point(row.monster_position_cm)) > 1.8:
			continue
		if not screenshot and client.player_health_bar.value < 230 and client.world_3d_view.plains_chunks.mounted_ground > 0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("D:/分光剑影/.local/starter_hunt_live.png")
			screenshot = true
		var event := InputEventKey.new()
		event.physical_keycode = KEY_SPACE
		event.pressed = true
		Input.parse_input_event(event)
		var release := event.duplicate() as InputEventKey
		release.pressed = false
		Input.parse_input_event(release)
		next_attack = Time.get_ticks_msec() + 828
	printerr("STARTER CLIENT TIMEOUT ",client.regional_test_deaths)
	quit(1)

