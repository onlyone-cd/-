extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var weapon := "W_0002"
	var world: Node = load("res://main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var client: Control
	for child in world.get_children():
		if child.get_script() == load("res://playable_client.gd"):
			client = child
	client.start_weapon = weapon
	client.connect_to_test_server()
	var until := Time.get_ticks_msec() + 21000
	while Time.get_ticks_msec() < until:
		await process_frame
		if client.assets.get("growth", {}).get("learned", {}).has("S_94001") and not client.attack_target().is_empty():
			break
	var target: String = client.attack_target()
	var start_hp := int(client.state.get("monster_hp", 0))
	client.send({"type":"C2S_Attack","target":target,"skill_id":"S_94001"})
	var cast := false
	var fire := false
	until = Time.get_ticks_msec() + 17000
	while Time.get_ticks_msec() < until:
		await process_frame
		if client.world_3d_view == null:
			continue
		var actor: Dictionary = client.world_3d_view.actors.get(client.identity, {})
		if actor.is_empty():
			continue
		var anim: String = actor.model.player.current_animation
		cast = cast or anim == "bow_cast"
		if anim == "bow_fire" and not fire:
			fire = true
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("D:/分光剑影/.local/project_bow_live.png")
		if fire and cast and int(client.state.get("monster_hp", start_hp)) <= start_hp - 13:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("D:/分光剑影/.local/project_bow_hit.png")
			print("PROJECT BOW GRAPHICS PASS HP ",start_hp," -> ",client.state.monster_hp)
			quit()
			return
	printerr("PROJECT BOW GRAPHICS ",cast," ",fire," ",client.status.text," HP ",client.state.get("monster_hp",0))
	quit(1)



