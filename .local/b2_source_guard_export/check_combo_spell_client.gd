extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var weapon := "W_0006"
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
		if client.assets.get("growth", {}).get("learned", {}).has("S_52720") and not client.attack_target().is_empty():
			break
	var target: String = client.attack_target()
	var start_hp := int(client.state.get("monster_hp", 0))
	client.send({"type":"C2S_Attack","target":target,"skill_id":"S_52720"})
	var starter := false
	var follow := false
	var sent_at := 0
	until = Time.get_ticks_msec() + 17000
	while Time.get_ticks_msec() < until:
		await process_frame
		if client.world_3d_view == null:
			continue
		var actor: Dictionary = client.world_3d_view.actors.get(client.identity, {})
		if actor.is_empty():
			continue
		var anim: String = actor.model.player.current_animation
		if anim == weapon + "_spell_fire":
			starter = true
			if Time.get_ticks_msec() - sent_at >= 45:
				client.send({"type":"C2S_Attack","target":target,"skill_id":"S_53000"})
				sent_at = Time.get_ticks_msec()
		follow = follow or anim == weapon + "_spell_fire3_fast"
		if starter and follow and int(client.state.get("monster_hp", start_hp)) < start_hp - 100:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("D:/分光剑影/.local/source_staff_flame_combo_hit.png")
			print("FLAME COMBO GRAPHICS PASS HP ",start_hp," -> ",client.state.monster_hp)
			quit()
			return
	printerr("FLAME COMBO GRAPHICS ",starter," ",follow," ",client.status.text," HP ",client.state.get("monster_hp",0))
	quit(1)
