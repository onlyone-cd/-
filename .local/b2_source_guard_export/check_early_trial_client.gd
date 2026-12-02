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
	client.connect_to_test_server()
	var end := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < end:
		await process_frame
		for view: Dictionary in client.state.get("visible_monsters", {}).values():
			if view.get("monster_role") == "trial_20":
				print("EARLY LIVE TRIAL CLIENT PASS ", view.monster_title)
				quit()
				return
	printerr("EARLY LIVE TRIAL CLIENT FAIL")
	quit(1)

