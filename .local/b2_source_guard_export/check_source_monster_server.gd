extends SceneTree

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var world: Node3D = load("res://main.tscn").instantiate()
	root.add_child(world)
	for frame in range(1300):
		await physics_frame
		for server in world.get_children():
			if server.get_script() != load("res://b0_socket_probe.gd"):
				continue
			for session: Dictionary in server.peers.values():
				if not session.has("walker") or session.get("id", "") != "test_a":
					continue
				var c: RefCounted = server.combat
				var role_hp := {"normal": 4100, "elite": 76140, "spider03": 800, "book_118640": 4200, "book_119104": 21857}
				for role: String in role_hp:
					var fixture: String = c.spawn(role, Vector2.ZERO)
					if c.monsters[fixture].hp != role_hp[role] or not c.definitions[role].has("armor_points"):
						printerr("ERROR: SOURCE MONSTER PROFILE ",role)
						quit(1)
						return
					c.monsters.erase(fixture)
				var id: String = server.combat_target
				var source: Dictionary = c.definitions[c.monsters[id].role]
				var ai: RefCounted = server.monster_ai
				if ai.damage != int(source.damage) or ai.damage_max != int(source.damage_max) or ai.chase_speed != float(source.speed):
					printerr("ERROR: SOURCE MONSTER AI RANGE")
					quit(1)
					return
				var expected: float = 100 * c.source_monster_physical_factor(30, "W_0001", source)
				var applied: Dictionary = server.resolve_player_hit_damage({"target":id, "actor":session.id, "damage":100.0, "weapon_id":"W_0001", "skill_id":""})
				if not is_equal_approx(float(applied.damage), expected) or expected >= 100 or expected <= 0:
					printerr("ERROR: SOURCE MONSTER ARMOR ",applied)
					quit(1)
					return
				session.walker.global_position = server.combat_origin + Vector3(0, 0.02, 4)
				print("SOURCE MONSTER LIVE SERVER PASS hp=", c.monsters[id].hp, " armor=", source.armor_points, " raw100=", applied.damage)
				return
	quit(1)


