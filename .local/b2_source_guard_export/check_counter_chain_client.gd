extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func wait_for(check: Callable, duration := 7000) -> bool:
	var until := Time.get_ticks_msec() + duration
	while Time.get_ticks_msec() < until:
		await process_frame
		if check.call():
			return true
	return false

func run() -> void:
	var world: Node = load("res://main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var client: Control
	for child in world.get_children():
		if child.get_script() == load("res://playable_client.gd"):
			client = child
	client.connect_to_test_server()
	if not await wait_for(func(): return client.assets.get("growth", {}).get("learned", {}).has("S_10701") and not client.attack_target().is_empty()):
		fail("角色或技能未加载")
		return
	var before_tick: int = client.state.tick
	client.send({"type":"C2S_Attack","target":client.attack_target(),"skill_id":"S_10701"})
	if not await wait_for(func(): return current_motion(client) == "defender_active2"):
		fail("突进动作未播放")
		return
	await create_timer(0.38).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("D:/分光剑影/.local/source_rush_live.png")
	if not await wait_for(func(): return int(client.state.tick) >= before_tick + 80 and client.state.get("counter_ticks",0) > 0):
		fail("等候权威反击或收招超时 tick=" + str(client.state.get("tick",0)) + " before=" + str(before_tick) + " counter=" + str(client.state.get("counter_ticks",-1)))
		return
	client.send({"type":"C2S_Attack","target":client.attack_target(),"skill_id":"S_12600"})
	if not await wait_for(func(): return current_motion(client) == "defender_active14"):
		fail("猛击动作未播放 " + client.status.text)
		return
	await create_timer(0.58).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("D:/分光剑影/.local/source_slam_live.png")
	print("SOURCE COUNTER GRAPHICS PASS")
	quit()

func current_motion(client: Control) -> String:
	if client.world_3d_view == null:
		return ""
	var actor: Dictionary = client.world_3d_view.actors.get(client.identity,{})
	return "" if actor.is_empty() else actor.model.player.current_animation

func fail(message: String) -> void:
	printerr(message)
	quit(1)



