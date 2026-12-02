extends SceneTree

const REWARD := preload("res://c1_reward_probe.gd")
const COMBAT := preload("res://b2_combat_probe.gd")
const MAGIC := preload("res://b2_magic_probe.gd")
const ACTOR := "attributes"


func _initialize() -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://b2_combat_config.json"))
	var rewards := REWARD.new()
	var rewards_config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://c1_reward_config.json"))
	rewards.workshop = rewards_config.workshop
	rewards.growth_config = rewards_config.growth
	rewards.flow_kits = JSON.parse_string(FileAccess.get_file_as_string("res://flow_kits.json")).kits
	rewards.growth_state(ACTOR).level = 40
	rewards.growth_state(ACTOR).wear_progress = {rewards.growth_config.weapon_id: 40}
	var spell: Dictionary = config.magic_probe
	rewards.equipment[ACTOR] = {"1": spell.equipment["64010309"], "2": spell.equipment["64010009"],
		"3": spell.equipment["64034617"]}
	var ok := true
	for weapon in ["sta", "1hs"]:
		var staff: bool = weapon == "sta"
		var prefix := "1" if staff else "2"
		var held := rewards.equip_item(ACTOR, {"command_id": prefix + "1", "equipment_id": prefix})
		var before: Dictionary = held.stats
		var equipped := rewards.equip_item(ACTOR, {"command_id": prefix + "2", "equipment_id": "3"})
		var after: Dictionary = equipped.stats
		var without := fire(config, spell, weapon, before)
		var with_helmet := fire(config, spell, weapon, after)
		var expected_int := 110 if staff else 89
		var expected_energy := 578 if staff else 473
		var expected_damage := Vector2i(501, 511) if staff else Vector2i(385, 393)
		ok = before.intelligence == expected_int and after.intelligence == expected_int + 10 \
			and before.energy_max == expected_energy and after.energy_max == expected_energy + 82 \
			and before.magic_armor_points == 0 and after.magic_armor_points == 530 \
			and without.ok and with_helmet.ok and is_equal_approx(without.damage, expected_damage.x) \
			and is_equal_approx(with_helmet.damage, expected_damage.y) and ok
		print("MAGIC ATTRIBUTE ", weapon, " ", JSON.stringify({"intelligence": [before.intelligence, after.intelligence],
			"energy_max": [before.energy_max, after.energy_max], "damage": [without.damage, with_helmet.damage]}))
		ok = rewards.equip_item(ACTOR, {"command_id": prefix + "3", "equipment_id": "3", "unequip": true}).stats == before and ok
	ok = check_resists(config, spell, rewards) and ok
	ok = check_critical(config, spell, rewards.stats_for(ACTOR)) and ok
	print("MAGIC ATTRIBUTE PIPELINE ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func fire(config: Dictionary, spell: Dictionary, weapon: String, stats: Dictionary,
		resolve_damage: Callable = Callable()) -> Dictionary:
	var magic := MAGIC.new()
	var combat := COMBAT.new()
	combat.configure(config)
	var target := combat.spawn("normal", Vector2(0, 4))
	combat.monsters[target].hp = 1000.0
	var caster := {"weapon": "bow", "energy": stats.energy_max}
	var ok := magic.cast(combat, spell, stats, caster, ACTOR, target, 4.0, 0) == "weapon"
	caster.weapon = weapon
	ok = magic.cast(combat, spell, stats, caster, ACTOR, target, 16.0, 0) == "range" and ok
	var empty := {"weapon": weapon, "energy": 19}
	ok = magic.cast(combat, spell, stats, empty, ACTOR, target, 4.0, 0) == "energy" and empty.energy == 19 and ok
	ok = magic.cast(combat, spell, stats, caster, ACTOR, target, 4.0, 0) == "started" \
		and caster.energy == stats.energy_max - 20 and ok
	var trace := func(_actor, _target, _reach, height):
		return {"from": Vector3(0, height, 0), "to": Vector3(0, height, 4), "contact": 0}
	var damage := 0
	var hits := 0
	var hit := {}
	for tick in range(108):
		for event: Dictionary in combat.advance(tick, {ACTOR: Vector2.ZERO}, Callable(), trace, resolve_damage):
			if event.type == "hit":
				hits += 1
				ok = event.tick == 81 and event.source_action_id == "50501" and ok
				damage = event.damage
				hit = event
				ok = event.damage is int and event.hp == 1000 - damage and ok
	return {"ok": ok and hits == 1, "damage": damage, "hit": hit}


func check_resists(config: Dictionary, spell: Dictionary, rewards: RefCounted) -> bool:
	const VICTIM := "resist_target"
	rewards.growth_state(VICTIM).level = 40
	rewards.equipment[VICTIM] = {}
	var attacker: Dictionary = rewards.stats_for(ACTOR)
	attacker.level = 40
	var ok := true
	var instance := 100
	for code: String in spell.resist_items:
		instance += 1
		var item: Dictionary = spell.equipment[spell.resist_items[code]]
		rewards.equipment[VICTIM][str(instance)] = item
		var gear: Dictionary = rewards.equip_item(VICTIM, {"command_id": str(instance), "equipment_id": str(instance)})
		var victim: Dictionary = gear.stats
		victim.level = 40
		# 火系沿用原 Buff 40322 的参数，其余五系固定同难度隔离各自属性。
		var profile: Dictionary = spell.burn_resist.merged({"type": code}, true)
		var resolve := func(attack: Dictionary):
			return COMBAT.resolve_attribute_hit(attack.damage, "magic", attacker, victim, profile, false, 10.0, 100.0)
		var resisted := fire(config, spell, "1hs", attacker, resolve)
		var wrong_code := "CR" if code == "FR" else "FR"
		var miss_profile := profile.merged({"type": wrong_code}, true)
		var control := COMBAT.resolve_attribute_hit(100, "magic", attacker, victim, miss_profile, false, 10, 100)
		ok = victim.resists[code] == 50 and resisted.ok and resisted.hit.get("resisted") == "binary" \
			and is_equal_approx(float(resisted.hit.get("resist_percent", -1)), 12.84) \
			and resisted.damage == 0 and control.damage == 100 and control.resisted.is_empty() and ok
		var after: Dictionary = rewards.equip_item(VICTIM, {"command_id": str(instance + 100),
			"equipment_id": str(instance), "unequip": true}).stats
		ok = after.resists[code] == 0 and ok
	var partial := COMBAT.resolve_attribute_hit(100, "magic", attacker, {"level": 40, "resists": {"FR": 170}},
		spell.resist, false, 9.99, 100)
	var at_threshold := COMBAT.resolve_attribute_hit(100, "magic", attacker, {"level": 40, "resists": {"FR": 170}},
		spell.resist, false, 10, 100)
	ok = partial.resisted == "partial" and partial.damage == 10 and at_threshold.damage == 100 and ok
	print("ELEMENTAL RESIST SIX TYPES ", "PASS" if ok else "FAIL")
	return ok


func check_critical(config: Dictionary, spell: Dictionary, attacker: Dictionary) -> bool:
	attacker.level = 40
	var victim := {"level": 40}
	var ok := true
	for category in ["melee", "range"]:
		var combat := COMBAT.new()
		combat.configure(config)
		var target := combat.spawn("normal", Vector2(0, 2))
		combat.monsters[target].hp = 1000.0
		var ranged: bool = category == "range"
		var bow: Dictionary = config.bow_trial if ranged else {}
		var timing := {"source_action_id": bow.source_action_id, "hit_seconds": bow.release_seconds,
			"duration_seconds": bow.act_seconds} if ranged else {}
		ok = combat.start_attack(ACTOR, target, Vector2.DOWN, 0, 100.0,
			bow.get("skill_id", ""), bow.get("weapon_id", "W_0001"), bow, timing) and ok
		var resolve := func(attack: Dictionary):
			return COMBAT.resolve_attribute_hit(attack.damage, category, attacker, victim, {}, true, 100, 3)
		var trace := func(_actor, _target, _reach, height):
			return {"from": Vector3(0, height, 0), "to": Vector3(0, height, 2), "contact": 0}
		var hits: Array[Dictionary] = []
		for tick in range(60):
			for event: Dictionary in combat.advance(tick, {ACTOR: Vector2.ZERO}, Callable(), trace, resolve):
				if event.type == "hit":
					hits.append(event)
		ok = hits.size() == 1 and hits[0].critical and hits[0].hp == 850 and ok
	var magic_roll := func(attack: Dictionary):
		return COMBAT.resolve_attribute_hit(attack.damage, "magic", attacker, victim, {}, spell.critical_enabled, 100, 2)
	var normal := fire(config, spell, "1hs", attacker)
	var critical := fire(config, spell, "1hs", attacker, magic_roll)
	var magic_above_threshold := COMBAT.resolve_attribute_hit(100, "magic", attacker, victim, {}, true, 100, 3)
	var disabled := COMBAT.resolve_attribute_hit(100, "magic", attacker, victim, {}, false, 100, 0)
	ok = normal.ok and critical.ok and critical.hit.get("critical", false) \
		and normal.damage == 385 and critical.damage == 578 \
		and not magic_above_threshold.critical and not disabled.critical and ok
	print("CATEGORY CRITICAL ", "PASS" if ok else "FAIL")
	return ok
