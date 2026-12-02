extends SceneTree

const COMBAT := preload("res://b2_combat_probe.gd")
const ACTOR := "combo_probe"


func _initialize() -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://b2_combat_config.json"))
	var ok := check_catalog(config)
	ok = check_shared_cooldown(config) and ok
	ok = check_weapon_basics(config) and ok
	for form in ["1hs", "1hb"]:
		ok = check_defender(config, form) and ok
		ok = check_defender_followup(config, form) and ok
		ok = check_melee_ranks(config, form, 25) and ok
	for form in ["2hd", "2hb"]:
		ok = check_melee_ranks(config, form, 29) and ok
	quit(0 if ok else 1)


func check_weapon_basics(config: Dictionary) -> bool:
	var c1: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://c1_reward_config.json"))
	var weapons: Dictionary = c1.growth.extra_weapons
	var actions := {
		"W_0003": "102001", "W_0004": "103001", "W_0005": "104001",
		"W_0006": "105001", "W_0007": "107001", "W_0008": "109001",
	}
	var ok := weapons.size() == actions.size()
	for weapon: String in actions:
		var timing: Dictionary = weapons[weapon]
		var combat := COMBAT.new()
		combat.configure(config)
		var target := combat.spawn("normal", Vector2.DOWN)
		combat.monsters[target].hp = 10000
		var hits: Array[int] = []
		var weapon_ok := combat.start_attack(ACTOR, target, Vector2.DOWN, 0, 100.75, "", weapon, {}, timing)
		var contact := func(_actor, _target, _aim, _broken): return 0
		for tick in range(1, combat.ticks(timing.duration_seconds) + 1):
			for event: Dictionary in combat.advance(tick, {ACTOR: Vector2.ZERO}, contact):
				hits.append(tick)
				weapon_ok = (event.source_action_id == actions[weapon] and event.damage is int
					and event.damage == 100 and event.hp is int and event.hp == 10000 - hits.size() * 100 and weapon_ok)
		var expected := [25, 50] if weapon == "W_0004" else [combat.ticks(timing.hit_seconds)]
		weapon_ok = hits == expected and weapon_ok
		print("SOURCE WEAPON BASIC ", weapon, " ", "PASS" if weapon_ok else "FAIL", " hits=", hits)
		ok = weapon_ok and ok
	return check_thrust_second_contact(config, weapons.W_0004) and ok


func check_thrust_second_contact(config: Dictionary, timing: Dictionary) -> bool:
	var combat := COMBAT.new()
	combat.configure(config)
	var target := combat.spawn("normal", Vector2.DOWN)
	combat.monsters[target].hp = 10000
	var contacts: Array[Array] = []
	var contact := func(_actor, _target, _aim, _broken):
		contacts.append(combat.attacks[ACTOR].hit_capsule)
		return -1 if contacts.size() == 1 else 0
	var started := combat.start_attack(ACTOR, target, Vector2.DOWN, 0, 100.0, "", "W_0004", {}, timing)
	var first := combat.advance(25, {ACTOR: Vector2.ZERO}, contact)
	var second := combat.advance(50, {ACTOR: Vector2.ZERO}, contact)
	var ok := started and first.is_empty() and second.size() == 1 and contacts == [
		timing.basic_impacts[0].capsule, timing.basic_impacts[1].capsule,
	]
	print("SOURCE THRUST SECOND CONTACT ", "PASS" if ok else "FAIL")
	return ok


func check_melee_ranks(config: Dictionary, weapon: String, expected_count: int) -> bool:
	var count := 0
	var ok := true
	for skill: String in config.defender_combo_ranks:
		for rank: String in config.defender_combo_ranks[skill]:
			var timing: Dictionary = config.defender_combo_ranks[skill][rank].duplicate()
			if not timing.duration_by_weapon.has(weapon):
				continue
			var combat := COMBAT.new()
			combat.configure(config)
			var target := combat.spawn("normal", Vector2.DOWN)
			combat.monsters[target].hp = 10000
			var line := skill.trim_prefix("S_")
			timing.duration_seconds = timing.duration_by_weapon[weapon]
			var tick := 0
			var starter: String = {"11001": "10801", "22300": "21901", "21201": "20701"}.get(line, "")
			if not starter.is_empty():
				var previous: Dictionary = config.defender_combo_ranks["S_" + starter]["1"].duplicate()
				previous.duration_seconds = previous.duration_by_weapon[weapon]
				ok = combat.start_source_skill(ACTOR, target, Vector2.DOWN, 0, starter, 1, weapon, 100, previous) and ok
				tick = combat.ticks(previous.duration_seconds)
				combat.advance(tick, {ACTOR: Vector2.ZERO})
			ok = combat.start_source_skill(ACTOR, target, Vector2.DOWN, tick, line, int(rank), weapon,
				100 * timing.apply_ratio, timing, skill) and ok
			var contact := func(_actor, _target, _aim, _broken): return 0
			var impacts: Array = timing.get("basic_impacts", [{"seconds": timing.hit_seconds}])
			for impact: Dictionary in impacts:
				var events := combat.advance(tick + combat.ticks(impact.seconds), {ACTOR: Vector2.ZERO}, contact)
				ok = events.size() == 1 and events[0].skill_id == skill and int(events[0].skill_rank) == int(rank) \
					and events[0].damage == COMBAT.finalize_damage(100 * timing.apply_ratio) and ok
			count += 1
	print("SOURCE MELEE RANKS ", weapon, " ", "PASS" if count == expected_count and ok else "FAIL", " count=", count)
	return count == expected_count and ok


func check_catalog(config: Dictionary) -> bool:
	var combat := COMBAT.new()
	combat.configure(config)
	var edges := {}
	var checked := {}
	var conflicts := {}
	var ok := true
	for ranks: Dictionary in combat.source_skill_rules.values():
		for variants: Array in ranks.values():
			for first: Dictionary in variants:
				if first.next_line.is_empty():
					continue
				var edge := [first.line, first.next_line, first.combo_start_seconds]
				edges[edge] = true
				var next_ranks: Dictionary = combat.source_skill_rules.get(first.next_line, {})
				for weapon: String in first.weapon_forms:
					var accepted := false
					var permitted := false
					for next_variants: Array in next_ranks.values():
						for next: Dictionary in next_variants:
							if weapon not in next.weapon_forms:
								continue
							var window := combat.ticks(float(first.combo_start_seconds))
							var active := {"act_tick": 100, "ends": 100 + window + 2, "source_skill_rule": first}
							ok = not combat.source_skill_block_reason(ACTOR, next, 99 + window, active).is_empty() and ok
							var reason := combat.source_skill_block_reason(ACTOR, next, 100 + window, active)
							var matches: bool = next.previous_lines.is_empty() or first.line in next.previous_lines
							ok = (reason.is_empty() == matches) and ok
							accepted = accepted or reason.is_empty()
							permitted = permitted or matches
					var key := [edge, weapon]
					if accepted:
						checked[key] = true
					elif not permitted:
						conflicts[key] = true
	ok = edges.size() == 27 and checked.size() + conflicts.size() == 45 and ok
	print("SOURCE COMBO CATALOG ", "PASS" if ok else "FAIL", " edges=", edges.size(),
		" eligible_weapon_edges=", checked.size(), " contradictory_weapon_edges=", conflicts.keys())
	return ok


func check_shared_cooldown(config: Dictionary) -> bool:
	var combat := COMBAT.new()
	combat.configure(config)
	var first := combat.source_skill_rule("11101", 1, "1hs")
	var same_line := combat.source_skill_rule("11101", 2, "1hs")
	var same_group := combat.source_skill_rule("11201", 1, "1hs")
	var other := combat.source_skill_rule("10801", 1, "1hs")
	if first.is_empty() or same_line.is_empty() or same_group.is_empty() or other.is_empty():
		return false
	var begin := 100
	var ends := begin + combat.ticks(float(first.cooldown_seconds))
	combat.mark_source_skill_act(ACTOR, first, begin)
	var ok := combat.source_skill_block_reason(ACTOR, same_line, ends - 1, {}) == "cooldown" \
		and combat.source_skill_block_reason(ACTOR, same_group, ends - 1, {}) == "cooldown" \
		and combat.source_skill_block_reason("another", same_group, ends - 1, {}).is_empty() \
		and combat.source_skill_block_reason(ACTOR, other, ends - 1, {}).is_empty() \
		and combat.source_skill_block_reason(ACTOR, same_group, ends, {}).is_empty()
	print("SOURCE SHARED COOLDOWN ", "PASS" if ok else "FAIL", " group=", first.cooldown_group)
	return ok


func check_defender(config: Dictionary, weapon: String) -> bool:
	var combat := COMBAT.new()
	combat.configure(config)
	var target := combat.spawn("elite", Vector2.DOWN * 2)
	var positions := {ACTOR: Vector2.ZERO}
	var hit_ids: Array[String] = []
	var hit_contact := func(_actor, _target, _aim, _broken): return 0
	var cast := func(line: String, tick: int, form: String):
		var timing: Dictionary = config.defender_combo_fixture[line].duplicate()
		timing.duration_seconds = timing.duration_by_weapon.get(form, 0.0)
		return combat.start_source_skill(ACTOR, target, Vector2.DOWN, tick, line, 1, form,
			10.0 * float(timing.apply_ratio), timing)
	var ok := not bool(cast.call("11001", 0, weapon)) and not bool(cast.call("11601", 0, "bow"))
	ok = bool(cast.call("11601", 0, weapon)) and ok
	for tick in range(180):
		match tick:
			53:
				ok = not bool(cast.call("10801", tick, weapon)) and ok
			54:
				ok = not bool(cast.call("10901", tick, weapon)) and bool(cast.call("10801", tick, weapon)) and ok
			95:
				ok = not bool(cast.call("11001", tick, weapon)) and ok
			96:
				ok = bool(cast.call("11001", tick, weapon)) and ok
		for event: Dictionary in combat.advance(tick, positions, hit_contact):
			if event.type == "hit":
				hit_ids.append(event.source_action_id)
	ok = hit_ids == ["11601", "10801", "11001"] and ok
	print("SOURCE DEFENDER COMBO ", "PASS" if ok else "FAIL", " weapon=", weapon, " hits=", hit_ids)
	return ok


func check_defender_followup(config: Dictionary, weapon: String) -> bool:
	var combat := COMBAT.new()
	combat.configure(config)
	var target := combat.spawn("elite", Vector2.DOWN * 2)
	var positions := {ACTOR: Vector2.ZERO}
	var hit_contact := func(_actor, _target, _aim, _broken): return 0
	var hit_ids: Array[String] = []
	var first: Dictionary = config.defender_combo_fixture["10901"].duplicate()
	var next: Dictionary = config.defender_combo_fixture["12100"].duplicate()
	first.duration_seconds = first.duration_by_weapon[weapon]
	next.duration_seconds = next.duration_by_weapon[weapon]
	var first_damage := 10.0 * float(first.apply_ratio)
	var next_damage := 10.0 * float(next.apply_ratio)
	var ok := combat.start_source_skill(ACTOR, target, Vector2.DOWN, 0, "10901", 1, weapon, first_damage, first)
	for tick in range(90):
		if tick == 26:
			ok = not combat.start_source_skill(ACTOR, target, Vector2.DOWN, tick, "12100", 1, weapon, next_damage, next) and ok
		if tick == 27:
			ok = combat.start_source_skill(ACTOR, target, Vector2.DOWN, tick, "12100", 1, weapon, next_damage, next) and ok
		for event: Dictionary in combat.advance(tick, positions, hit_contact):
			if event.type == "hit":
				hit_ids.append(event.source_action_id)
	ok = hit_ids == ["10901", "12100"] and ok
	print("SOURCE DEFENDER FOLLOWUP ", "PASS" if ok else "FAIL", " weapon=", weapon, " hits=", hit_ids)
	return ok
