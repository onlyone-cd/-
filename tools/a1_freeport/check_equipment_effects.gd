extends SceneTree

const REWARD := preload("res://c1_reward_probe.gd")
const COMBAT := preload("res://b2_combat_probe.gd")
const STORE := preload("res://c3_asset_store.gd")
const SERVER := preload("res://b0_socket_probe.gd")
const ACTOR := "equipment_effects"


func _initialize() -> void:
	var battle := read_config("b2_combat_config.json")
	var config := read_config("c1_reward_config.json")
	var rewards := reward_service(config)
	rewards.growth_state(ACTOR).level = 40
	rewards.growth_state(ACTOR).wear_progress = {config.growth.weapon_id: 40}
	var owned := {}
	for fixture in [["1", "1800395"], ["2", "1800399"], ["3", "100"], ["4", "101"]]:
		var item: Dictionary = battle.equipment_effect_fixtures[fixture[1]]
		var source: Dictionary = item.fields
		owned[fixture[0]] = {"item_id": item.item_id, "slot": source.slot,
			"flow_stats": [0, int(source.get("ModDEX", 0)), 0, 0, 0, 0]}
	owned["5"] = battle.magic_probe.equipment["64034617"]
	rewards.equipment[ACTOR] = owned
	var one: Dictionary = equip(rewards, "11", "1").stats
	var two: Dictionary = equip(rewards, "12", "2").stats
	var removed: Dictionary = equip(rewards, "13", "2", true).stats
	var ok: bool = one.dexterity == 94 and one.stamina_max == 100 and two.dexterity == 108 \
		and two.stamina_max == 110 and removed == one \
		and is_equal_approx(two.equipment_effect_modifiers.ModEXPRate, 0.2) \
		and is_equal_approx(two.equipment_effect_modifiers.ModDropItemRate, 0.2)
	ok = check_socket(config, rewards) and ok
	ok = check_enhancement(rewards) and ok
	ok = check_cooldown(battle, config, rewards) and ok
	ok = check_elemental_preview(rewards) and ok
	print("EQUIPMENT SET AND EFFECTS ", "PASS" if ok else "FAIL", " dex=[", one.dexterity, ",", two.dexterity,
		",", removed.dexterity, "] stamina=[", one.stamina_max, ",", two.stamina_max, ",", removed.stamina_max, "]")
	quit(0 if ok else 1)


func check_socket(config: Dictionary, rewards: REWARD) -> bool:
	var flow: Dictionary = config.growth.flow
	var first: String = flow.equipment_effects.gems["32524000"].item_id
	var second: String = flow.equipment_effects.gems["32524001"].item_id
	var agent: String = flow.equipment_upgrade.agent_item_id
	var bag := {first: 2, second: 1}
	rewards.inventories[ACTOR] = bag
	var request := socket_request("21", "3", first)
	var ok: bool = rewards.socket_equipment_gem(ACTOR, request).get("code") == "gem_material_required" \
		and bag.get(first) == 2 and not rewards.equipment[ACTOR]["3"].has("source_gem_id")
	bag[agent] = 2
	ok = rewards.socket_equipment_gem("other_actor", request).get("code") == "equipment_unavailable" and ok
	ok = rewards.socket_equipment_gem(ACTOR, socket_request("22", "5", first)).get("code") == "gem_socket_unsupported" and ok
	ok = bag.get(first) == 2 and bag.get(agent) == 2 and ok
	request.command_id = "23"
	var result := rewards.socket_equipment_gem(ACTOR, request)
	ok = result.get("type") == "S2C_GemSocketResult" and bag.get(first) == 1 and bag.get(agent) == 1 and ok
	ok = rewards.socket_equipment_gem(ACTOR, request) == result and bag.get(first) == 1 and bag.get(agent) == 1 and ok
	ok = rewards.socket_equipment_gem(ACTOR, socket_request("23", "4", first)).get("code") == "command_conflict" and ok
	ok = rewards.socket_equipment_gem(ACTOR, socket_request("24", "3", second)).get("code") == "gem_socket_occupied" and ok
	ok = rewards.socket_equipment_gem(ACTOR, socket_request("25", "4", second)).get("type") == "S2C_GemSocketResult" \
		and not bag.has(second) and not bag.has(agent) and ok
	print("EQUIPMENT GEM SOCKET ", "PASS" if ok else "FAIL")
	return ok


func check_enhancement(rewards: REWARD) -> bool:
	var profile: Dictionary = rewards.growth_config.flow.equipment_upgrade.grades
	var item_id: String = profile.keys()[0]
	var item := {"item_id": item_id, "slot": "hands", "source_enchant_grade": 0}
	rewards.equipment[ACTOR]["6"] = item
	var bare := rewards.stats_for(ACTOR, 20000)
	var expected_ap := [780, 792, 801, 811, 821, 830, 840, 849, 1475, 1562, 1649, 1735, 1822, 1909, 1995, 2082]
	var expected_magic_ap := [260, 265, 268, 272, 275, 278, 281, 284, 493, 522, 551, 580, 609, 638, 666, 695]
	var expected_health := [297, 298, 300, 301, 303, 304, 306, 307, 403, 416, 429, 442, 455, 469, 482, 495]
	var expected_energy := [5, 5, 5, 5, 5, 5, 5, 5, 7, 7, 7, 7, 8, 8, 8, 8]
	var expected_constitution := [9, 9, 9, 9, 9, 9, 9, 9, 12, 13, 13, 13, 14, 14, 15, 15]
	var expected_strength := [4, 4, 4, 4, 4, 4, 4, 4, 5, 6, 6, 6, 6, 6, 6, 7]
	var actual_ap: Array[int] = []
	var actual_magic_ap: Array[int] = []
	var ok := true
	for grade in range(expected_ap.size()):
		item.source_enchant_grade = grade
		var equipped: Dictionary = equip(rewards, str(31 + 2 * grade), "6").stats
		actual_ap.append(int(equipped.armor_points - bare.armor_points))
		actual_magic_ap.append(int(equipped.magic_armor_points - bare.magic_armor_points))
		ok = equipped.hp_max - bare.hp_max == expected_health[grade] + 10 * expected_constitution[grade] \
			and equipped.energy_max - bare.energy_max == expected_energy[grade] \
			and equipped.constitution - bare.constitution == expected_constitution[grade] \
			and equipped.strength - bare.strength == expected_strength[grade] and ok
		var removed: Dictionary = equip(rewards, str(32 + 2 * grade), "6", true).stats
		ok = removed == bare and ok
	ok = actual_ap == expected_ap and actual_magic_ap == expected_magic_ap and ok
	print("EQUIPMENT ENHANCEMENT SOURCE STATS ", "PASS" if ok else "FAIL", " armor=", actual_ap, " magic=", actual_magic_ap)
	return ok


func check_elemental_preview(rewards: REWARD) -> bool:
	var tiers := ["Very Common", "Common", "Rare", "Treasure", "Legendary", "Epic"]
	var stones := {"51500": "fire", "51501": "cold", "51502": "poison", "51503": "lightning",
		"51504": "holy", "51505": "unholy"}
	var before := rewards.save_state().duplicate(true)
	var count := 0
	var ok := true
	for tier: String in tiers:
		for stone: String in stones:
			var element: String = stones[stone]
			for current in range(10):
				var previous := "" if current == 0 else element
				var preview := rewards.preview_elemental_enchant(tier, previous, current, stone)
				ok = preview.get("element") == element and int(preview.get("grade", 0)) == current + 1 and ok
				count += 1
			ok = rewards.preview_elemental_enchant(tier, element, 10, stone).is_empty() and ok
	var changed := rewards.preview_elemental_enchant("Treasure", "fire", 10, "51501")
	var last := rewards.preview_elemental_enchant("Treasure", "fire", 9, "51500")
	ok = changed.get("grade") == 1 and changed.get("element") == "cold" \
		and matches_preview_fields(changed, {"price": 20000, "base_damage": 90, "element_damage": 10,
			"base_AP": 100, "element_AP": 10}) \
		and matches_preview_fields(last, {"price": 38000, "base_damage": 0, "element_damage": 105,
			"base_AP": 100, "element_AP": 110}) and ok
	ok = rewards.preview_elemental_enchant("Treasure", "invalid", 5, "51500").is_empty() \
		and rewards.preview_elemental_enchant("Treasure", "", 0, "32524000").is_empty() \
		and rewards.preview_elemental_enchant("invalid", "", 0, "51500").is_empty() \
		and rewards.save_state() == before and ok
	print("EQUIPMENT ELEMENTAL PREVIEW ", "PASS" if ok else "FAIL", " combinations=", count)
	return ok


func matches_preview_fields(preview: Dictionary, expected: Dictionary) -> bool:
	var actual: Dictionary = preview.get("source_fields", {})
	for field: String in expected:
		if actual.get(field) != expected[field]:
			return false
	return true


func socket_request(id: String, item: String, gem: String) -> Dictionary:
	return {"command_id": id, "equipment_id": item, "gem_item_id": gem}


func check_cooldown(battle: Dictionary, config: Dictionary, rewards: REWARD) -> bool:
	var armor_only: Dictionary = equip(rewards, "14", "5").stats
	var base: Dictionary = equip(rewards, "15", "3").stats
	var started := 10000
	var effect := "1203900"
	var ok: bool = base.strength == armor_only.strength + 5
	var server := SERVER.new()
	server.reward_service = rewards
	var weapon: String = rewards.growth_state(ACTOR).weapon_id
	var session := {"id": ACTOR, "hp": base.hp_max, "hp_max": base.hp_max, "armor_points": base.armor_points}
	server.peers = {1: session}
	for rejected in [
		{"type": "miss", "actor": ACTOR, "weapon_id": weapon, "damage": 50},
		{"type": "hit", "actor": ACTOR, "weapon_id": weapon, "damage": 0},
		{"type": "hit", "actor": ACTOR, "weapon_id": config.growth.bow.weapon_id, "damage": 50},
		{"type": "hit", "actor": ACTOR, "weapon_id": weapon, "damage": 50, "shot_tick": 1},
	]:
		server.apply_hit_equipment_effect(rejected, started, 0)
		ok = not rejected.has("equipment_effect_id") and ok
	var boundary := {"type": "hit", "actor": ACTOR, "weapon_id": weapon, "damage": 50}
	server.apply_hit_equipment_effect(boundary, started, 4.0)
	ok = not boundary.has("equipment_effect_id") and not rewards.growth_state(ACTOR).get("equipment_effects", {}).has(effect) and ok
	var combat := COMBAT.new()
	combat.configure(battle)
	var target := combat.spawn("normal", Vector2(0, 2))
	ok = combat.start_attack(ACTOR, target, Vector2.DOWN, 0, 50.0, "", weapon) and ok
	var contact := func(_actor, _target, _aim, _broken): return 0
	var proc := ""
	for tick in range(60):
		for event: Dictionary in combat.advance(tick, {ACTOR: Vector2.ZERO}, contact):
			if event.type == "hit":
				server.apply_hit_equipment_effect(event, started, 3.99)
				proc = event.get("equipment_effect_id", "")
	ok = proc == effect and ok
	var active := rewards.stats_for(ACTOR, started)
	ok = active.armor_points == int(base.armor_points * 1.3) \
		and active.magic_armor_points == int(base.magic_armor_points * 1.3) \
		and session.armor_points == active.armor_points and session.equipment_effect_expiry == 20000 and ok
	var damage_before := COMBAT.physical_damage_taken(500, 40, 40, base.armor_points)
	var damage_active := COMBAT.physical_damage_taken(500, 40, 40, active.armor_points)
	ok = damage_before == 415 and damage_active == 395 and ok
	equip(rewards, "16", "3", true)
	var unequipped := rewards.stats_for(ACTOR, started + 500)
	ok = unequipped.strength == armor_only.strength and unequipped.armor_points == active.armor_points \
		and rewards.try_equipment_effect(ACTOR, "melee_hit", started + 500, 0) == "" and ok
	equip(rewards, "17", "4")
	var changed := rewards.stats_for(ACTOR, started + 1000)
	ok = changed.strength == armor_only.strength + 10 and changed.armor_points == active.armor_points \
		and rewards.try_equipment_effect(ACTOR, "melee_hit", started + 1000, 0) == "" and ok
	server.refresh_expired_equipment_effects(session, 19999)
	ok = session.armor_points == active.armor_points and ok
	server.refresh_expired_equipment_effects(session, 20000)
	ok = session.armor_points == base.armor_points and session.equipment_effect_expiry == 0 and ok
	server.free()
	var state := rewards.save_state()
	state.merge({"positions": {}, "combat_sequence": 1, "workshop_open": false, "remaining_normal_wave": 1})
	var store := STORE.new()
	store.path = ProjectSettings.globalize_path("user://equipment_effects_%d.json" % OS.get_process_id())
	ok = store.commit(state) and ok
	var reopened := STORE.new()
	reopened.path = store.path
	var saved := reopened.load_state()
	DirAccess.remove_absolute(store.path)
	DirAccess.remove_absolute(store.path + ".backup")
	if not saved.ok:
		return false
	var restored := reward_service(config)
	restored.restore_state(saved.state)
	var timer: Dictionary = restored.growth_state(ACTOR).equipment_effects[effect]
	var original_socket := socket_request("25", "4", "I_32524001")
	var replay := restored.socket_equipment_gem(ACTOR, original_socket)
	for instance in ["3", "4"]:
		for field in ["source_gem_id", "source_weapon_form", "source_sockets"]:
			ok = restored.equipment[ACTOR][instance].get(field) == rewards.equipment[ACTOR][instance][field] and ok
	var bag: Dictionary = restored.inventories[ACTOR]
	ok = replay.get("type") == "S2C_GemSocketResult" and replay.get("gem_item_id") == "I_32524001" \
		and int(bag.get("I_32524000", 0)) == 1 and not bag.has("I_32524001") and not bag.has("I_39999004") and ok
	var saved_gloves: Dictionary = restored.equipment[ACTOR]["6"]
	var saved_grade := restored.equipment_grade_fields(saved_gloves)
	ok = int(saved_gloves.source_enchant_grade) == 15 and int(saved_grade.AP) == 2082 \
		and int(saved_grade.max_durability) == 93 and ok
	ok = timer.ready_at_ms == 12000 and timer.active_until_ms == 20000 \
		and restored.try_equipment_effect(ACTOR, "melee_hit", 11999, 0) == "" \
		and restored.try_equipment_effect(ACTOR, "melee_hit", 19999, 0) == "" and ok
	ok = restored.stats_for(ACTOR, 20000).armor_points == base.armor_points \
		and restored.try_equipment_effect(ACTOR, "melee_hit", 20000, 4.1) == effect and ok
	print("SHARED EQUIPMENT COOLDOWN ", "PASS" if ok else "FAIL",
		" armor=", base.armor_points, "->", active.armor_points, " magic_armor=", base.magic_armor_points, "->", active.magic_armor_points,
		" incoming=", damage_before, "->", damage_active)
	return ok


func equip(rewards: REWARD, id: String, item: String, unequip := false) -> Dictionary:
	return rewards.equip_item(ACTOR, {"command_id": id, "equipment_id": item, "unequip": unequip})


func reward_service(config: Dictionary) -> REWARD:
	var rewards := REWARD.new()
	rewards.workshop = config.workshop
	rewards.growth_config = config.growth
	rewards.flow_kits = read_config("flow_kits.json").kits
	return rewards


func read_config(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://" + name))
