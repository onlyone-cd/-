extends SceneTree

const GUARD := preload("res://b2_guard_probe.gd")
const COMBAT := preload("res://b2_combat_probe.gd")
const REWARD := preload("res://c1_reward_probe.gd")
const STRIKE := preload("res://b2_massive_strike.gd")
const MONSTER := preload("res://b2_monster_ai.gd")
const ACTOR := "guard"


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var config := read_config("b2_combat_config.json")
	var data := read_config("c1_reward_config.json")
	var rewards := REWARD.new()
	rewards.workshop = data.workshop
	rewards.growth_config = data.growth
	rewards.flow_kits = read_config("flow_kits.json").kits
	rewards.growth_state(ACTOR).level = 40
	rewards.growth_state(ACTOR).wear_progress = {data.growth.weapon_id: 40}
	rewards.equipment[ACTOR] = {"1": config.guard_probe.shield}
	var gear := rewards.equip_item(ACTOR, {"command_id": "1", "equipment_id": "1"})
	if not gear.has("stats"):
		printerr("GUARD SHIELD EQUIP FAIL ", gear)
		quit(1)
		return
	var stats: Dictionary = gear.stats
	var ok: bool = stats.armor_points == 32 and stats.magic_armor_points == 26
	var guard := GUARD.new()
	guard.profile = config.guard_probe
	var fighter := {"stamina": 100, "combat_stance": true}
	var progress: Dictionary = rewards.growth_state(ACTOR)
	progress.learned.merge({"S_10301": 2, "S_12000": 1, "S_11501": 1})
	guard.sync_fighter(fighter, rewards, ACTOR)
	ok = fighter.weapon == "1hs" and fighter.shield and fighter.mastery_rank == 2 \
		and fighter.has_counter_license and fighter.bastion_rank == 1 and ok
	ok = guard.start_guard(fighter, fighter.weapon, fighter.shield, 0) == "101050" and ok
	for weapon in ["1hs", "1hb"]:
		ok = check_weapon(config, stats, weapon) and ok
	ok = check_dodge(config, stats) and ok
	var removed := rewards.equip_item(ACTOR, {"command_id": "2", "equipment_id": "1", "unequip": true})
	ok = removed.stats.armor_points == 0 and removed.stats.magic_armor_points == 0 and ok
	guard.sync_fighter(fighter, rewards, ACTOR)
	ok = not fighter.shield and not fighter.has("guard_started_tick") and ok
	ok = guard.start_guard(fighter, fighter.weapon, fighter.shield, 1) == "101060" and ok
	progress.weapon_id = "W_0002"
	guard.sync_fighter(fighter, rewards, ACTOR)
	ok = not fighter.has("guard_started_tick") and guard.start_guard(fighter, fighter.weapon, false, 2).is_empty() and ok
	ok = await check_monster_impact(config) and ok
	ok = check_bastion_ranks(config) and ok
	print("GUARD AND COUNTER PIPELINE ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func check_monster_impact(config: Dictionary) -> bool:
	var guard := GUARD.new()
	guard.profile = config.guard_probe
	var strike := STRIKE.new()
	strike.profile = config.massive_strike
	var combat := COMBAT.new()
	combat.configure(config)
	var monster := CharacterBody3D.new()
	monster.collision_mask = 0
	var walker := CharacterBody3D.new()
	walker.position.z = 1.5
	root.add_child(monster)
	root.add_child(walker)
	await physics_frame
	await physics_frame
	var ok := true
	var spider: Dictionary = config.plains_source_quest.monster
	var source_attack: Dictionary = spider.guard_attack
	ok = source_attack.source_action_id == "210700301" and source_attack.level == 8 \
		and source_attack.grade == 3 and source_attack.crash == "partial" and source_attack.source_guardable \
		and not source_attack.partial_hit and not source_attack.perfect_only and ok
	ok = guard.profile.bastion_ranks[0].source_buff_id == "1361" and ok
	for weapon in ["1hs", "1hb"]:
		var ai := MONSTER.new()
		ai.damage = int(spider.damage)
		ai.windup_ticks = 1
		ai.physical_source_level = int(spider.source_level)
		ai.guard_attack = source_attack
		ai.guard_impact = guard.resolve_monster_impact.bind(combat, strike, 0.0)
		var fighter := {"mastery_rank": 0, "grade": 3, "has_counter_license": true,
			"attack": 100.0, "energy": 49, "stamina": 4, "learned_rank": 5, "combat_stance": true}
		var victim := {"walker": walker, "hp": 2000, "armor_points": 0, "combat_level": 8,
			"guard_fighter": fighter}
		var players := {ACTOR: victim}
		var shield_action := "101050" if weapon == "1hs" else "102050"
		var weapon_action := "101060" if weapon == "1hs" else "102060"
		ok = guard.start_guard(fighter, weapon, true, 0).is_empty() and fighter.stamina == 4 and ok
		fighter.stamina = 100
		ok = guard.start_guard(fighter, "bow", false, 0).is_empty() and fighter.stamina == 100 and ok
		fighter.combat_stance = false
		ok = guard.start_guard(fighter, weapon, true, 0).is_empty() and fighter.stamina == 100 and ok
		fighter.combat_stance = true
		ok = guard.start_guard(fighter, weapon, false, 0) == weapon_action and ok
		guard.end_guard(fighter)
		ok = guard.start_guard(fighter, weapon, true, 0) == shield_action and fighter.stamina == 90 and ok
		ok = guard.start_guard(fighter, weapon, true, 0).is_empty() and fighter.stamina == 90 and ok
		fighter.guard_facing = Vector2.DOWN
		ai.advance(monster, monster, players, 0, 0.0, 0.0)
		var back := ai.advance(monster, monster, players, 1, 0.0, 0.0)
		fighter.guard_facing = Vector2.UP
		ai.advance(monster, monster, players, 2, 0.0, 0.0)
		var perfect := ai.advance(monster, monster, players, 3, 0.0, 0.0)
		ok = back.get("damage") == 64 and perfect.get("guard") == "perfect" \
			and not fighter.has("counter_until") and ok
		ok = guard.cast_bastion(fighter, combat, 4) == "unlearned" and ok
		fighter.bastion_rank = 1
		ok = guard.cast_bastion(fighter, combat, 4) == "resource" and not fighter.has("bastion_ready_tick") and ok
		fighter.energy = 100
		ok = guard.cast_bastion(fighter, combat, 4) == "started" and fighter.energy == 50 and ok
		ok = fighter.absolute_guard_until == 4 + combat.ticks(4.0) \
			and fighter.bastion_ready_tick == 4 + combat.ticks(45.0) and ok
		ok = guard.cast_bastion(fighter, combat, 5) == "cooldown" and fighter.energy == 50 and ok
		ai.advance(monster, monster, players, 4, 0.0, 0.0)
		var absolute := ai.advance(monster, monster, players, 5, 0.0, 0.0)
		var target: String = combat.spawn("normal", Vector2.DOWN * 2)
		combat.monsters[target].hp = 1000.0
		ok = absolute.get("damage") == 0 and absolute.get("guard") == "absolute" and victim.hp == 1936 \
			and fighter.get("counter_until") == 5 + combat.ticks(10.0) and ok
		ok = strike.cast(combat, fighter, ACTOR, target, Vector2.DOWN, 6) == "started" and ok
		for tick in range(6, 127):
			combat.advance(tick, {ACTOR: Vector2.ZERO}, func(_actor, _target, _aim, _broken): return 0)
		ok = combat.monsters[target].hp == 450 and fighter.stamina == 60 and not fighter.has("counter_until") and ok
		ai.advance(monster, monster, players, 6, 0.0, 0.0)
		walker.position.z = -1.5
		var miss := ai.advance(monster, monster, players, 7, 0.0, 0.0)
		walker.position.z = 1.5
		ok = miss.get("hit") == false and miss.get("damage") == 0 and victim.hp == 1936 \
			and not fighter.has("counter_until") and ok
		var expiry: int = fighter.absolute_guard_until
		ai.advance(monster, monster, players, expiry - 1, 0.0, 0.0)
		var expired := ai.advance(monster, monster, players, expiry, 0.0, 0.0)
		ok = expired.get("guard") == "perfect" and not fighter.has("counter_until") and ok
		guard.end_guard(fighter)
		victim.toughness_physical_reduction = 0.1
		ai.advance(monster, monster, players, expiry + 1, 0.0, 0.0)
		var unguarded := ai.advance(monster, monster, players, expiry + 2, 0.0, 0.0)
		ok = unguarded.get("damage") == 58 and not unguarded.has("guard") and victim.hp == 1878 \
			and not fighter.has("counter_until") and ok
		var ready: int = fighter.bastion_ready_tick
		ok = guard.start_guard(fighter, weapon, false, ready) == weapon_action and ok
		ok = guard.cast_bastion(fighter, combat, ready) == "started" and fighter.energy == 0 and ok
		ai.advance(monster, monster, players, ready, 0.0, 0.0)
		var without_shield := ai.advance(monster, monster, players, ready + 1, 0.0, 0.0)
		ok = without_shield.get("guard") == "partial" and not fighter.has("counter_until") and ok
		print("MONSTER GUARD IMPACT ", weapon, " back=", back.get("damage"), " guard=", absolute.get("guard"),
			" counter_damage=", 1000 - combat.monsters[target].hp,
			" bastion_expired=", expired.get("guard"), " miss_damage=", miss.get("damage"),
			" unguarded_damage=", unguarded.get("damage"), " no_shield=", without_shield.get("guard"))
	monster.queue_free()
	walker.queue_free()
	return ok


func check_bastion_ranks(config: Dictionary) -> bool:
	var guard := GUARD.new()
	guard.profile = config.guard_probe
	var strike := STRIKE.new()
	strike.profile = config.massive_strike
	var combat := COMBAT.new()
	combat.configure(config)
	var ok := true
	for weapon in ["1hs", "1hb"]:
		for rank in range(1, 4):
			var fighter := {"weapon": weapon, "combat_stance": true, "mastery_rank": 0,
				"energy": 100, "stamina": 100, "bastion_rank": rank, "guard_facing": Vector2.UP}
			var victim := {"armor_points": 0, "combat_level": 8, "guard_fighter": fighter}
			var attack: Dictionary = config.plains_source_quest.monster.guard_attack
			var duration := [4, 6, 8][rank - 1] as int
			var expiry := 10 + combat.ticks(duration)
			var reduction := [0.8, 0.75, 0.7][rank - 1] as float
			ok = guard.cast_bastion(fighter, combat, 10) == "started" and fighter.energy == 50 \
				and fighter.absolute_guard_until == expiry and fighter.bastion_ready_tick == 10 + combat.ticks(45) and ok
			var active := guard.resolve_monster_impact(victim, attack, 100, expiry - 1, Vector2.DOWN, combat, strike, 0.0)
			var expired := guard.resolve_monster_impact(victim, attack, 100, expiry, Vector2.DOWN, combat, strike, 0.0)
			ok = active.get("damage") == roundi(100 * reduction) and active.get("guard") == "" \
				and expired.is_empty() and guard.apply_bastion_damage(100, fighter, expiry - 1, "magic") == roundi(100 * reduction) \
				and guard.apply_bastion_damage(100, fighter, expiry, "magic") == 100 and ok
			print("BASTION ", weapon, " rank=", rank, " duration=", duration, " damage=", active.get("damage"))
	return ok


func check_weapon(config: Dictionary, stats: Dictionary, weapon: String) -> bool:
	var guard := GUARD.new()
	guard.profile = config.guard_probe
	var strike := STRIKE.new()
	strike.profile = config.massive_strike
	var combat := COMBAT.new()
	combat.configure(config)
	var fighter := {"armor_points": stats.armor_points, "level": 40, "grade": 3,
		"mastery_rank": 0, "has_counter_license": true, "stamina": 100, "attack": 100.0,
		"learned_rank": 1, "combat_stance": true}
	var arrow: Dictionary = guard.profile.attacks["50501"].merged({"level": 40, "grade": 3})
	var heavy: Dictionary = guard.profile.attacks["10601"].merged({"level": 40, "grade": 3})
	var ok := not guard.begin_guard(fighter, "bow", true, 0)
	fighter.armor_points = 0
	ok = guard.begin_guard(fighter, weapon, false, 0) and ok
	var no_shield := guard.resolve(combat, fighter, arrow, 500, 1, 1.0, 0.0)
	ok = no_shield.guard == "partial" and no_shield.damage == 250 and ok
	fighter.armor_points = stats.armor_points
	ok = guard.begin_guard(fighter, weapon, true, 0) and ok
	ok = is_equal_approx(guard.perfect_guard_percent(fighter, arrow), 77.1) and ok
	var partial := guard.resolve(combat, fighter, arrow, 500, 120, 0.5, 99.0)
	var late := guard.resolve(combat, fighter, arrow, 500, 121, 1.0, 99.0)
	var back := guard.resolve(combat, fighter, arrow, 500, 121, -1.0, 0.0)
	var perfect := guard.resolve(combat, fighter, arrow, 500, 121, 1.0, 0.0)
	ok = partial.guard == "partial" and partial.damage == 158 and partial.effective_armor == 64 and ok
	ok = late.effective_armor == 32 and back.guard.is_empty() and back.damage == 500 and ok
	ok = perfect.guard == "perfect" and perfect.damage == 0 and not fighter.has("counter_until") and ok
	fighter.mastery_rank = guard.profile.mastery_ranks.back()
	ok = is_equal_approx(guard.perfect_guard_percent(fighter, arrow), 98.1) and ok
	var skilled := guard.resolve(combat, fighter, arrow, 500, 1, 1.0, 99.0)
	ok = skilled.guard == "partial" and skilled.damage == 9 and skilled.effective_armor == 256 and ok
	ok = guard.resolve(combat, fighter, heavy, 500, 121, 1.0, 0.0).guard.is_empty() and ok

	var target := combat.spawn("normal", Vector2(0, 1.6))
	combat.monsters[target].hp = 1000
	fighter.absolute_guard_until = 121 + combat.ticks(guard.profile.bastion_ranks[0].duration_seconds)
	ok = guard.resolve(combat, fighter, heavy, 500, fighter.absolute_guard_until, 1.0, 0.0).guard.is_empty() and ok
	ok = guard.resolve(combat, fighter, heavy, 500, 121, -1.0, 0.0).guard.is_empty() and ok
	ok = combat.start_attack("attacker", target, Vector2.DOWN, 121, 500.0) and ok
	var resolve := func(attack: Dictionary, tick: int) -> Dictionary:
		return guard.resolve(combat, fighter, heavy, int(attack.damage), tick, 1.0, 99.0)
	var contact := func(_actor, _target, _aim, _broken): return 0
	for tick in range(121, 180):
		for event: Dictionary in combat.advance(tick, {"attacker": Vector2.ZERO}, contact, Callable(), resolve.bind(tick)):
			if event.get("guard") == "absolute":
				fighter.has_counter_license = false
				strike.on_absolute_guard(fighter, combat, tick)
				ok = not fighter.has("counter_until") and ok
				fighter.has_counter_license = true
				strike.on_absolute_guard(fighter, combat, tick)
				ok = fighter.get("counter_until") == tick + combat.ticks(10.0) and ok
	ok = combat.monsters[target].hp == 1000 and fighter.has("counter_until") and ok
	ok = strike.cast(combat, fighter, ACTOR, target, Vector2.DOWN, 180) == "started" and ok
	for tick in range(180, 301):
		combat.advance(tick, {ACTOR: Vector2.ZERO}, contact)
	ok = combat.monsters[target].hp == 710 and fighter.stamina == 65 and not fighter.has("counter_until") and ok
	print("SHIELD GUARD ", weapon, " ", "PASS" if ok else "FAIL",
		" partial=", partial.damage, " mastery_3=", skilled.damage, " counter_hp=", combat.monsters[target].hp)
	return ok


func read_config(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://" + name))


func check_dodge(config: Dictionary, stats: Dictionary) -> bool:
	var attack: Dictionary = config.guard_probe.attacks["40901"]
	var modifiers: Dictionary = config.guard_probe.dodge_modifiers
	var attacker := {"level": 40, "dexterity": stats.dexterity}
	var victim := {"level": 40, "dexterity": stats.dexterity}
	var base := COMBAT.player_dodge_percent(attack, attacker, victim)
	victim.dodge_amp = modifiers["3000"]
	var blur := COMBAT.player_dodge_percent(attack, attacker, victim)
	attacker.hit_amp = modifiers["40009"]
	var focused := COMBAT.player_dodge_percent(attack, attacker, victim)
	var ok := is_equal_approx(base, 17.25) and is_equal_approx(blur, 22.25) and focused == 0.0
	ok = COMBAT.player_dodge_percent(config.guard_probe.attacks["50501"], attacker, victim) == 0.0 and ok
	ok = COMBAT.player_dodge_percent(attack, attacker, victim.merged({"stunned": true})) == 0.0 and ok
	attacker.erase("hit_amp")
	ok = COMBAT.player_dodge_percent(attack, attacker, victim.merged({"allows_dex_dodge": false})) < blur and ok

	var combat := COMBAT.new()
	combat.configure(config)
	var target := combat.spawn("normal", Vector2(0, 2))
	combat.monsters[target].hp = 1000
	var bow: Dictionary = config.bow_trial
	var timing := {"source_action_id": bow.source_action_id, "hit_seconds": bow.release_seconds,
		"duration_seconds": bow.act_seconds}
	var trace := func(_actor, _target, _reach, height):
		return {"from": Vector3(0, height, 0), "to": Vector3(0, height, 2), "contact": 0}
	var resolve := func(hit: Dictionary) -> Dictionary:
		var dodged := 20.0 < COMBAT.player_dodge_percent(attack, attacker, victim)
		return {"damage": 0.0 if dodged else hit.damage, "dodged": dodged}
	for start in [0, 60]:
		if start == 60:
			attacker.hit_amp = modifiers["40009"]
		ok = combat.start_attack(ACTOR, target, Vector2.DOWN, start, 100.0, bow.skill_id, bow.weapon_id, bow, timing) and ok
		for tick in range(start, start + 60):
			combat.advance(tick, {ACTOR: Vector2.ZERO}, Callable(), trace, resolve)
		ok = combat.monsters[target].hp == (1000 if start == 0 else 900) and ok
	print("DODGE AND HIT ", "PASS" if ok else "FAIL", " base=", base, " blur=", blur, " with_hit_buff=", focused)
	return ok
