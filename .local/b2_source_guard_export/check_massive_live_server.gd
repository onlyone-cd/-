extends SceneTree

const MONSTER := preload("res://b2_monster_ai.gd")
const VOLUMES := preload("res://b2_hit_volumes.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var world: Node3D = load("res://main.tscn").instantiate()
	root.add_child(world)
	var server: Node
	var session := {}
	for frame in range(1200):
		await physics_frame
		for child in world.get_children():
			if child.get_script() == load("res://b0_socket_probe.gd"):
				server = child
				break
		if server != null:
			for candidate: Dictionary in server.peers.values():
				if candidate.has("guard_fighter"):
					session = candidate
					break
		if not session.is_empty():
			break
	if session.is_empty():
		printerr("MASSIVE LIVE FIXTURE NO SESSION")
		quit(1)
		return
	var actor: String = session.id
	var target: String = server.combat_target
	var combo := OS.get_environment("YUANLIE_DEFENDER") == "1"
	var batch_weapon := OS.get_environment("YUANLIE_BATCH_WEAPON")
	var point: Vector3 = session.walker.position + Vector3(0, 0, 1.1 if combo else 1.7)
	server.combat_origin = point
	server.combat.monsters[target].hp = 10000
	server.combat_volumes.queue_free()
	var body := CharacterBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 0
	body.position = point
	world.add_child(body)
	var hit_volumes := VOLUMES.new()
	body.add_child(hit_volumes)
	hit_volumes.add_capsules({"capsules": [{"a": [0, 0.5, 0], "b": [0, 1.1, 0], "radius": 0.4, "horn": false}]}, target)
	server.combat_volumes = hit_volumes
	if not batch_weapon.is_empty():
		if batch_weapon == "W_0003":
			body.position.y += 5.0
			while not server.combat.attacks.has(actor):
				await physics_frame
			while server.combat.attacks.has(actor):
				await physics_frame
			if server.combat.monsters[target].hp != 10000:
				printerr("ERROR: WEAPON MISS CHANGED HP")
				quit(1)
				return
			body.position.y -= 5.0
			print("WEAPON BATCH MISS PASS")
		var progress: Dictionary = server.reward_service.growth_state(actor)
		while server.combat.monsters[target].hp == 10000:
			await physics_frame
		var profile: Dictionary = server.reward_service.growth_config.extra_weapons[batch_weapon]
		var attack: Dictionary = server.combat.attacks[actor]
		var expected := floori(server.reward_service.stats_for(actor).attack * profile.apply_ratio)
		if progress.weapon_id != batch_weapon or attack.source_action_id != profile.source_action_id \
				or 10000 - server.combat.monsters[target].hp != expected:
			printerr("WEAPON BATCH HIT WRONG ", batch_weapon, " ", attack)
			quit(1)
			return
		print("WEAPON BATCH HIT PASS ", batch_weapon, " action=", attack.source_action_id, " damage=", expected)
		return
	if combo:
		var hits: Array[String] = []
		var old_hp := 10000.0
		while hits.size() < 5:
			await physics_frame
			var hp: float = server.combat.monsters[target].hp
			if hp < old_hp:
				var attack: Dictionary = server.combat.attacks[actor]
				hits.append(attack.source_action_id)
				old_hp = hp
		if hits != ["11601", "10801", "11001", "10901", "12100"]:
			printerr("DEFENDER LIVE WRONG HITS ", hits)
			quit(1)
			return
		print("DEFENDER LIVE FIVE HITS PASS ", hits)
		return
	var fighter: Dictionary = session.guard_fighter
	var attack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://b2_combat_config.json")).plains_source_quest.monster.guard_attack
	var ai := MONSTER.new()
	ai.damage = 64
	ai.windup_ticks = 1
	ai.guard_attack = attack
	ai.guard_impact = server.guard_impact
	var players := {actor: {"walker": session.walker, "hp": session.hp, "armor_points": session.armor_points,
		"combat_level": 30, "guard_fighter": fighter}}
	while not fighter.has("absolute_guard_until"):
		await physics_frame
	ai.advance(world, body, players, server.simulation_tick, 0.0, 0.0)
	await physics_frame
	var impact := ai.advance(world, body, players, server.simulation_tick, 0.0, 0.0)
	if impact.get("guard") != "absolute" or impact.get("damage") != 0 or not fighter.has("counter_until"):
		printerr("MASSIVE LIVE GUARD FAIL ", impact)
		quit(1)
		return
	print("MASSIVE LIVE GUARD PASS ", impact)
	server.broadcast_combat({"type": "S2C_CombatResult", "event": impact})
	var baseline: float = server.reward_service.stats_for(actor).attack
	var previous_hp := 10000.0
	var tested_basic := false
	var reported := false
	while true:
		await physics_frame
		if not reported and server.combat.monsters[target].hp < previous_hp:
			var damage: float = previous_hp - server.combat.monsters[target].hp
			previous_hp = server.combat.monsters[target].hp
			if not tested_basic:
				var sword_ratio: float = server.sword_attacks["101001"].apply_ratio
				if damage != floori(baseline * sword_ratio * 1.1) or not fighter.has("counter_until"):
					printerr("MASSIVE LIVE BASIC BONUS FAIL ", damage)
					quit(1)
					return
				tested_basic = true
				print("MASSIVE LIVE BASIC BONUS PASS base=", baseline * sword_ratio, " damage=", damage)
				continue
			if damage != floori(baseline * 5.5):
				printerr("MASSIVE LIVE HIT FAIL ", damage)
				quit(1)
				return
			reported = true
			print("MASSIVE LIVE HIT PASS damage=", damage)



