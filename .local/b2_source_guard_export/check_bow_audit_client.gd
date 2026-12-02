extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var world: Node = load("res://main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var client: Control
	for child in world.get_children():
		if child.get_script() == load("res://playable_client.gd"):
			client = child
	client.start_weapon = "W_0002"
	client.connect_to_test_server()
	var until := Time.get_ticks_msec() + 22000
	while Time.get_ticks_msec() < until:
		await process_frame
		if client.assets.get("growth", {}).get("weapon_id") == "W_0002":
			break
		if Time.get_ticks_msec() + 1000 >= until:
			printerr("BOW UI ASSETS NOT READY")
			quit(1)
			return
	var tabs: TabBar = client.skill_tree_style
	for i in tabs.tab_count:
		if tabs.get_tab_metadata(i) == "bow":
			tabs.current_tab = i
			break
	client.open_skill_tree()
	var entries: Array = client.source_skill_catalog.trees.ranger
	for entry: Dictionary in entries:
		if entry.line == "40901":
			client.show_skill_tree_details(entry)
			break
	await process_frame
	var descriptions := ""
	for child in client.skill_tree_detail.get_children():
		if child is Label:
			descriptions += child.text + "\n"
	if not client.skill_tree_nodes.has("40901") or not descriptions.contains("暂无可学阶书") or not descriptions.contains("四阶连射") or descriptions.contains("已学"):
		printerr("BOW UI FAIL ",descriptions)
		quit(1)
		return
	await RenderingServer.frame_post_draw
	client.skill_tree_window.get_texture().get_image().save_png("D:/分光剑影/.local/source_bow_audit_tree.png")
	client.skill_tree_window.hide()
	client.socket.close()
	world.queue_free()
	await process_frame
	await process_frame
	print("BOW AUDIT GRAPHICS PASS")
	quit()
