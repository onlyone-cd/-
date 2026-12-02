extends SceneTree


func _initialize() -> void:
	quit(0 if run() else 1)


static func run() -> bool:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://b2_combat_config.json"))
	var combat = preload("res://b2_combat_probe.gd").new()
	combat.configure(config)
	var normal: String = combat.spawn("normal", Vector2.ZERO)
	var elite: String = combat.spawn("elite", Vector2(0, 6))
	var events: Array[Dictionary] = []
	var tick := 1
	var cycle: int = combat.ticks(config.params.atk_windup) + combat.ticks(config.params.atk_active) + combat.ticks(config.params.atk_recovery) + 1
	var far := {"a": Vector2(-8, 0)}
	var ok: bool = combat.start_attack("a", normal, Vector2.RIGHT, tick)
	for frame in range(tick, tick + cycle):
		ok = ok and combat.advance(frame, far).is_empty()
	tick += cycle
	var near := {"a": Vector2(-2, 0), "b": Vector2(-2, 0)}
	ok = ok and combat.start_attack("a", normal, Vector2.LEFT, tick)
	for frame in range(tick, tick + cycle):
		ok = ok and combat.advance(frame, near).is_empty()
	tick += cycle
	for target in [normal, elite]:
		var role: String = combat.monsters[target].role
		var point: Vector2 = combat.monsters[target].point
		near = {"a": point + Vector2(-2, 0), "b": point + Vector2(-2.1, 0)}
		var rounds := ceili(config.params["monster_hp_" + role] / config.params.char_atk / 2.0)
		for round_index in range(rounds):
			ok = ok and combat.start_attack("a", target, Vector2.RIGHT, tick)
			ok = ok and combat.start_attack("b", target, Vector2.RIGHT, tick)
			ok = ok and not combat.start_attack("a", target, Vector2.RIGHT, tick)
			for frame in range(tick, tick + cycle):
				var results: Array[Dictionary] = combat.advance(frame, near)
				if frame < tick + combat.ticks(config.params.atk_windup):
					ok = ok and results.is_empty()
				events.append_array(results)
			tick += cycle
		ok = ok and not combat.start_attack("a", target, Vector2.RIGHT, tick)
	var ends: Array[Dictionary] = events.filter(func(event): return event.type == "death" or event.type == "part_break")
	var normal_hits: Array[Dictionary] = events.filter(func(event): return event.type == "hit" and event.instance == normal)
	var elite_hits: Array[Dictionary] = events.filter(func(event): return event.type == "hit" and event.instance == elite)
	var death_ticks := {}
	for event in ends:
		if event.type == "death":
			death_ticks[event.instance] = event.tick
		print("B2_EVENT ", JSON.stringify(event))
	ok = ok and ends.size() == 3 and death_ticks.size() == 2
	ok = ok and normal_hits.size() == ceili(config.params.monster_hp_normal / config.params.char_atk)
	ok = ok and elite_hits.size() == ceili(config.params.monster_hp_elite / config.params.char_atk)
	var replacements := {}
	for frame in range(tick, tick + combat.ticks(config.params.monster_respawn) + 1):
		for event in combat.advance(frame, {}):
			ok = ok and event.type == "respawn" and event.instance != event.previous and not replacements.has(event.previous)
			ok = ok and event.tick - int(death_ticks.get(event.previous, -1)) == combat.ticks(config.params.monster_respawn)
			ok = ok and not combat.monsters[event.instance].broken and combat.monsters[event.instance].part_damage == 0
			replacements[event.previous] = event.instance
			print("B2_EVENT ", JSON.stringify(event))
	ok = ok and replacements.size() == 2
	print("B2_COMBAT ", "PASS" if ok else "FAIL", " normal_hits=", normal_hits.size(), " elite_hits=", elite_hits.size())
	return ok
