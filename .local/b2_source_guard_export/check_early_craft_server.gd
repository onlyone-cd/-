extends SceneTree

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var world: Node3D = load("res://main.tscn").instantiate()
	root.add_child(world)
	for frame in range(1200):
		await physics_frame
		for server in world.get_children():
			if server.get_script() != load("res://b0_socket_probe.gd"):
				continue
			for session: Dictionary in server.peers.values():
				if not session.has("walker") or session.get("id", "") != "test_a":
					continue
				session.walker.global_position = world.as_vector(server.terrain.markers.smith.position)
				var rewards: RefCounted = server.reward_service
				var fixture: Dictionary = rewards.source_supply.recipes.R_61514600
				rewards.inventories.test_a = fixture.materials.duplicate()
				rewards.gold.test_a = 1000
				rewards.growth_state("test_a").level = 15
				rewards.growth_state("test_a").wear_progress = {"W_0001": 15}
				print("SUPPLY LIVE FIXTURE READY ", server.outfit_smiths, " gather=", server.gather_site_titles)
				return
	quit(1)



