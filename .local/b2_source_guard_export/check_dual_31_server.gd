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
				session.walker.global_position = server.combat_origin + Vector3(0, 0.04, -1.8)
				var rewards: RefCounted = server.reward_service
				var fixture: Dictionary = rewards.source_supply.project_recipes.R_92000002
				rewards.inventories.test_a = fixture.materials.duplicate()
				rewards.gold.test_a = 1000
				rewards.growth_state("test_a").level = 20
				rewards.growth_state("test_a").learned = {"S_34500": 5}
				server.monster_ai.damage = 1
				server.monster_ai.damage_max = 1
				server.refresh_shared_health(session)
				if rewards.workshop.start_gold != 0:
					printerr("DEFAULT GOLD FAIL ", rewards.workshop.start_gold)
					quit(1)
					return
				print("SUPPLY LIVE FIXTURE READY ", session.guard_fighter)
				return
	quit(1)








