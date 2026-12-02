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
	client.start_weapon = "W_0002"
	client.connect_to_test_server()
	var next_attack := 0
	var aim_at := 0
	var screenshot := false
	var deadline := Time.get_ticks_msec() + 38500
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if client.regional_test_deaths.size() == 1:
			print("STARTER CLIENT THREE DEATHS PASS")
			quit()
			return
		if client.world_3d_view == null or not client.uses_regional_hunt() or Time.get_ticks_msec() < next_attack:
			continue
		var target: String = client.attack_target()
		var row: Dictionary = client.state.get("visible_monsters", {}).get(target, {})
		if not String(row.get("monster_role", "")).begins_with("starter_"):
			continue
		if client.regional_origin().distance_to(client.flat_point(row.monster_position_cm)) > 12.0:
			continue
		if false and not screenshot and client.player_health_bar.value < 260:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("D:/分光剑影/.local/starter_hunt_live.png")
			screenshot = true
		if aim_at != 0 and Time.get_ticks_msec() < aim_at:
			continue
		var event := InputEventKey.new()
		event.physical_keycode = KEY_SPACE
		event.pressed = aim_at == 0
		Input.parse_input_event(event)
		if aim_at == 0:
			aim_at = Time.get_ticks_msec() + 750
		else:
			aim_at = 0
			next_attack = Time.get_ticks_msec() + 850
	printerr("STARTER CLIENT TIMEOUT ",client.regional_test_deaths)
	quit(1)

