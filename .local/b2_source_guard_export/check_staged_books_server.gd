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
				var found := {}
				for instance: String in server.regional_hunters:
					var monster: Dictionary = server.combat.monsters[instance]
					if String(monster.role).begins_with("book_"):
						found[monster.role] = monster.hp
						if monster.role == "book_119104":
							var point: Vector3 = monster.world_position
							session.walker.global_position = point + Vector3(0, 0.02, -2.0)
							var rewards: RefCounted = server.reward_service
							var progress: Dictionary = rewards.growth_state(session.id)
							progress.level = 30
							var gated: bool = not server.can_target_monster(session.walker.position, instance, session.id)
							progress.level = 31
							if not gated or not server.can_target_monster(session.walker.position, instance, session.id):
								printerr("STAGED LIVE GATE FAIL")
								quit(1)
								return
				if found != {"book_118640": 4200, "book_119104": 21857}:
					printerr("STAGED LIVE WRONG SOURCE MONSTERS ",found)
					quit(1)
					return
				session.interest_initialized = false
				print("STAGED LIVE SERVER PASS ", found)
				return
	quit(1)

