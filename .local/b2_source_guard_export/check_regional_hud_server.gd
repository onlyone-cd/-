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
				if session.get("id", "") != "test_a":
					continue
				if server.reward_service.growth_state(session.id).weapon_id != "W_0006":
					printerr("STAFF START FAIL")
					quit(1)
					return
				for id: String in server.regional_hunters.keys():
					server.regional_hunters[id].walker.queue_free()
					server.regional_hunters.erase(id)
					server.combat.monsters.erase(id)
				var marker: Array = server.terrain.plains.quest_markers.objective.position
				var x := float(marker[0]) - 1.0
				var z := float(marker[2]) + 5.0
				var near: Vector3 = world.b2_floor_at(x, z)
				var far: Vector3 = world.b2_floor_at(x + 10.0, z)
				var far_id: String = server.spawn_regional_monster(far, "hunt_107001")
				session.walker.global_position = world.b2_floor_at(x, z - 1.35) + Vector3.UP * 0.03
				await create_timer(2.0).timeout
				var near_id: String = server.spawn_regional_monster(near, "spider03")
				var snapshot: Dictionary = server.monster_interest_instances()
				if snapshot[near_id].view.size_multiplier != 0.5 or snapshot[far_id].view.size_multiplier != 0.5:
					printerr("NORMAL SCALE FAIL")
					quit(1)
					return
				for attempt in range(420):
					await physics_frame
					if session.hp < session.hp_max:
						if server.regional_hunters[near_id].has("contributors"):
							printerr("PLAYER HIT FIRST")
							quit(1)
							return
						print("REGIONAL AGGRO HUD PASS hp=",session.hp," max=",session.hp_max)
						return
				printerr("REGIONAL DAMAGES FAIL ",session.hp," ",server.regional_hunters[near_id].ai.target_id)
				quit(1)
				return
	quit(1)
