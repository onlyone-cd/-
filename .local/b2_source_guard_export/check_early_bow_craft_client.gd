extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func wait_for(check: Callable) -> bool:
	var until := Time.get_ticks_msec() + 8000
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
	if not await wait_for(func(): return client.assets.get("growth", {}).get("level") == 20 and client.nearby_npc() == "weapon_smith"):
		printerr("未到弓工匠固定位置 ", client.assets.get("growth", {}))
		quit(1)
		return
	client.toggle_quest_journal()
	client.guide_stage.select(2)
	client.refresh_quest_journal()
	if not client.quest_journal_text.text.contains("朝圣者之弓"):
		quit(1)
		return
	client.quest_journal.hide()
	client.talk_to_npc()
	client.npc_buttons.recipe.pressed.emit()
	if not await wait_for(func(): return client.recipe.get("recipe_id") == "R_92000002" and client.craft_window.visible):
		printerr("弓清单未选中朝圣者之弓 ", client.recipe.get("recipe_id"))
		quit(1)
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("D:/分光剑影/.local/early_bow_craft_live.png")
	var before: float = client.assets.stats.attack
	client.perform_action("craft")
	if not await wait_for(func(): return not client.unequipped_item().is_empty()):
		printerr("弓打造未入包 ",client.status.text)
		quit(1)
		return
	client.perform_action("equip")
	if not await wait_for(func(): return client.assets.get("slots", {}).has("rweapon") and client.assets.stats.attack > before):
		printerr("弓穿戴未更新 ",client.status.text)
		quit(1)
		return
	var equipped: Dictionary = client.assets.equipment[client.assets.slots.rweapon]
	if equipped.item_id != "I_62010600" or int(client.assets.gold) != 21 or int(equipped.physical_min) != 59 or int(equipped.physical_max) != 72:
		printerr("弓成品、攻击或金币不符 ", equipped, client.assets.gold)
		quit(1)
		return
	print("EARLY BOW CRAFT LIVE PASS ", before, " -> ", client.assets.stats.attack, " gold=",client.assets.gold)
	quit()



