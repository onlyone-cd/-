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
				var rates := {"normal":0.3, "elite":0.3, "boss":0.4}
				var rewards: RefCounted = server.reward_service
				var visited := {}
				for id: String in active:
					var view: Dictionary = active[id].view
					var role: String = view.monster_role
					var d: Dictionary = defs[role]
					var tier: String = d.get("size_tier", "elite" if role == "book_119104" else "normal")
					var multiplier: float = 0.5 if role == "spider03" else rates[tier]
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
					await verify_weapons(server, session, world)
					return
				printerr("LIVE SWORD MISSED ", server.combat.attacks)
				quit(1)
				return
	quit(1)


func verify_weapons(server: Node, session: Dictionary, world: Node3D) -> void:
	var rewards: RefCounted = server.reward_service
	var progress: Dictionary = rewards.growth_state(session.id)
	var peer: WebSocketPeer = server.peers.find_key(session)
	var points := []
	for hunter: Dictionary in server.regional_hunters.values():
		points.append(hunter.ai.home)
	var marker: Array = server.terrain.plains.quest_markers.objective.position
	var home: Vector3 = world.b2_floor_at(float(marker[0]) - 1.0, float(marker[2]) + 5.0)
	for weapon: String in ["W_0006","W_0001","W_0002","W_0003","W_0004","W_0005","W_0007","W_0008","S_50501","S_52770"]:
		while server.combat.attacks.has(session.id) or server.simulation_tick < int(server.sword_ready_tick.get(session.id, 0)):
			await physics_frame
		var skill := weapon if weapon.begins_with("S_") else ""
		progress.weapon_id = weapon if skill.is_empty() else "W_0006"
		progress.owned_weapons[progress.weapon_id] = true
		progress.weapons[progress.weapon_id] = "book"
		var fighter: Dictionary = session.guard_fighter
		fighter.weapon = rewards.weapon_definition(progress.weapon_id).get("source_form", fighter.weapon)
		fighter.combat_stance = true
		fighter.energy = 9999
		if not skill.is_empty():
			progress.learned[skill] = 1
		var target: String = server.spawn_regional_monster(home, "spider03")
		var distance := 5.0 if weapon in ["W_0002","S_50501"] else (1.0 if weapon == "W_0004" else 1.35)
		session.walker.global_position = world.b2_floor_at(home.x, home.z - distance) + Vector3.UP * 0.03
		server.combat.monsters[target].hp = 1
		await physics_frame
		await physics_frame
		if weapon == "W_0002":
			server.handle_request(peer, session, {"type":"C2S_Attack","target":target,"bow_phase":"aim"}, Time.get_ticks_msec())
			await create_timer(0.8).timeout
		if skill == "S_52770":
			var profile: Dictionary = server.source_area_spell_ranks[skill]["1"]
			print("STAFF AREA RANGE ", profile.get("impacts", profile))
		var message := {"type":"C2S_Attack","target":target,"skill_id":skill}
		if weapon == "W_0002":
			message.bow_phase = "release"
		server.handle_request(peer, session, message, Time.get_ticks_msec())
		for frame in range(220):
			await physics_frame
			if not server.regional_hunters.has(target):
				print("SMALL TARGET HIT PASS ", weapon, " distance=", distance)
				break
		if server.regional_hunters.has(target):
			printerr("SMALL TARGET MISSED ", weapon, " home=", home, " player=", session.walker.position)
			quit(1)
			return
	print("ALL WEAPONS HIT PASS")





