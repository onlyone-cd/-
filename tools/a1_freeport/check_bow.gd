extends SceneTree


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://c1_reward_config.json"))
	# 历史剑弓专项验证原预配路径，新穿戴规则由三组换装专项覆盖。
	config.growth.erase("equipment_level_by_item")
	var rewards = load("res://c1_reward_probe.gd").new()
	rewards.workshop = config.workshop
	rewards.rules = config.rules
	rewards.growth_config = config.growth
	var bow: Dictionary = config.growth.bow
	var sword: String = config.growth.weapon_id
	var actor := "test_a"
	var learn := {"command_id": "4", "skill_id": bow.skill_id, "rank": 1}
	var unlock := {"command_id": "2", "weapon_id": bow.weapon_id}
	var ok: bool = rewards.switch_weapon(actor, unlock, false).code == "weapon_not_owned"
	unlock.command_id = "3"
	ok = rewards.unlock_weapon(actor, {"command_id": "12", "weapon_id": bow.weapon_id}).get("code") == "skill_book_required" and ok
	rewards.inventories[actor] = {bow.intro_id: 1, bow.book_id: 1}
	var progress: Dictionary = rewards.growth_state(actor)
	rewards.grant_training_weapons(progress)
	ok = rewards.switch_weapon(actor, {"command_id": "5", "weapon_id": bow.weapon_id}, true).code == "weapon_switch_busy" and ok
	ok = rewards.switch_weapon(actor, {"command_id": "6", "weapon_id": bow.weapon_id}, false).weapon_id == bow.weapon_id and ok
	ok = progress.level == 0 and progress.weapons.is_empty() and progress.mastery.is_empty() and ok
	rewards.initialize_weapon("test_b", bow.weapon_id)
	var bow_start: Dictionary = rewards.growth_state("test_b")
	ok = bow_start.level == 0 and bow_start.weapon_id == bow.weapon_id \
		and bow_start.owned_weapons == {bow.weapon_id: true} and bow_start.weapons.is_empty() and ok
	for i in range(int(bow.mastery_required)):
		rewards.apply_combat_event({"type": "hit", "actor": actor, "instance": "8", "weapon_id": bow.weapon_id})
	ok = rewards.learn_skill(actor, learn).get("code") == "weapon_locked" and ok
	ok = rewards.unlock_weapon(actor, unlock).get("level") == 1 and ok
	ok = rewards.unlock_weapon(actor, unlock).get("level") == 1 and ok
	ok = rewards.unlock_weapon(actor, {"command_id": "9", "weapon_id": bow.weapon_id}).get("code") == "weapon_already_unlocked" and ok
	ok = progress.level == 1 and not rewards.inventories[actor].has(bow.intro_id) and ok
	learn.command_id = "7"
	ok = rewards.learn_skill(actor, learn).get("level") == 2 and ok
	ok = rewards.growth_state(actor).mastery.get(sword, 0) == 0 and ok

	var volumes = load("res://b2_hit_volumes.gd").new()
	root.add_child(volumes)
	var combat = load("res://b2_combat_probe.gd").new()
	combat.configure(JSON.parse_string(FileAccess.get_file_as_string("res://b2_combat_config.json")))
	var target: String = combat.spawn("normal", Vector2(0, 12))
	volumes.add_capsules({"capsules": [{"a": [0, 0.7, 12], "b": [0, 1.3, 12], "radius": 0.3, "horn": false}]}, target)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 2.0, 0.25)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0, 1, 5)
	root.add_child(wall)
	await physics_frame
	await physics_frame
	var start := Vector3(0, 1, 0)
	var blocked: Dictionary = volumes.trace(start, Vector3(0, 1, 16), target, false, 1)
	var short: Dictionary = volumes.trace(start, Vector3(0, 1, 3), target, false, 1)
	ok = blocked.contact == -1 and blocked.to.z < 6.0 and short.contact == -1 and ok
	wall.position.x = 4.0
	await physics_frame
	await physics_frame
	var trace := func(_actor, to, reach):
		return volumes.trace(start, Vector3(0, 1, reach), to, false, 1)
	ok = combat.start_attack(actor, target, Vector2.DOWN, 0, 36.0, bow.skill_id, bow.weapon_id, bow, {}, 1) and ok
	var shots := 0
	var hits := 0
	var switched := false
	for tick in range(90):
		for event: Dictionary in combat.advance(tick, {actor: Vector2.ZERO}, Callable(), trace):
			if event.type == "arrow_fired":
				shots += 1
			elif event.type == "hit":
				ok = switched and event.weapon_id == bow.weapon_id and ok
				rewards.apply_combat_event(event)
				hits += 1
		if not switched and not combat.attacks.has(actor):
			switched = rewards.switch_weapon(actor, {"command_id": "8", "weapon_id": sword}, false).get("weapon_id") == sword
	ok = ok and shots == 2 and hits == 2 and progress.mastery[bow.weapon_id] == int(bow.mastery_required) \
		and progress.skill_mastery.get(bow.skill_id) == 2
	volumes.queue_free()
	wall.queue_free()
	ok = check_equipment_presets(rewards, actor, sword, bow.weapon_id) and ok
	ok = check_flow_kits(config) and ok
	ok = check_weapon_and_common(config) and ok
	ok = await check_physical_armor_hits(config) and ok
	ok = await check_source_bow_release() and ok
	print("BOW RULES ", "PASS" if ok else "FAIL", " shots=", shots, " hits_after_switch=", hits)
	quit(0 if ok else 1)


func check_weapon_and_common(config: Dictionary) -> bool:
	var rewards = load("res://c1_reward_probe.gd").new()
	rewards.workshop = config.workshop
	rewards.growth_config = config.growth
	rewards.flow_kits = JSON.parse_string(FileAccess.get_file_as_string("res://flow_kits.json")).kits
	var actor := "skill_groups"
	var sword: Dictionary = config.growth
	var bow: Dictionary = sword.bow
	var progress: Dictionary = rewards.growth_state(actor)
	rewards.grant_flow_kits(actor)
	progress.mastery = {sword.weapon_id: sword.mastery_required, bow.weapon_id: bow.mastery_required}
	var bag := {sword.intro_id: 1, bow.intro_id: 1, sword.book_id: 1, bow.book_id: 1}
	for definition: Dictionary in sword.trial.ranks:
		if definition.weapon_id.is_empty():
			bag[definition.book_id] = 1
	rewards.inventories[actor] = bag
	var ok: bool = rewards.equipped_weapon_skill_rank(actor, sword.skill_id) == 0
	for weapon: Dictionary in [sword, bow]:
		ok = rewards.unlock_weapon(actor, {"command_id": "10" if weapon == sword else "11",
			"weapon_id": weapon.weapon_id}).has("level") and ok
		ok = rewards.learn_skill(actor, {"command_id": "12" if weapon == sword else "13",
			"skill_id": weapon.skill_id, "rank": 1}).get("rank") == 1 and ok
	var combat = load("res://b2_combat_probe.gd")
	var reduced := []
	for weapon: Dictionary in [sword, bow]:
		if weapon == bow:
			ok = rewards.switch_weapon(actor, {"command_id": "14", "weapon_id": bow.weapon_id}, false).has("weapon_id") and ok
		var other: Dictionary = bow if weapon == sword else sword
		ok = rewards.equipped_weapon_skill_rank(actor, weapon.skill_id) == 1 \
			and rewards.equipped_weapon_skill_rank(actor, other.skill_id) == 0 and ok
		if weapon == sword:
			for index in range(3):
				var id := str(20 + index)
				var rank := index + 1
				progress.common_xp = int(sword.common_xp_required)
				ok = rewards.learn_skill(actor, {"command_id": id, "skill_id": sword.trial.passive_id,
					"rank": rank}).get("rank") == rank and ok
		var reduction: float = rewards.stats_for(actor).toughness_physical_reduction
		ok = is_equal_approx(reduction, 0.03) and progress.common_xp == 0 \
			and rewards.equipped_weapon_skill_rank(actor, sword.trial.passive_id) == 0 and ok
		reduced.append(combat.physical_damage_taken(500, 40, 40, 0, reduction))
	ok = reduced[0] == reduced[1] and reduced[0] < combat.physical_damage_taken(500, 40, 40, 0, 0.0) and ok
	print("WEAPON AND COMMON SKILLS ", "PASS" if ok else "FAIL", " incoming=", reduced)
	return ok


func check_equipment_presets(rewards: RefCounted, actor: String, sword: String, bow: String) -> bool:
	var plate: Dictionary = rewards.workshop.recipe
	rewards.equipment[actor] = {
		"100": {"item_id": plate.item_id, "slot": plate.slot},
		"101": {"item_id": "test_sword_head", "slot": "head"},
		"102": {"item_id": "test_bow_head", "slot": "head"},
		"103": {"item_id": "test_sword", "slot": "rweapon", "weapon_id": sword},
	}
	var sword_slots := {plate.slot: "100", "head": "101", "rweapon": "103"}
	var bow_slots := {plate.slot: "100", "head": "102"}
	rewards.slots[actor] = sword_slots.duplicate()
	var save_sword := {"command_id": "101", "weapon_id": sword}
	var ok: bool = rewards.save_equipment_preset(actor, save_sword).get("item_count") == 3
	ok = rewards.save_equipment_preset(actor, save_sword).get("item_count") == 3 and ok
	ok = rewards.switch_weapon(actor, {"command_id": "102", "weapon_id": bow}, false).get("equipment_preset_applied") == false and ok
	ok = rewards.slots[actor] == sword_slots and ok
	ok = rewards.equip_item(actor, {"command_id": "103", "equipment_id": "102"}).get("type") == "S2C_EquipResult" and ok
	ok = rewards.equip_item(actor, {"command_id": "104", "equipment_id": "103", "unequip": true}).get("type") == "S2C_EquipResult" and ok
	ok = rewards.save_equipment_preset(actor, {"command_id": "105", "weapon_id": bow}).get("item_count") == 2 and ok
	ok = rewards.save_equipment_preset(actor, {"command_id": "106", "weapon_id": sword}).get("code") == "equipment_preset_weapon_changed" and ok
	ok = rewards.switch_weapon(actor, {"command_id": "107", "weapon_id": sword}, true).get("code") == "weapon_switch_busy" and ok
	ok = rewards.slots[actor] == bow_slots and ok
	var switch_to_sword := {"command_id": "108", "weapon_id": sword}
	ok = rewards.switch_weapon(actor, switch_to_sword, false).get("equipment_preset_applied") == true and ok
	ok = rewards.slots[actor] == sword_slots and ok
	var state: Dictionary = rewards.save_state()
	state.merge({"positions": {}, "combat_sequence": 1, "workshop_open": false, "remaining_normal_wave": 1})
	var store_script = load("res://c3_asset_store.gd")
	var store = store_script.new()
	store.path = ProjectSettings.globalize_path("user://equipment_preset_fixture_%d.json" % OS.get_process_id())
	var committed: bool = store.commit(state)
	var reopened = store_script.new()
	reopened.path = store.path
	var saved: Dictionary = reopened.load_state()
	ok = check_legacy_holdings(rewards, state, reopened) and ok
	DirAccess.remove_absolute(store.path)
	DirAccess.remove_absolute(store.path + ".backup")
	if not committed or not saved.ok:
		print("EQUIPMENT PRESETS FAIL: 存档回读")
		return false
	var restored = load("res://c1_reward_probe.gd").new()
	restored.workshop = rewards.workshop
	restored.growth_config = rewards.growth_config
	restored.restore_state(saved.state)
	ok = restored.slots[actor] == sword_slots and ok
	ok = restored.growth_state(actor).skill_mastery.get(rewards.growth_config.bow.skill_id) == 2 and ok
	ok = restored.switch_weapon(actor, {"command_id": "109", "weapon_id": bow}, false).get("equipment_preset_applied") == true and ok
	ok = restored.slots[actor] == bow_slots and ok
	ok = restored.switch_weapon(actor, switch_to_sword, false).get("equipment_preset_applied") == true and ok
	ok = restored.slots[actor] == bow_slots and restored.growth_state(actor).weapon_id == bow and ok
	restored.equipment[actor].erase("101")
	ok = restored.switch_weapon(actor, {"command_id": "110", "weapon_id": sword}, false).get("code") == "equipment_preset_unavailable" and ok
	ok = restored.slots[actor] == bow_slots and restored.growth_state(actor).weapon_id == bow and ok
	var bypass := {"command_id": "111", "weapon_id": sword, "ignore_preset": true}
	ok = restored.switch_weapon(actor, bypass, false).get("equipment_preset_applied") == false and ok
	ok = restored.slots[actor] == bow_slots and restored.growth_state(actor).weapon_id == sword and ok
	var progress: Dictionary = restored.growth_state(actor)
	ok = restored.preset_capacity(progress) == 3 and ok
	var third := {"command_id": "112", "weapon_id": sword, "preset_slot": "3"}
	ok = restored.save_equipment_preset(actor, third).get("preset_slot") == "3" and ok
	ok = restored.save_equipment_preset(actor, {"command_id": "113", "weapon_id": sword,
		"preset_slot": "4"}).get("code") == "invalid_equipment_preset_slot" and ok
	var loadouts: Dictionary = progress.equipment_loadouts
	for slot: String in ["1", "2", "3"]:
		ok = loadouts[slot].slots.get(plate.slot) == "100" and ok
	ok = restored.equipment[actor].keys().count("100") == 1 and ok
	ok = restored.equip_item(actor, {"command_id": "114", "equipment_id": "100", "unequip": true}).get("type") == "S2C_EquipResult" and ok
	var load_third := {"command_id": "115", "weapon_id": sword, "preset_slot": "3"}
	ok = restored.switch_weapon(actor, load_third, true).get("code") == "weapon_switch_busy" and ok
	load_third.command_id = "116"
	ok = restored.switch_weapon(actor, load_third, false).get("preset_slot") == "3" and ok
	ok = restored.slots[actor] == bow_slots and progress.preferred_loadouts[sword] == "3" and ok
	ok = restored.switch_weapon(actor, {"command_id": "117", "weapon_id": bow}, false).get("preset_slot") == "2" and ok
	ok = restored.switch_weapon(actor, {"command_id": "118", "weapon_id": sword}, false).get("preset_slot") == "3" and ok
	print("EQUIPMENT PRESETS ", "PASS" if ok else "FAIL")
	return ok


func check_legacy_holdings(rewards: RefCounted, state: Dictionary, store: RefCounted) -> bool:
	var sword: String = rewards.growth_config.weapon_id
	var bow: String = rewards.growth_config.bow.weapon_id
	var skill: String = rewards.growth_config.skill_id
	var legacy_state := state.duplicate(true)
	legacy_state.growth = {
		"trained": {"mastery": {sword: 15}, "learned": {skill: 1}, "level": 2, "weapon_id": bow,
			"weapons": {sword: "starter", bow: "book"}, "equipment_presets": {sword: {"head": "101"}, bow: {"head": "102"}}},
		"untrained": {"mastery": {}, "learned": {}, "level": 0, "weapon_id": bow, "weapons": {bow: "starter"}},
		"kit": {"mastery": {}, "learned": {}, "level": 0, "weapon_id": bow, "weapons": {sword: "starter"},
			"flow_kits_granted": true},
	}
	var payload := JSON.stringify(legacy_state)
	var envelope := JSON.stringify({"schema": 3, "revision": 2, "payload": payload,
		"sha256": ("3:2:" + payload).sha256_text()})
	for path: String in [store.path, store.path + ".backup"]:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(envelope)
	var old: Dictionary = store.load_state()
	if not old.ok:
		return false
	var migrated = load("res://c1_reward_probe.gd").new()
	migrated.growth_config = rewards.growth_config
	migrated.restore_state(old.state)
	var trained: Dictionary = migrated.growth_state("trained")
	var untrained: Dictionary = migrated.growth_state("untrained")
	var kit: Dictionary = migrated.growth_state("kit")
	var held := {sword: true, bow: true}
	var ok: bool = trained.owned_weapons == held and trained.weapons == {sword: "legacy", bow: "book"} \
		and trained.weapon_id == bow and trained.level == 2 and trained.learned.get(skill) == 1 \
		and trained.mastery.get(sword) == 15 and not trained.has("equipment_presets") \
		and trained.skill_mastery.is_empty() \
		and trained.equipment_loadouts["1"].slots == {"head": "101"} and trained.equipment_loadouts["2"].slots == {"head": "102"} \
		and untrained.owned_weapons == {bow: true} and untrained.weapons.is_empty() and untrained.level == 0 \
		and kit.owned_weapons == held and kit.weapons.is_empty()
	ok = store.commit(old.state) and ok
	var latest: Dictionary = store.read_copy(store.path)
	ok = latest.get("schema") == 5 and latest.get("state", {}).get("growth", {}).get("trained", {}).get("weapons") == trained.weapons and ok
	if not ok:
		print("旧档迁移结果 ", JSON.stringify([trained, untrained, kit, latest.get("schema")]))
	print("WEAPON OWNERSHIP MIGRATION ", "PASS" if ok else "FAIL")
	return ok


func check_physical_armor_hits(config: Dictionary) -> bool:
	var battle: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://b2_combat_config.json"))
	var spider: Dictionary = battle.plains_source_quest.monster
	var guardian: Dictionary = battle.armor_source_probe
	var rewards = load("res://c1_reward_probe.gd").new()
	rewards.workshop = config.workshop
	rewards.growth_config = config.growth
	rewards.flow_kits = JSON.parse_string(FileAccess.get_file_as_string("res://flow_kits.json")).kits
	rewards.grant_flow_kits("armor")
	rewards.growth_state("armor").level = 7
	rewards.grant_flow_kits("armor_40")
	rewards.growth_state("armor_40").level = 40
	var hunter := CharacterBody3D.new()
	hunter.collision_mask = 0
	var walker := CharacterBody3D.new()
	walker.position.z = 1.5
	root.add_child(hunter)
	root.add_child(walker)
	await physics_frame
	await physics_frame
	var samples: Array[Dictionary] = []
	var ok := true
	for index in range(4):
		if index > 0:
			var preset: Dictionary = rewards.growth_state("armor").equipment_loadouts[str(index)]
			var result: Dictionary = rewards.switch_weapon("armor",
				{"command_id": str(index), "weapon_id": preset.weapon_id, "preset_slot": str(index)}, false)
			ok = result.get("equipment_preset_applied", false) and ok
		var ai := preload("res://b2_monster_ai.gd").new()
		ai.home = Vector3.ZERO
		ai.windup_ticks = 1
		ai.damage = int(spider.damage)
		ai.physical_source_level = int(spider.source_level)
		var armor: int = rewards.stats_for("armor").armor_points
		var victim := {"walker": walker, "hp": 300, "armor_points": armor, "combat_level": 7}
		var players := {"armor": victim}
		var start := ai.advance(hunter, hunter, players, 0, 0.0, 0.0)
		var hit := ai.advance(hunter, hunter, players, 1, 0.0, 0.0)
		var expected := 64 if index == 0 else 13
		ok = start.get("type") == "monster_windup" and hit.get("hit", false) \
			and hit.get("damage") == expected and victim.hp == (300 - expected) and ok
		samples.append({"slot": index, "armor": armor, "damage": hit.get("damage"), "hp": victim.hp})
		if index > 0:
			var preset: Dictionary = rewards.growth_state("armor_40").equipment_loadouts[str(index)]
			var result: Dictionary = rewards.switch_weapon("armor_40",
				{"command_id": str(index), "weapon_id": preset.weapon_id, "preset_slot": str(index)}, false)
			ok = result.get("equipment_preset_applied", false) and ok
		var same_level := preload("res://b2_monster_ai.gd").new()
		same_level.home = Vector3.ZERO
		same_level.windup_ticks = 1
		same_level.damage = int(guardian.damage)
		same_level.physical_source_level = int(guardian.source_level)
		var armor_40: int = rewards.stats_for("armor_40").armor_points
		var victim_40 := {"walker": walker, "hp": 5267, "armor_points": armor_40, "combat_level": 40}
		var players_40 := {"armor_40": victim_40}
		var windup := same_level.advance(hunter, hunter, players_40, 0, 0.0, 0.0)
		var hit_40 := same_level.advance(hunter, hunter, players_40, 1, 0.0, 0.0)
		var expected_40: int = [800, 400, 400, 408][index]
		ok = windup.get("type") == "monster_windup" and hit_40.get("hit", false) \
			and hit_40.get("damage") == expected_40 and victim_40.hp == 5267 - expected_40 and ok
		samples.append({"source_id": guardian.source_id, "slot": index, "armor": armor_40,
			"damage": hit_40.get("damage"), "hp": victim_40.hp})
	var swap_ai := preload("res://b2_monster_ai.gd").new()
	swap_ai.home = Vector3.ZERO
	swap_ai.windup_ticks = 1
	swap_ai.damage = int(spider.damage)
	swap_ai.physical_source_level = int(spider.source_level)
	var swapping := {"walker": walker, "hp": 300, "armor_points": 0, "combat_level": 7}
	var swapping_players := {"armor": swapping}
	swap_ai.advance(hunter, hunter, swapping_players, 0, 0.0, 0.0)
	swapping.armor_points = 1600
	var swap_hit := swap_ai.advance(hunter, hunter, swapping_players, 1, 0.0, 0.0)
	ok = swap_hit.get("damage") == 32 and swapping.hp == 268 and ok
	samples.append({"changed_during_windup": true, "armor": 1600, "damage": swap_hit.get("damage")})
	ok = check_armor_categories(guardian, hunter, walker) and ok
	hunter.queue_free()
	walker.queue_free()
	print("PHYSICAL ARMOR HITS ", "PASS" if ok else "FAIL", " ", JSON.stringify(samples))
	return ok


func check_armor_categories(guardian: Dictionary, hunter: CharacterBody3D, walker: CharacterBody3D) -> bool:
	var expected := {"cloth": 736, "light": 712, "medium": 680, "heavy": 640}
	var samples: Array[Dictionary] = []
	var ok := true
	for head: Dictionary in guardian.heads:
		var ai := preload("res://b2_monster_ai.gd").new()
		ai.home = Vector3.ZERO
		ai.windup_ticks = 1
		ai.damage = int(guardian.damage)
		ai.physical_source_level = int(guardian.source_level)
		var victim := {"walker": walker, "hp": 2000, "combat_level": 40, "armor_points": int(head.ap)}
		var players := {"head": victim}
		var start := ai.advance(hunter, hunter, players, 0, 0.0, 0.0)
		var hit := ai.advance(hunter, hunter, players, 1, 0.0, 0.0)
		var damage: int = expected[head.armor_type]
		ok = start.get("type") == "monster_windup" and hit.get("hit", false) \
			and hit.get("damage") == damage and victim.hp == 2000 - damage and ok
		samples.append(head.merged({"physical_damage": hit.get("damage"), "hp": victim.hp}))
	print("ARMOR CATEGORY HITS ", "PASS" if ok else "FAIL", " ", JSON.stringify(samples))
	# GResistCalculator 的独立火抗对照，锁定等级、品质项为零，并套用二元抵抗。
	var fire: Dictionary = guardian.fire_resist
	var combat_script := preload("res://b2_combat_probe.gd")
	var without := combat_script.fire_resist_reference(0, int(fire.difficulty))
	var with_resist := combat_script.fire_resist_reference(int(fire.points), int(fire.difficulty))
	var fire_ok := is_equal_approx(without, 8.30) and is_equal_approx(with_resist, 12.84)
	print("FIRE RESIST REFERENCE ", "PASS" if fire_ok else "FAIL", " ", without, " -> ", with_resist)
	return ok and fire_ok


func check_source_bow_release() -> bool:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://b2_combat_config.json"))
	var source: Dictionary = config.bow_source_probe
	var combat := preload("res://b2_combat_probe.gd").new()
	# 从放箭阶段起算，瞄准和收招长度仍由原动作核证。
	config.params.atk_windup = source.launch_after_act
	combat.configure(config)
	var volumes := preload("res://b2_hit_volumes.gd").new()
	root.add_child(volumes)
	var near := combat.spawn("normal", Vector2(0, 20))
	var far := combat.spawn("normal", Vector2(0, 35))
	for entry: Array in [[near, 20], [far, 35]]:
		var distance: int = entry[1]
		volumes.add_capsules({"capsules": [{"a": [0, 0.8, distance], "b": [0, 1.2, distance],
			"radius": 0.25, "horn": false}]}, entry[0])
	await physics_frame
	await physics_frame
	var start := Vector3(0, 1, 0)
	var trace := func(_actor, target, reach): return volumes.trace(start, start + Vector3.BACK * float(reach), target, false, 1)
	var ok := combat.start_attack("hunter", near, Vector2.DOWN, 0, 1.0, "", "W_0002", source.merged({"shot_gap": 0.0}))
	var fired := 0
	var hits := 0
	var launch_tick := -1
	var hit_tick := -1
	for tick in range(45):
		for event in combat.advance(tick, {"hunter": Vector2.ZERO}, Callable(), trace):
			if event.type == "arrow_fired":
				fired += 1
				launch_tick = tick
			elif event.type == "hit":
				hits += 1
				hit_tick = int(event.tick)
	var near_trace: Dictionary = trace.call("hunter", near, source.reach)
	ok = ok and fired == 1 and hits == 1 and launch_tick == 1 and hit_tick == 25 \
		and is_equal_approx(near_trace.to.z, 19.75) and trace.call("hunter", far, source.reach).contact < 0
	volumes.queue_free()
	print("SOURCE BOW RELEASE ", "PASS" if ok else "FAIL", " source=", source.source_id,
		" launch_tick=", launch_tick, " hit_tick=", hit_tick, " fired=", fired, " hits=", hits)
	return ok


func check_flow_kits(config: Dictionary) -> bool:
	var rewards = load("res://c1_reward_probe.gd").new()
	rewards.workshop = config.workshop
	rewards.growth_config = config.growth
	rewards.flow_kits = JSON.parse_string(FileAccess.get_file_as_string("res://flow_kits.json")).kits
	var actor := "flow"
	var progress: Dictionary = rewards.growth_state(actor)
	var untrained: Dictionary = rewards.stats_for(actor)
	var ok: bool = rewards.grant_flow_kits(actor) and not rewards.grant_flow_kits(actor)
	ok = rewards.equipment[actor].size() == 12 and progress.equipment_loadouts.size() == 3 and ok
	progress.level = 40
	var base: Dictionary = rewards.stats_for(actor)
	var sword: String = config.growth.weapon_id
	var bow: String = config.growth.bow.weapon_id
	ok = rewards.switch_weapon(actor, {"command_id": "1", "weapon_id": sword, "preset_slot": "1"}, false).get("equipment_preset_applied") == true and ok
	var strength: Dictionary = rewards.stats_for(actor)
	ok = rewards.switch_weapon(actor, {"command_id": "2", "weapon_id": bow, "preset_slot": "2"}, false).get("equipment_preset_applied") == true and ok
	var agility: Dictionary = rewards.stats_for(actor)
	ok = rewards.switch_weapon(actor, {"command_id": "3", "weapon_id": sword, "preset_slot": "3"}, false).get("equipment_preset_applied") == true and ok
	var balanced: Dictionary = rewards.stats_for(actor)
	ok = base.strength == 89 and strength.strength == 177 and agility.dexterity == 177 and balanced.constitution == 129 and ok
	ok = strength.hp_max == 5267 and balanced.hp_max == 5267 and strength.armor_points == 7945 and balanced.armor_points == 7779 and ok
	# 同武器下，比较从零到 40 重、装备从空到成套、同招从一阶到四阶。
	ok = strength.attack * (3.0 * 0.15) > strength.attack - base.attack and strength.attack - base.attack > base.attack - untrained.attack and ok
	ok = agility.attack * (3.0 * 0.15) > agility.attack - base.attack and agility.attack - base.attack > base.attack - untrained.attack and ok
	ok = rewards.learn_skill(actor, {"command_id": "4", "skill_id": config.growth.bow.skill_id, "rank": 1}).get("code") == "weapon_locked" and ok
	var health := {"hp": 31}
	for repeat in range(20):
		rewards.sync_swap_health(health, 100, 57)
		ok = health.hp == 17 and ok
		rewards.sync_swap_health(health, 57, 100)
		ok = health.hp == 31 and ok
	health.hp = 0
	rewards.sync_swap_health(health, 100, 57)
	ok = health.hp == 0 and ok
	print("FLOW KITS ", "PASS" if ok else "FAIL", " ", JSON.stringify([base, strength, agility, balanced]))
	return ok
