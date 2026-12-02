extends SceneTree

func _initialize() -> void:
	run.call_deferred()


func wait_for(check: Callable) -> bool:
	var until := Time.get_ticks_msec() + 7000
	while Time.get_ticks_msec() < until:
		await process_frame
		if check.call():
			return true
	return false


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
	if not await wait_for(func(): return client.assets.has("growth")):
		printerr("SUPPLY LIVE NO ASSETS")
		quit(1)
		return
	await create_timer(0.4).timeout
	client.send({"type": "C2S_AssetQuery"})
	client.send({"type": "C2S_RecipeQuery", "npc_id": "N_003021", "recipe_id": "R_61514600"})
	if not await wait_for(func(): return client.recipe.get("recipe_id") == "R_61514600"):
		printerr("SUPPLY LIVE NO RECIPE ",client.status.text)
		quit(1)
		return
	client.show_source_window(client.craft_window, "craft", Vector2i(870, 580))
	client.refresh_buttons()
	client.refresh_craft_window()
	if client.craft_recipe_picker.item_count < 60 or not client.craft_materials.text.contains("泰雷斯皮料箱"):
		printerr("SUPPLY LIVE PICKER EMPTY")
		quit(1)
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("D:/分光剑影/.local/early_guide_craft_live.png")
	client.command({"type": "C2S_Craft", "recipe_id": "R_61514600", "npc_id": "N_003021", "recipe_version": 1})
	if not await wait_for(func():
		var items: Array = client.assets.get("equipment", {}).values()
		return items.any(func(item): return item.item_id == "I_61514600")):
		printerr("SUPPLY LIVE CRAFT FAIL ",client.status.text)
		quit(1)
		return
	print("SUPPLY LIVE PASS recipes=", client.craft_recipe_picker.item_count, " gold=", client.assets.gold)
	quit(0)

