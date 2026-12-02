extends SceneTree

const COMBAT = preload("res://b2_combat_probe.gd")
const REWARD = preload("res://c1_reward_probe.gd")
const SERVER = preload("res://b0_socket_probe.gd")
const MONSTER = preload("res://b2_monster_ai.gd")
const SECONDS := 20


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var battle: Dictionary = read_config("b2_combat_config.json")
	var config: Dictionary = read_config("c1_reward_config.json")
	var baseline := compare("current", battle, config, false)
	var candidate := compare("candidate", battle, config, true)
	var level_40_ok := compare_level_40(battle, config.growth)
	var swap_ok := compare_weapon_swap(battle, config)
	var weights_ok := await compare_growth_weights(battle, config)
	var ok: bool = baseline.ten_bow == 80 and baseline.eleven_bow == 88 \
		and candidate.ten_bow == 50 and candidate.eleven_bow == 53 \
		and candidate.pirate.total > candidate.training.total \
		and candidate.bow_rank_4.total > candidate.bow_rank_1.total \
		and candidate.bow_rank_4.hits == candidate.bow_rank_1.hits and level_40_ok and weights_ok and swap_ok
	print("DAMAGE BALANCE ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func read_config(file: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://" + file))


func compare_weapon_swap(battle: Dictionary, config: Dictionary) -> bool:
	var profile := SERVER.read_sword_profile(battle.sword_attacks, read_config("rig_probe.json").clips, COMBAT.new(), true)
	if profile.has("error"):
		return false
	var rewards := REWARD.new()
	rewards.workshop = config.workshop
	rewards.growth_config = config.growth
	rewards.flow_kits = read_config("flow_kits.json").kits
	var sword: Dictionary = config.growth
	var bow: Dictionary = sword.bow
	var ok := rewards.flow_kits.size() == 3
	for index in rewards.flow_kits.size():
		var actor := "swap_%d" % index
		var kit: Dictionary = rewards.flow_kits[index]
		ok = rewards.initialize_weapon(actor, sword.weapon_id) and rewards.grant_flow_kits(actor) and ok
		var progress := rewards.growth_state(actor)
		progress.level = 40
		progress.weapons[sword.weapon_id] = "book"
		progress.learned = {sword.skill_id: 4, sword.trial.passive_id: 3}
		# 其余已学阶只用于模拟用户指定的 30 剑系＋10 通用进度。
		progress.wear_progress = {sword.weapon_id: 30, "": 10}
		var preset := {}
		for instance: String in rewards.equipment[actor]:
			var item: Dictionary = rewards.equipment[actor][instance]
			if item.item_id.trim_prefix("I_") in kit.items.map(func(row): return row[0]):
				preset[item.slot] = instance
		var command_id := 1
		for instance: String in preset.values():
			var equipped := rewards.equip_item(actor, {"command_id": str(command_id), "equipment_id": instance})
			ok = equipped.get("type") == "S2C_EquipResult" and ok
			command_id += 1
		var before := rewards.stats_for(actor)
		var rank := rewards.equipped_weapon_skill_rank(actor, sword.skill_id)
		var sword_hits := measure_unified(battle, sword, profile, before.attack, rank, false, rewards.skill_rank_step(sword.weapon_id))
		var sword_basic := measure_unified(battle, sword, profile, before.attack, 0, false, rewards.skill_rank_step(sword.weapon_id))
		var blocked := rewards.switch_weapon(actor, {"command_id": "20", "weapon_id": bow.weapon_id, "ignore_preset": true}, false)
		var over_level := rewards.save_equipment_preset(actor, {"command_id": "21", "weapon_id": bow.weapon_id, "preset_slot": "2", "slots": preset})
		ok = blocked.get("code") == "equipment_preset_required" and over_level.get("code") == "equipment_preset_unavailable" \
			and rewards.slots[actor] == preset and progress.weapon_id == sword.weapon_id and ok
		var bow_preset := {}
		for row: Array in sword.wear_test_armor:
			rewards.equipment_sequence += 1
			var instance := str(rewards.equipment_sequence)
			rewards.equipment[actor][instance] = {"item_id": "I_%08d" % int(row[0]), "slot": row[1], "flow_stats": row.slice(2)}
			bow_preset[row[1]] = instance
		for setup in [[sword.weapon_id, "1", preset], [bow.weapon_id, "2", bow_preset]]:
			var saved := rewards.save_equipment_preset(actor, {"command_id": str(22 + int(setup[1])), "weapon_id": setup[0],
				"preset_slot": setup[1], "slots": setup[2]})
			ok = saved.get("item_count") == 4 and ok
		var switch := rewards.switch_weapon(actor, {"command_id": "25", "weapon_id": bow.weapon_id}, false)
		var after := rewards.stats_for(actor)
		var bow_rank := rewards.equipped_weapon_skill_rank(actor, bow.skill_id)
		var bow_hits := measure_unified(battle, bow, profile, after.attack, bow_rank, true, rewards.skill_rank_step(bow.weapon_id))
		var incoming_before := COMBAT.physical_damage_taken(800, 40, 40, before.armor_points, before.toughness_physical_reduction)
		var incoming_after := COMBAT.physical_damage_taken(800, 40, 40, after.armor_points, after.toughness_physical_reduction)
		var levels := rewards.weapon_wear_levels(actor)
		var safe_bow_slots: bool = rewards.slots[actor] == bow_preset
		var manual := rewards.equip_item(actor, {"command_id": "26", "equipment_id": preset.head})
		var saved_state: Dictionary = JSON.parse_string(JSON.stringify(rewards.save_state()))
		var restored := REWARD.new()
		restored.workshop = config.workshop
		restored.growth_config = config.growth
		restored.flow_kits = rewards.flow_kits
		restored.restore_state(saved_state)
		var recovered_levels := restored.weapon_wear_levels(actor)
		var returned := rewards.switch_weapon(actor, {"command_id": "27", "weapon_id": sword.weapon_id}, false)
		ok = switch.get("type") == "S2C_SwitchWeaponResult" and switch.get("equipment_preset_applied", false) \
			and safe_bow_slots and progress.level == 40 and progress.learned[sword.skill_id] == 4 \
			and rank == 4 and bow_rank == 0 and sword_hits.skill_hits > 0 and bow_hits.skill_hits == 0 \
			and levels.get(sword.weapon_id) == 40 and levels.get(bow.weapon_id) == 10 \
			and restored.slots[actor] == bow_preset and recovered_levels == levels \
			and after.strength == 89 and after.dexterity == 89 and after.hp_max == 1080 \
			and manual.get("code") == "equipment_wear_level_required" and returned.get("type") == "S2C_SwitchWeaponResult" \
			and rewards.stats_for(actor) == before and before.toughness_physical_reduction == after.toughness_physical_reduction and ok
		print("WEAPON SWAP 40 ", JSON.stringify({"kit": kit.name, "seconds": SECONDS, "sword_rank": rank, "bow_rank": bow_rank,
			"str": before.strength, "dex": before.dexterity, "int": before.intelligence, "con": before.constitution,
			"sword_attack": before.attack, "bow_attack": after.attack, "sword": sword_hits, "bow": bow_hits,
			"sword_basic_total": sword_basic.total, "hp": [before.hp_max, after.hp_max],
			"armor": [before.armor_points, after.armor_points], "incoming": [incoming_before, incoming_after],
			"wear_levels": levels, "body_level": progress.level}))
	print("WEAPON SWAP THREE LOADOUTS ", "PASS" if ok else "FAIL")
	return ok


func compare_growth_weights(battle: Dictionary, config: Dictionary) -> bool:
	var profile := SERVER.read_sword_profile(battle.sword_attacks, read_config("rig_probe.json").clips, COMBAT.new(), true)
	if profile.has("error"):
		return false
	var rewards := REWARD.new()
	rewards.workshop = config.workshop
	rewards.growth_config = config.growth.duplicate()
	# 此对照沿用旧的无门槛试装，隔离原成长权重。
	rewards.growth_config.erase("equipment_level_by_item")
	rewards.flow_kits = read_config("flow_kits.json").kits
	var hunter := CharacterBody3D.new()
	hunter.collision_mask = 0
	var walker := CharacterBody3D.new()
	walker.position.z = 1.5
	root.add_child(hunter)
	root.add_child(walker)
	await physics_frame
	await physics_frame
	var ok := true
	for use_bow: bool in [false, true]:
		var actor := "bow" if use_bow else "sword"
		var skill: Dictionary = config.growth.bow if use_bow else config.growth
		var rank_step := rewards.skill_rank_step(skill.weapon_id)
		var progress := rewards.growth_state(actor)
		progress.weapon_id = skill.weapon_id
		ok = rewards.grant_flow_kits(actor) and ok
		var rows := {}
		var previous_hp := 300
		for level in range(80):
			progress.level = level + 1
			var hp: int = rewards.stats_for(actor).hp_max
			var expected_hp_gain := 38 if level > 0 and level % 10 == 0 else 18
			ok = hp - previous_hp == expected_hp_gain and ok
			previous_hp = hp
		for level: int in [0, 1, 10, 11, 39, 40]:
			progress.level = level
			rows["level_%d" % level] = weight_sample(battle.armor_source_probe, hunter, walker,
				level, rewards.stats_for(actor))
		var slot := "2" if use_bow else "1"
		var equipped := rewards.switch_weapon(actor, {"command_id": slot, "weapon_id": skill.weapon_id,
			"preset_slot": slot}, false)
		ok = equipped.get("equipment_preset_applied", false) and ok
		rows.equipped = weight_sample(battle.armor_source_probe, hunter, walker, 40, rewards.stats_for(actor))
		# 仅隔离已学被动的效果，固定面板重数以免将学书增加的重数计入两次。
		progress.learned[config.growth.trial.passive_id] = 3
		rows.passive_3 = weight_sample(battle.armor_source_probe, hunter, walker, 40, rewards.stats_for(actor))
		for key: String in ["level_0", "level_40", "equipped", "passive_3"]:
			rows[key].damage_20s = measure_unified(battle, skill, profile, rows[key].attack, 0, use_bow, rank_step).total
			rows[key].rank_1_20s = measure_unified(battle, skill, profile, rows[key].attack, 1, use_bow, rank_step).total
		rows.equipped.rank_4_20s = measure_unified(battle, skill, profile, rows.equipped.attack, 4, use_bow, rank_step).total
		var body_gain: float = rows.level_40.rank_1_20s - rows.level_0.rank_1_20s
		var gear_gain: float = rows.equipped.rank_1_20s - rows.level_40.rank_1_20s
		var skill_gain: float = rows.equipped.rank_4_20s - rows.equipped.rank_1_20s
		var gains := {"body_0_to_40": snappedf(body_gain, 0.01), "gear": snappedf(gear_gain, 0.01),
			"rank_1_to_4": snappedf(skill_gain, 0.01), "skill_gt_gear_gt_body": skill_gain > gear_gain and gear_gain > body_gain}
		if not use_bow:
			var long_unarmored := measure_unified(battle, skill, profile, rows.level_40.attack, 1, false, rank_step, 60)
			var long_equipped := measure_unified(battle, skill, profile, rows.equipped.attack, 1, false, rank_step, 60)
			var long_current := measure_unified(battle, skill, profile, rows.equipped.attack, 4, false, rank_step, 60)
			gains.sword_60s = {"gear": snappedf(long_equipped.total - long_unarmored.total, 0.01),
				"current": snappedf(long_current.total - long_equipped.total, 0.01),
				"skill_hits": long_equipped.skill_hits}
			ok = gains.sword_60s.current > gains.sword_60s.gear and ok
		print("GROWTH WEIGHTS ", actor, " ", JSON.stringify({"samples": rows, "output_gains": gains}))
		for row: Dictionary in rows.values():
			ok = row.hit_valid and ok
		ok = gains.skill_gt_gear_gt_body and rows.level_40.strength == 89 and rows.level_40.hp_max == 1080 \
			and rows.equipped.incoming < rows.level_40.incoming \
			and is_equal_approx(rows.passive_3.toughness_physical_reduction, 0.03) \
			and rows.passive_3.armor_points == rows.equipped.armor_points \
			and rows.passive_3.damage_20s == rows.equipped.damage_20s \
			and rows.passive_3.rank_1_20s == rows.equipped.rank_1_20s \
			and rows.equipped.incoming == 400 and rows.passive_3.incoming == 388 and ok
	hunter.queue_free()
	walker.queue_free()
	ok = COMBAT.physical_damage_taken(800, 40, 40, 100_000, 0.03) == 160 and ok
	print("GROWTH WEIGHTS MEASUREMENT ", "PASS" if ok else "FAIL")
	return ok


func weight_sample(guardian: Dictionary, hunter: CharacterBody3D, walker: CharacterBody3D,
		level: int, stats: Dictionary) -> Dictionary:
	var ai := MONSTER.new()
	ai.home = hunter.position
	ai.windup_ticks = 1
	ai.damage = guardian.damage
	ai.physical_source_level = guardian.source_level
	var player := {"walker": walker, "hp": stats.hp_max, "armor_points": stats.armor_points,
		"toughness_physical_reduction": stats.toughness_physical_reduction, "combat_level": maxi(1, level)}
	var targets := {"sample": player}
	var windup := ai.advance(hunter, hunter, targets, 0, 0.0, 0.0)
	var hit := ai.advance(hunter, hunter, targets, 1, 0.0, 0.0)
	var damage := int(hit.get("damage", 0))
	stats.incoming = damage
	stats.hits_to_defeat = ceili(float(stats.hp_max) / damage) if damage > 0 else 0
	stats.hit_valid = windup.get("type") == "monster_windup" and hit.get("hit", false) and damage > 0 \
		and player.hp == maxi(0, int(stats.hp_max) - damage)
	return stats


func compare(label: String, battle: Dictionary, config: Dictionary, candidate: bool) -> Dictionary:
	var rewards := REWARD.new()
	rewards.workshop = config.workshop
	rewards.growth_config = config.growth.duplicate(true)
	rewards.copper_route = battle.copper_route
	var growth := rewards.growth_config
	if candidate:
		# 对照仅用内存配置，和统一试玩的运行数据隔离。
		growth.attack_bonus = 1
		growth.trial.attack_bonus = 3
		growth.trial.rank_ratio_step = 0.15
	var progress := rewards.growth_state("balance")
	progress.level = 10
	var result := {"training": measure(battle, growth, {}, 1, rewards.stats_for("balance").attack)}
	rewards.equipment.balance = {"1": {"item_id": battle.copper_route.recipe.item_id, "slot": "rweapon"}}
	rewards.slots.balance = {"rweapon": "1"}
	result.pirate = measure(battle, growth, {}, 1, rewards.stats_for("balance").attack)
	progress.weapon_id = growth.bow.weapon_id
	result.ten_bow = rewards.stats_for("balance").attack
	result.bow_basic = measure(battle, {}, growth.bow, 0, result.ten_bow)
	for rank: int in [1, 4]:
		var skill: Dictionary = growth.bow.duplicate()
		skill.skill_ratio += (rank - 1) * growth.trial.rank_ratio_step
		result["bow_rank_%d" % rank] = measure(battle, skill, growth.bow, rank, result.ten_bow)
		result["bow_mix_%d" % rank] = measure(battle, skill, growth.bow, rank, result.ten_bow, true)
	progress.level = 11
	result.eleven_bow = rewards.stats_for("balance").attack
	result.breakthrough_rank_1 = measure(battle, growth.bow, growth.bow, 1, result.eleven_bow)
	print("DAMAGE BALANCE ", label, " ", JSON.stringify(result))
	return result


func compare_level_40(battle: Dictionary, growth: Dictionary) -> bool:
	# 美服罗宁剑和弓 64010009、64010609，面板底值和四件板甲各提供 89、40。
	# 固定武器伤害中值，使用 34 级怪 118007 的 AP，关闭随机暴击和其他承伤因子。
	var armor_stat := 40.0
	var shared_stat := 89.0 + armor_stat
	var sword_stat := shared_stat + 41.0
	var bow_stat := (shared_stat + 30.0 + shared_stat + 21.0) * 0.5
	var target_factor := COMBAT.physical_armor_factor(40, 34, 4301, false)
	var sword_attack := (353.0 + 450.0) * 0.5 * character_factor(sword_stat) * target_factor
	var bow_attack := (301.0 + 368.0) * 0.5 * character_factor(bow_stat) * target_factor
	var bow: Dictionary = growth.bow
	var sword_base := measure(battle, {}, {}, 0, sword_attack, false, 0.9)
	var bow_base := measure(battle, {}, bow, 0, bow_attack)
	var current := measure_ranks(battle, growth, sword_attack, bow_attack, float(growth.trial.rank_ratio_step))
	var candidate := measure_ranks(battle, growth, sword_attack, bow_attack, 0.15)
	print("DAMAGE BALANCE level_40 ", JSON.stringify({"shared_stat": shared_stat, "target_ap_factor": target_factor,
		"sword_basic": sword_base, "bow_basic": bow_base, "current_rank_step": current,
		"candidate_rank_step": candidate}))
	var profile := SERVER.read_sword_profile(battle.sword_attacks, read_config("rig_probe.json").clips, COMBAT.new(), true)
	if profile.has("error"):
		push_error(profile.error)
		return false
	var unified := {}
	for rank: int in [0, 1, 4]:
		unified["sword_%d" % rank] = measure_unified(battle, growth, profile, sword_attack, rank, false, growth.flow.sword_rank_step)
		unified["bow_%d" % rank] = measure_unified(battle, bow, profile, bow_attack, rank, true, growth.flow.bow_rank_step)
	var sword_unarmored := sword_attack * character_factor(sword_stat - armor_stat) / character_factor(sword_stat)
	var bow_unarmored := bow_attack * character_factor(bow_stat - armor_stat) / character_factor(bow_stat)
	unified.sword_no_armor = measure_unified(battle, growth, profile, sword_unarmored, 0, false, growth.flow.sword_rank_step)
	unified.bow_no_armor = measure_unified(battle, bow, profile, bow_unarmored, 0, true, growth.flow.bow_rank_step)
	print("DAMAGE BALANCE unified_level_40 ", JSON.stringify(unified))

	# 固定同一物理命中及生命上限，只隔离 AP 的效果。盾牌 57 额外提供 1276 AP。
	var armor_rows: Array[Dictionary] = []
	for armor: int in [0, 7779, 9055, 100_000]:
		var factor := COMBAT.physical_armor_factor(34, 40, armor, true)
		var hit := roundi(467.5 * factor)
		armor_rows.append({"armor": armor, "factor": factor, "hit": hit, "hits_to_defeat": ceili(5417.0 / hit)})
	print("DAMAGE BALANCE incoming_118007 ", JSON.stringify(armor_rows))
	return bow_base.skill_hits == 0 and sword_base.skill_hits == 0 \
		and unified.sword_0.basic_actions.size() == 5 and unified.sword_0.skill_hits == 0 \
		and unified.bow_0.basic_actions.keys() == ["106001"] and unified.bow_0.skill_hits == 0 \
		and unified.bow_4.skill_hits > 0 and unified.bow_4.skill_hits % 2 == 0 \
		and unified.sword_4.total > unified.sword_1.total and unified.bow_4.total > unified.bow_1.total \
		and unified.sword_4.total - unified.sword_0.total > unified.sword_0.total - unified.sword_no_armor.total \
		and unified.bow_4.total - unified.bow_0.total > unified.bow_0.total - unified.bow_no_armor.total \
		and current.sword_rank_4.skill_hits == candidate.sword_rank_4.skill_hits \
		and current.bow_rank_4.skill_hits == candidate.bow_rank_4.skill_hits \
		and candidate.sword_rank_4.total > current.sword_rank_4.total \
		and candidate.bow_rank_4.total > current.bow_rank_4.total \
		and candidate.bow_rank_4.total > bow_base.total \
		and is_equal_approx(target_factor, 0.98) \
		and armor_rows[0].hit == 351 and armor_rows[1].hit == 164 \
		and armor_rows[2].hit == 150 and is_equal_approx(armor_rows[3].factor, 0.2)


func measure_unified(battle: Dictionary, skill: Dictionary, profile: Dictionary, attack: float,
		rank: int, use_bow: bool, rank_step: float, duration_seconds := SECONDS) -> Dictionary:
	var combat := COMBAT.new()
	combat.configure(battle)
	# 固定在共同射程内，隔离时序与倍率，使用战斗结算器的真实发箭和命中步进。
	var target := combat.spawn("normal", Vector2(0, 2))
	combat.monsters[target].hp = 1_000_000.0
	var source: Dictionary = battle.bow_source_probe
	var basic_bow := {"reach": source.reach, "speed": source.speed, "shot_gap": 0.0}
	var bow_timing := {"source_action_id": source.source_id, "hit_seconds": source.launch_after_act,
		"duration_seconds": SERVER.BOW_BASIC_RELEASE_SECONDS}
	var aim_ticks := combat.ticks(SERVER.BOW_BASIC_AIM_SECONDS)
	var weapon_id := "W_0002" if use_bow else "W_0001"
	var skill_damage := attack * (float(skill.skill_ratio) + (rank - 1) * rank_step)
	var skill_ready := 0
	var swing_end := 0
	var next_sword := ""
	var release_at := -1
	var result := {"hits": 0, "skill_hits": 0, "skill_casts": 0, "total": 0, "basic_actions": {}}
	for tick in range(duration_seconds * Engine.physics_ticks_per_second):
		var active := combat.attacks.has("balance")
		if rank > 0 and tick >= skill_ready and not active and release_at < 0:
			if combat.start_attack("balance", target, Vector2.DOWN, tick, skill_damage, skill.skill_id,
					weapon_id, skill if use_bow else {}):
				skill_ready = tick + combat.ticks(skill.cooldown_seconds)
				result.skill_casts += 1
		elif use_bow:
			if not active and release_at < 0:
				release_at = tick + aim_ticks
			if tick == release_at:
				combat.start_attack("balance", target, Vector2.DOWN, tick, attack, "", weapon_id, basic_bow, bow_timing)
				release_at = -1
		elif not active or (not next_sword.is_empty() and tick >= swing_end):
			# 持续补普攻，挥击结束时接续，末段完成收招。技能等当前攻击结束。
			var timing: Dictionary = profile[next_sword if active else "101001"]
			combat.attacks.erase("balance")
			combat.start_attack("balance", target, Vector2.DOWN, tick, attack * float(timing.apply_ratio), "", weapon_id, {}, timing)
			next_sword = SERVER.SWORD_COMBO_NEXT.get(timing.source_action_id, "")
			swing_end = tick + combat.ticks(timing.swing_seconds)
		for event in combat.advance(tick, {"balance": Vector2.ZERO},
				func(_actor, _target, _aim, _broken): return 0,
				func(_actor, _target, _reach): return {"from": Vector3.ZERO, "to": Vector3(0, 0, 2), "contact": 0}):
			if event.type != "hit":
				continue
			result.hits += 1
			result.total += int(event.damage)
			if event.skill_id.is_empty():
				var action: String = event.source_action_id
				result.basic_actions[action] = result.basic_actions.get(action, 0) + 1
			else:
				result.skill_hits += 1
	return result


func measure_ranks(battle: Dictionary, growth: Dictionary, sword_attack: float, bow_attack: float, step: float) -> Dictionary:
	var sword := {"skill_id": growth.skill_id, "cooldown_seconds": growth.cooldown_seconds,
		"skill_ratio": float(growth.skill_ratio) + 3.0 * step}
	var bow_skill: Dictionary = growth.bow.duplicate()
	bow_skill.skill_ratio += 3.0 * step
	return {
		"sword_rank_4": measure(battle, sword, {}, 4, sword_attack, true, 0.9),
		"bow_rank_4": measure(battle, bow_skill, growth.bow, 4, bow_attack, true),
	}


func character_factor(stat: float) -> float:
	return snappedf((stat - 50.0) * 0.002 + 0.9, 0.01)


func measure(battle: Dictionary, skill: Dictionary, bow: Dictionary, rank: int, attack: float,
		fill_cooldown := false, basic_multiplier := 1.0) -> Dictionary:
	var combat := COMBAT.new()
	combat.configure(battle)
	var target := combat.spawn("normal", Vector2(0, 2))
	combat.monsters[target].hp = 1_000_000.0
	var basic_damage := attack * basic_multiplier
	var damage := attack * float(skill.skill_ratio) if not skill.is_empty() else basic_damage
	var ready_tick := 0
	var hits := 0
	var skill_hits := 0
	var total := 0
	for tick in range(SECONDS * Engine.physics_ticks_per_second):
		var ready := tick >= ready_tick
		if ready or fill_cooldown:
			if combat.start_attack("balance", target, Vector2.DOWN, tick, damage if ready else basic_damage,
					skill.get("skill_id", "") if ready else "", bow.get("weapon_id", "W_0001"), bow) and ready:
				ready_tick = tick + combat.ticks(float(skill.get("cooldown_seconds", 0.0)))
		for event in combat.advance(tick, {"balance": Vector2.ZERO},
				func(_actor, _target, _aim, _broken): return 0,
				func(_actor, _target, _reach): return {"from": Vector3.ZERO, "to": Vector3(0, 0, 8), "contact": 0}):
			if event.type == "hit":
				hits += 1
				skill_hits += int(not event.skill_id.is_empty())
				total += int(event.damage)
	return {"rank": rank, "attack": attack, "hit_damage": COMBAT.finalize_damage(damage),
		"hits": hits, "skill_hits": skill_hits, "total": total}
