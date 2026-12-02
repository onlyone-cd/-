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
	var choice := find_bow_button(client)
	if choice == null:
		printerr("BOW MOSS BUTTON MISSING")
		quit(1)
		return
	choice.pressed.emit()
	var until := Time.get_ticks_msec() + 28000
	var first := ""
	var attack_sent := false
	while Time.get_ticks_msec() < until:
		await process_frame
		if client.world_3d_view == null or not client.uses_regional_hunt():
			continue
		var targets: Array[String] = client.regional_targets()
		if targets.size() == 1 and first.is_empty():
			first = client.attack_target()
		if not attack_sent and targets.size() == 2 and not first.is_empty():
			if client.attack_target() != targets[0]:
				printerr("BOW MOSS AUTO TARGET FAIL")
				quit(1)
				return
			key_press(KEY_E)
			await process_frame
			if client.attack_target() != first:
				printerr("BOW MOSS MANUAL TARGET FAIL")
				quit(1)
				return
			await create_timer(0.2).timeout
			if client.attack_target() != first:
				printerr("BOW MOSS MANUAL TARGET LOST")
				quit(1)
				return
			key_press(KEY_E)
			await process_frame
			if client.attack_target() != targets[0]:
				printerr("BOW MOSS TARGET CYCLE FAIL")
				quit(1)
				return
			print("BOW MOSS AUTO AND MANUAL TARGET PASS")
			var model: Node3D = client.world_3d_view.monster_model(targets[0])
			if model == null or not is_equal_approx(model.scale.y, 0.65):
				printerr("MOSS SPIDER MODEL SCALE FAIL")
				quit(1)
				return
			key_press(KEY_SPACE)
			await create_timer(0.35).timeout
			if not client.status.text.begins_with("松开太早"):
				printerr("SHORT BOW RELEASE HINT FAIL ", client.status.text)
				quit(1)
				return
			print("SHORT BOW RELEASE HINT PASS")
			key_event(KEY_SPACE, true)
			await create_timer(1.0).timeout
			if not client.actions.attack.text.begins_with("松开射击"):
				printerr("BOW READY HINT FAIL ", client.actions.attack.text)
				quit(1)
				return
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("D:/分光剑影/.local/bow_moss_live.png")
			key_event(KEY_SPACE, false)
			attack_sent = true
		for view: Dictionary in client.state.get("visible_monsters", {}).values():
			if attack_sent and int(view.monster_hp) > 0 and int(view.monster_hp) < 35:
				print("BOW MOSS CLIENT INPUT HIT PASS hp=", view.monster_hp)
				quit()
				return
	printerr("BOW MOSS CLIENT INPUT TIMEOUT")
	quit(1)

func key_press(code: Key) -> void:
	key_event(code, true)
	key_event(code, false)

func key_event(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func find_bow_button(node: Node) -> Button:
	if node is Button and node.text == "弓":
		return node
	for child: Node in node.get_children():
		var button := find_bow_button(child)
		if button != null:
			return button
	return null

