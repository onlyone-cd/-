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
	var choice := find_staff_button(client)
	if choice == null:
		printerr("STAFF BUTTON MISSING")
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
				printerr("STAFF AUTO TARGET FAIL")
				quit(1)
				return
			key_press(KEY_E)
			await process_frame
			if client.attack_target() != first:
				printerr("STAFF MANUAL TARGET FAIL")
				quit(1)
				return
			await create_timer(0.2).timeout
			if client.attack_target() != first:
				printerr("STAFF MANUAL TARGET LOST")
				quit(1)
				return
			key_press(KEY_E)
			await process_frame
			if client.attack_target() != targets[0]:
				printerr("STAFF TARGET CYCLE FAIL")
				quit(1)
				return
			print("STAFF AUTO AND MANUAL TARGET PASS")
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("D:/分光剑影/.local/staff_target_live.png")
			key_press(KEY_SPACE)
			attack_sent = true
		for view: Dictionary in client.state.get("visible_monsters", {}).values():
			if attack_sent and int(view.monster_hp) > 0 and int(view.monster_hp) < 35:
				print("STAFF CLIENT INPUT HIT PASS hp=", view.monster_hp)
				key_press(KEY_C)
				await process_frame
				var panel: String = client.character_stats.text
				if not client.character_window.visible or not panel.contains("物理攻击 31.00") \
						or not panel.contains("法术攻击 19.80–30.60") or not panel.contains("力量 50"):
					printerr("CHARACTER PANEL FAIL ",panel)
					quit(1)
					return
				await RenderingServer.frame_post_draw
				var viewport: Viewport = root if root.gui_embed_subwindows else client.character_window
				viewport.get_texture().get_image().save_png("D:/分光剑影/.local/character_stats_live.png")
				print("CHARACTER PANEL PASS ",panel.replace("\n"," | "))
				quit()
				return
	printerr("STAFF CLIENT INPUT TIMEOUT")
	quit(1)

func key_press(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)

func find_staff_button(node: Node) -> Button:
	if node is Button and node.text == "法杖":
		return node
	for child: Node in node.get_children():
		var button := find_staff_button(child)
		if button != null:
			return button
	return null

