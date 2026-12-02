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
				var defs: Dictionary = server.combat.definitions
				var active: Dictionary = server.monster_interest_instances()
				var rates := {"normal":0.2, "elite":0.3, "boss":0.4}
				var rewards: RefCounted = server.reward_service
				var visited := {}
				for id: String in active:
					var view: Dictionary = active[id].view
					var role: String = view.monster_role
					var d: Dictionary = defs[role]
					var tier: String = d.get("size_tier", "elite" if role == "book_119104" else "normal")
					var multiplier: float = rates[tier]
					if not is_equal_approx(view.size_multiplier, multiplier):
						printerr("SNAPSHOT SCALE FAIL ", role, " ", view)
						quit(1)
						return
					if not server.regional_hunters.has(id):
						continue
					var hunter: Dictionary = server.regional_hunters[id]
					var body: CollisionShape3D = hunter.walker.get_child(0)
					var original: Dictionary = d.capsules[0]
					var hit: CollisionShape3D = hunter.volume.volumes[0].get_child(0)
					if not is_equal_approx(body.shape.radius, 0.28 * multiplier * view.rig_scale) \
							or not is_equal_approx(hit.shape.radius, original.radius * multiplier):
						printerr("HIT SCALE FAIL ", role)
						quit(1)
						return
					if not role.begins_with("hunt_"):
						continue
					visited[role] = true
					var listed: Array = rewards.source_supply.loot[d.death_pool]
					var paid := 0
					seed(456)
					for i in range(160):
						var event := {"type":"death","instance":id + "-drop-fixture-" + str(i),"source_pool":d.death_pool}
						for reward: Dictionary in rewards.source_death_rewards(event, {"fixed_loot_fixture":true}):
							var notice: Dictionary = reward.notice
							var matches := listed.filter(func(row: Dictionary) -> bool: return row.item_id == notice.item_id \
									and row.min <= notice.quantity and notice.quantity <= row.max)
							if matches.is_empty():
								printerr("UNEXPECTED LOOT ", role, " ", notice)
								quit(1)
								return
							paid += 1
						if not rewards.source_death_rewards(event, {"fixed_loot_fixture":true}).is_empty():
							printerr("DUPLICATE LOOT ", role)
							quit(1)
							return
					if paid == 0:
						printerr("NO LOOT ", role)
						quit(1)
						return
					print("HUNTER PASS ", role, " ", view.rig, " ", view.rig_scale * multiplier, " pool=", d.death_pool, " entries=", listed.size(), " notices=", paid)
				if visited.size() != 7:
					printerr("ROSTER FAIL ", visited)
					quit(1)
					return
				rewards.rewards.clear()
				var marker: Array = server.terrain.plains.quest_markers.objective.position
				session.walker.global_position = server.get_parent().b2_floor_at(float(marker[0]),float(marker[2])+9.0)
				print("SUPPLY LIVE FIXTURE READY spawned=", active.size(), " regional=", server.regional_hunters.size(), " configs=", defs.size())
				var target := ""
				for id: String in active:
					if active[id].view.monster_role == "hunt_107001":
						target = id
						break
				await create_timer(2.5).timeout
				var hunter: Dictionary = server.regional_hunters[target]
				var home: Vector3 = hunter.ai.home
				var player_floor: Vector3 = world.b2_floor_at(home.x, home.z - 1.4)
				session.walker.global_position = player_floor
				server.combat.monsters[target].hp = 1
				var progress: Dictionary = rewards.growth_state(session.id)
				var before_xp := int(progress.get("common_xp", 0))
				var before_mastery := int(progress.mastery.get("W_0001", 0))
				var source_level := int(defs.hunt_107001.source_level)
				server.combat_intents[session.id] = {"target":target,"skill":""}
				for tick in range(100):
					await physics_frame
					if server.regional_hunters.has(target):
						continue
					if rewards.pending_rewards(session.id).is_empty():
						printerr("LIVE KILL HAD NO SOURCE LOOT")
						quit(1)
						return
					if not server.regional_respawns.any(func(row: Dictionary) -> bool: return row.role == "hunt_107001"):
						printerr("LIVE KILL DID NOT SCHEDULE RESPAWN")
						quit(1)
						return
					var reward_points := mini(500, 10 * source_level)
					if int(progress.common_xp) - before_xp != reward_points or int(progress.mastery.W_0001) - before_mastery != reward_points + 1:
						printerr("LIVE KILL PROGRESSION FAIL ", progress)
						quit(1)
						return
					print("LIVE KILL PROGRESSION PASS source_level=", source_level, " common=", reward_points, " mastery=", reward_points + 1)
					print("HUNTER LIVE SWORD KILL PASS ", target, " ", rewards.pending_rewards(session.id))
					return
				printerr("LIVE SWORD MISSED ", server.combat.attacks)
				quit(1)
				return
	quit(1)



