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
				var starters := {}
				var count := 0
				for id: String in server.regional_hunters:
					var monster: Dictionary = server.combat.monsters[id]
					if monster.role.begins_with("starter_"):
						count += 1
						starters[monster.role] = id
				if count != 6 or server.combat.definitions.spider03.hp != 800:
					printerr("STARTER ROSTER FAIL ", count)
					quit(1)
					return
				var prog: Dictionary = server.reward_service.growth_state(session.id)
				if prog.level != 0 or prog.weapon_id != "W_0002":
					quit(1)
					return
				for role: String in ["starter_wolf"]:
					var id: String = starters[role]
					var hunter: Dictionary = server.regional_hunters[id]
					var home: Vector3 = hunter.ai.home
					var stand: Vector3 = world.b2_floor_at(home.x, home.z - 9.0)
					session.walker.global_position = stand + Vector3.UP * 0.03
					var initial_hp: int = session.hp
					var min_hp := initial_hp
					var observed_hp: int = server.combat.monsters[id].hp
					var begin := Time.get_ticks_msec()
					print("STARTER FIGHT OPEN ",role," id=",id," initial=",initial_hp," monster=",observed_hp)
					for tick in range(1350):
						await physics_frame
						min_hp = mini(min_hp, int(session.hp))
						if min_hp <= 0:
							printerr("STARTER PLAYER DOWN ", role, " monster=", server.combat.monsters.get(id, {}).get("hp", 0))
							quit(1)
							return
						if not server.regional_hunters.has(id):
							break
					if server.regional_hunters.has(id) or min_hp >= initial_hp:
						printerr("STARTER DUEL FAIL ", role, " hp=", min_hp)
						quit(1)
						return
					print("STARTER DUEL PASS ",role," hp=",min_hp,"/",initial_hp," ms=", Time.get_ticks_msec() - begin)
					await create_timer(0.4).timeout
				var books: Array = server.reward_service.pending_rewards(session.id)
				var intro: String = server.reward_service.weapon_definition("W_0002").intro_id
				if not books.any(func(book: Dictionary) -> bool: return book.item_id == intro):
					printerr("STARTER INTRO MISSING ",intro)
					quit(1)
					return
				print("STARTER HUNT LIVE PASS intro=",intro)
				return
	quit(1)

