extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var weapon := OS.get_environment("YUANLIE_HEAVY_WEAPON")
	var world: Node = load("res://main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var client: Control
	for child in world.get_children():
		if child.get_script() == load("res://playable_client.gd"):
			client = child
	client.start_weapon = weapon
	client.connect_to_test_server()
	var until := Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < until:
		await process_frame
		if client.assets.get("growth", {}).get("learned", {}).has("S_20501") and not client.attack_target().is_empty():
			break
	client.send({"type":"C2S_Attack","target":client.attack_target(),"skill_id":"S_20501"})
	until = Time.get_ticks_msec() + 7000
	while Time.get_ticks_msec() < until:
		await process_frame
		if client.world_3d_view == null:
			continue
		var actor: Dictionary = client.world_3d_view.actors.get(client.identity, {})
		if actor.is_empty() or actor.model.player.current_animation != weapon + "_active102":
			continue
		await create_timer(0.44).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("D:/分光剑影/.local/source_heavy_" + weapon + "_live.png")
		print("HEAVY ACT GRAPHICS PASS ", weapon)
		quit()
		return
	printerr("GRAPHICS FAIL ", client.status.text)
	quit(1)

