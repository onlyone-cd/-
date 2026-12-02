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
				if server.reward_service.growth_state(session.id).weapon_id != "W_0002":
					printerr("BOW MOSS START FAIL")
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
				var far_id: String = server.spawn_regional_monster(far, "spider03")
				session.walker.global_position = world.b2_floor_at(x, z - 5.0) + Vector3.UP * 0.03
				await create_timer(2.0).timeout
				var near_id: String = server.spawn_regional_monster(near, "spider03")
				var hunter: Dictionary = server.regional_hunters[near_id]
				var view: Dictionary = server.monster_interest_instances()[near_id].view
				var body: CapsuleShape3D = hunter.walker.get_child(0).shape
				var hit: CapsuleShape3D = hunter.volume.volumes[0].get_child(0).shape
				if not is_equal_approx(view.size_multiplier, 0.5) or not is_equal_approx(body.radius, 0.28 * 0.65) \
						or not is_equal_approx(hit.radius, server.combat.definitions.spider03.capsules[0].radius * 0.5):
					printerr("MOSS SPIDER SIZE FAIL")
					quit(1)
					return
				print("MOSS SPIDER COLLISION SCALE PASS")
				server.combat.monsters[near_id].hp = 35
				for attempt in range(390):
					await physics_frame
					if int(server.combat.monsters.get(near_id, {}).get("hp", 0)) < 35:
						if server.combat.monsters[far_id].hp != 800:
							printerr("FAR TARGET DAMAGED")
							quit(1)
							return
						print("BOW MOSS INPUT HIT PASS far=", far_id, " near=", near_id,
							" hp=", server.combat.monsters.get(near_id, {}).get("hp", 0))
						return
				printerr("BOW MOSS INPUT MISSED far=", far_id, " near=", near_id)
				quit(1)
				return
	quit(1)

