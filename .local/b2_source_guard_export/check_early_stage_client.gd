extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.gui_embed_subwindows = true
	var world: Node = load("res://main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var client: Control
	for child in world.get_children():
		if child.get_script() == load("res://playable_client.gd"):
			client = child
	client.connect_to_test_server()
	var deadline := Time.get_ticks_msec() + 9000
	while not client.assets.has("growth") and Time.get_ticks_msec() < deadline:
		await process_frame
	if not client.assets.has("growth") or client.craft_stages.is_empty():
		printerr("缺少客户端阶段清单")
		quit(1)
		return
	client.toggle_quest_journal()
	client.guide_stage.select(3)
	client.refresh_quest_journal()
	await process_frame
	await RenderingServer.frame_post_draw
	var guide: String = client.quest_journal_text.text
	if not ("泰雷斯厚皮箱" in guide and "自由港武器商人诺亚" in guide and "27 重" in guide):
		printerr("打造清单缺字段 ", guide)
		quit(1)
		return
	root.get_texture().get_image().save_png("D:/分光剑影/.local/early_guide_stage_30.png")
	print("EARLY CRAFT GUIDE LIVE PASS ", guide)
	quit()

