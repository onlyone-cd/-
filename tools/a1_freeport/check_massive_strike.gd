extends SceneTree

const COMBAT := preload("res://b2_combat_probe.gd")
const STRIKE := preload("res://b2_massive_strike.gd")
const ACTOR := "test_a"


func _initialize() -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://b2_combat_config.json"))
	var strike := STRIKE.new()
	strike.profile = config.massive_strike
	var ok := true
	for weapon in ["1hs", "1hb"]:
		var weapon_ok := true
		for rank in range(1, 6):
			weapon_ok = check_rank(config, strike, weapon, rank) and weapon_ok
		weapon_ok = check_counter_bonus(config, strike, weapon) and weapon_ok
		print("MASSIVE STRIKE ", weapon, " ", "PASS" if weapon_ok else "FAIL")
		ok = weapon_ok and ok
	quit(0 if ok else 1)


func check_counter_bonus(config: Dictionary, strike: RefCounted, weapon: String) -> bool:
	var combat := COMBAT.new()
	combat.configure(config)
	var fighter := {"weapon": weapon, "has_counter_license": true}
	strike.on_absolute_guard(fighter, combat, 10)
	var expiry: int = fighter.counter_until
	var physical: float = strike.counter_damage_factor(fighter, weapon, "", expiry - 1)
	var magic: float = strike.counter_damage_factor(fighter, weapon, "S_50501", expiry - 1, true)
	var ok: bool = is_equal_approx(physical, 1.1) and is_equal_approx(magic, 1.1) \
		and strike.counter_damage_factor(fighter, weapon, "S_10601", expiry - 1) == 1.0 \
		and strike.counter_damage_factor(fighter, "bow", "", expiry - 1) == 1.0 \
		and strike.counter_damage_factor(fighter, weapon, "", expiry) == 1.0
	print("COUNTER DAMAGE ", weapon, " physical=", physical, " magic=", magic, " expiry=", expiry)
	return ok


func check_rank(config: Dictionary, strike: RefCounted, weapon: String, rank: int) -> bool:
	var combat := COMBAT.new()
	combat.configure(config)
	var target := combat.spawn("normal", Vector2(0, 1.6))
	combat.monsters[target].hp = 1000.0
	var definition: Dictionary = strike.profile.ranks[rank - 1]
	var expected_cost: int = [35, 34, 33, 32, 30][rank - 1]
	var expected_damage: int = [290, 350, 410, 480, 550][rank - 1]
	var fighter := {"weapon": weapon, "learned_rank": rank, "combat_stance": true,
		"has_counter_license": false, "stamina": expected_cost - 1, "attack": 100.0}
	strike.on_absolute_guard(fighter, combat, 0)
	var ok := verify_rejected(strike, combat, fighter, target, 0, "counter")
	fighter.has_counter_license = true
	strike.on_absolute_guard(fighter, combat, 0)
	ok = verify_rejected(strike, combat, fighter, target, 600, "counter") and ok
	strike.on_absolute_guard(fighter, combat, 600)
	fighter.weapon = "bow"
	ok = verify_rejected(strike, combat, fighter, target, 600, "weapon") and ok
	fighter.weapon = weapon
	fighter.combat_stance = false
	ok = verify_rejected(strike, combat, fighter, target, 600, "stance") and ok
	fighter.combat_stance = true
	ok = verify_rejected(strike, combat, fighter, target, 600, "stamina") and ok
	fighter.stamina += 1
	ok = verify_rejected(strike, combat, fighter, "wrong_target", 600, "attack_unavailable") and ok
	ok = strike.cast(combat, fighter, ACTOR, target, Vector2.DOWN, 600) == "started" and ok
	ok = fighter.stamina == 0 and not fighter.has("counter_until") and int(fighter.ready_at) == 1500 and ok

	var hits: Array[Dictionary] = []
	# 在原胶囊两端之间放固定靶点，按其半径检查接触。
	var capsule: Array = definition.hit_capsule_m
	var foot := Vector3(0, 0.75, 1.6)
	var from := Vector3(capsule[0], capsule[2], -capsule[1])
	var to := Vector3(capsule[3], capsule[5], -capsule[4])
	var contact := func(_actor, _target, _aim, _broken):
		return 0 if foot.distance_to(Geometry3D.get_closest_point_to_segment(foot, from, to)) <= capsule[6] else -1
	for tick in range(600, 721):
		for event: Dictionary in combat.advance(tick, {ACTOR: Vector2.ZERO}, contact):
			if event.type == "hit":
				hits.append(event)
		if tick == 719:
			ok = combat.attacks.has(ACTOR) and ok
	ok = not combat.attacks.has(ACTOR) and hits.size() == 1 and is_equal_approx(definition.recovery_start_seconds, 1.5) and ok
	if hits.size() == 1:
		var hit := hits[0]
		ok = hit.tick == 665 and hit.skill_rank == rank and hit.weapon_id == weapon \
			and is_equal_approx(hit.damage, float(expected_damage)) and hit.source_action_id == str(10600 + rank) \
			and is_equal_approx(hit.hp, 1000.0 - expected_damage) and ok
	strike.on_absolute_guard(fighter, combat, 1499)
	fighter.stamina = expected_cost
	ok = verify_rejected(strike, combat, fighter, target, 1499, "cooldown") and ok
	ok = strike.cast(combat, fighter, ACTOR, target, Vector2.DOWN, 1500) == "started" and ok
	var outside := Vector3(2.0, 0.75, 1.6)
	var missed := func(_actor, _target, _aim, _broken):
		return 0 if outside.distance_to(Geometry3D.get_closest_point_to_segment(outside, from, to)) <= capsule[6] else -1
	ok = combat.advance(1565, {ACTOR: Vector2.ZERO}, missed).is_empty() and ok
	if not ok:
		push_error("重击专项失败 %s 第%d阶 %s" % [weapon, rank, JSON.stringify(hits)])
	return ok


func verify_rejected(strike: RefCounted, combat: RefCounted, fighter: Dictionary, target: String, tick: int, expected: String) -> bool:
	var before := fighter.duplicate()
	var reason: String = strike.cast(combat, fighter, ACTOR, target, Vector2.DOWN, tick)
	return reason == expected and fighter == before and combat.attacks.is_empty()
