extends SceneTree


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var world: Node = load("res://main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var player: Control
	for child in world.get_children():
		if child.get_script() == load("res://playable_client.gd"):
			player = child
	if player == null:
		printerr("GUARD CLIENT MISSING")
		quit(1)
		return
	if player.start_screen != null:
		player.connect_to_test_server()
	if not await until_status(player, "已进入自由港"):
		quit(1)
		return
	var key := InputEventKey.new()
	key.physical_keycode = KEY_G
	key.pressed = true
	Input.parse_input_event(key)
	if not await until_status(player, "格挡中 · 耐力 95"):
		quit(1)
		return
	var bastion := not OS.get_environment("YUANLIE_BASTION_TEST").is_empty()
	if bastion:
		press_bastion()
		if not await until_status(player, "堡垒 3 阶 · 持续 8 秒 · 能量"):
			quit(1)
			return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image.save_png(OS.get_environment("YUANLIE_GUARD_SCREENSHOT")) != OK:
		quit(1)
		return
	if bastion:
		press_bastion()
		if not await until_status(player, "堡垒冷却中"):
			quit(1)
			return
	key = InputEventKey.new()
	key.physical_keycode = KEY_G
	Input.parse_input_event(key)
	if not await until_status(player, "已松开格挡"):
		quit(1)
		return
	print("BASTION VISUAL INPUT PASS" if bastion else "GUARD VISUAL INPUT PASS")
	quit()


func press_bastion() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_B
	key.pressed = true
	Input.parse_input_event(key)
	key = InputEventKey.new()
	key.physical_keycode = KEY_B
	Input.parse_input_event(key)


func until_status(player: Control, expected: String) -> bool:
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if player.status.text.begins_with(expected):
			return true
	printerr("GUARD VISUAL STATUS FAIL expected=", expected, " got=", player.status.text)
	return false
