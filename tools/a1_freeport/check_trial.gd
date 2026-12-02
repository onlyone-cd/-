extends SceneTree


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://c1_reward_config.json"))
	var service = load("res://c1_reward_probe.gd").new()
	service.workshop = config.workshop
	service.growth_config = config.growth
	var actor := "test_a"
	var progress: Dictionary = service.growth_state(actor)
	var bow: Dictionary = config.growth.bow
	var trial: Dictionary = config.growth.trial
	var bag := {config.growth.book_id: 1, config.growth.intro_id: 1, bow.book_id: 1, bow.intro_id: 1}
	for definition: Dictionary in trial.ranks:
		bag[definition.book_id] = 1
	service.inventories[actor] = bag
	progress.mastery = {config.growth.weapon_id: 10, bow.weapon_id: 10}
	var ok: bool = progress.level == 0
	var early := learn(service, actor, "1", trial.passive_id, 2)
	ok = report(early.get("code") == "skill_previous_rank" and progress.level == 0, "前置校验") and ok
	var common: Dictionary = trial.ranks[0]
	var sword_before := int(progress.mastery[config.growth.weapon_id])
	ok = report(learn(service, actor, "5", common.skill_id, 1).get("code") == "skill_common_xp_required",
		"武器熟练度不能充抵通用经验") and ok
	for index in range(6):
		var instance := "common_%d" % index
		service.apply_combat_event({"type": "hit", "actor": actor, "instance": instance, "weapon_id": bow.weapon_id})
		var death := {"type": "death", "instance": instance}
		service.award_kill_experience(death)
		service.award_kill_experience(death)
		if index == 0:
			var blocked := learn(service, actor, "6", common.skill_id, 1)
			ok = report(progress.common_xp == 10 and blocked.get("code") == "skill_common_xp_required",
				"首次有效击杀与重复事件") and ok
		if index == 1:
			bag.erase(common.book_id)
			var missing := learn(service, actor, "7", common.skill_id, 1)
			ok = report(missing.get("code") == "skill_book_required" and progress.common_xp == 20,
				"缺书时保留满额经验") and ok
			bag[common.book_id] = 1
	ok = report(progress.common_xp == 60, "六次击杀累计三档") and ok
	var unlock := {"command_id": "2", "weapon_id": bow.weapon_id}
	ok = report(service.unlock_weapon(actor, unlock).get("level") == 1, "入门计一次") and ok
	ok = report(service.unlock_weapon(actor, {"command_id": "8", "weapon_id": config.growth.weapon_id}).get("level") == 2,
		"起始武器也须读书且计一次") and ok
	ok = report(learn(service, actor, "3", config.growth.skill_id, 1).get("level") == 3, "剑一阶") and ok
	ok = report(learn(service, actor, "4", bow.skill_id, 1).get("level") == 4, "弓一阶") and ok
	var sword_second: Dictionary = trial.ranks[3]
	ok = report(learn(service, actor, "9", sword_second.skill_id, 2).get("code") == "skill_mastery_required",
		"普攻熟练度不能用于二阶") and ok
	var bow_hit := {"type": "hit", "actor": actor, "instance": "skills", "weapon_id": bow.weapon_id,
		"skill_id": bow.skill_id, "skill_rank": 1}
	service.apply_combat_event(bow_hit)
	service.apply_combat_event(bow_hit.merged({"skill_rank": 2}, true))
	service.apply_combat_event(bow_hit.merged({"weapon_id": config.growth.weapon_id}, true))
	ok = report(progress.skill_mastery == {bow.skill_id: 1}, "跨武器或不匹配阶数的命中不串账") and ok
	for index in range(6):
		var definition: Dictionary = trial.ranks[index]
		if not definition.weapon_id.is_empty():
			train_skill(service, actor, definition)
		var result := learn(service, actor, str(10 + index), definition.skill_id, int(definition.rank))
		ok = report(result.get("level") == 5 + index, "每阶升一重") and ok
		if not definition.weapon_id.is_empty():
			ok = report(not progress.skill_mastery.has(definition.skill_id), "升阶后清空已结算熟练度") and ok
	ok = report(progress.common_xp == 0 and progress.mastery[config.growth.weapon_id] == sword_before,
		"通用学习按阶扣经验，保留武器熟练度") and ok
	var before: Dictionary = service.stats_for(actor)
	ok = report(attempt_trial(service, actor, "30", trial.quest_id, "accept").get("code") == "trial_progress_required", "十重无待用进度") and ok
	var eleventh: Dictionary = trial.ranks[6]
	train_skill(service, actor, eleventh)
	ok = report(learn(service, actor, "31", eleventh.skill_id, int(eleventh.rank)).get("level") == 10, "第十一份暂存") and ok
	ok = report(progress.pending == 1 and attempt_trial(service, actor, "32", trial.quest_id, "accept").get("state") == "active", "开放试炼") and ok
	ok = report(attempt_trial(service, actor, "33", trial.quest_id, "breakthrough").get("code") == "trial_not_complete", "试炼未完成") and ok
	service.complete_trial(actor, "wrong_target")
	ok = report(progress.trial_state == "active", "判定试炼参与") and ok
	service.apply_combat_event({"type": "hit", "actor": actor, "instance": "trial_instance", "weapon_id": bow.weapon_id})
	service.complete_trial(actor, "trial_instance")
	ok = report(progress.common_xp == 10, "试炼击杀也发通用经验") and ok
	var result := attempt_trial(service, actor, "34", trial.quest_id, "breakthrough")
	ok = report(result.get("level") == 11 and progress.pending == 0 and progress.trial_state == "completed", "主动突破") and ok
	ok = report(service.stats_for(actor).attack - before.attack == trial.attack_bonus, "突破属性") and ok
	ok = report(attempt_trial(service, actor, "34", trial.quest_id, "breakthrough") == result and progress.level == 11, "重试不重复升重") and ok
	ok = check_full_growth(service, trial) and ok
	ok = check_catalog_capacity(config) and ok
	ok = check_shared_weapon_lines(config) and ok
	ok = check_shared_wear(config) and ok
	ok = check_defender_learning_chain(config) and ok
	print("GROWTH TRIAL RULES ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func learn(service, actor: String, id: String, skill: String, rank: int) -> Dictionary:
	return service.learn_skill(actor, {"command_id": id, "skill_id": skill, "rank": rank})


func train_skill(service, actor: String, definition: Dictionary) -> void:
	for point in range(int(definition.mastery_required)):
		service.apply_combat_event({"type": "hit", "actor": actor, "instance": "skills", "weapon_id": definition.weapon_id,
			"skill_id": definition.skill_id, "skill_rank": int(definition.rank) - 1})


func check_shared_weapon_lines(config: Dictionary) -> bool:
	var service = load("res://c1_reward_probe.gd").new()
	service.growth_config = config.growth.duplicate(true)
	var sword: String = config.growth.weapon_id
	var main_skill: String = config.growth.skill_id
	var other_skill := "test_sword_line"
	var ranks: Array = service.growth_config.trial.ranks
	ranks.append({"skill_id": other_skill, "rank": 2, "weapon_id": sword, "mastery_required": 1, "book_id": "fixture_book"})
	var actor := "shared_weapon"
	var progress: Dictionary = service.growth_state(actor)
	progress.weapons[sword] = "book"
	progress.learned = {main_skill: 1, other_skill: 1}
	service.inventories[actor] = {"fixture_book": 1}
	service.apply_combat_event({"type": "hit", "actor": actor, "instance": "target",
		"weapon_id": sword, "skill_id": main_skill, "skill_rank": 1})
	var ok := report(progress.skill_mastery == {main_skill: 1}, "同武器的两个招式独立累计")
	ok = report(learn(service, actor, "1", other_skill, 2).get("code") == "skill_mastery_required",
		"第一式命中不能替第二式升级") and ok
	train_skill(service, actor, ranks.back())
	ok = report(learn(service, actor, "2", other_skill, 2).get("rank") == 2 and progress.skill_mastery == {main_skill: 1},
		"第二式升级只重置自己的账") and ok
	print("SKILL LINE MASTERY ", "PASS" if ok else "FAIL")
	return ok


func check_shared_wear(config: Dictionary) -> bool:
	var service = load("res://c1_reward_probe.gd").new()
	service.growth_config = config.growth.duplicate(true)
	var actor := "shared_wear"
	var sword: String = config.growth.weapon_id
	var bow: String = config.growth.bow.weapon_id
	var blunt := "W_0003"
	var skill := "S_10601"
	var progress: Dictionary = service.growth_state(actor)
	progress.level = 5
	progress.weapons[sword] = "book"
	progress.learned[skill] = 4
	progress.owned_weapons[bow] = true
	progress.owned_weapons[blunt] = true
	var before: Dictionary = service.weapon_wear_levels(actor)
	var expected_before := {sword: 5, bow: 0, blunt: 4}
	var expected_after := {sword: 6, bow: 0, blunt: 5}
	var ok := report(before == expected_before, "旧档重击四阶由两种原武器共用")
	service.equipment[actor] = {"1": {"item_id": "I_00061000", "slot": "head"}}
	ok = report(service.can_preset_equip(actor, "head", "1", sword)
		and not service.can_preset_equip(actor, "head", "1", blunt), "五级装备校验目标武器重数") and ok
	service.growth_config.trial.ranks.append({"skill_id": skill, "rank": 5, "weapon_id": sword,
		"mastery_required": 1, "book_id": "shared_wear_fixture"})
	progress.skill_mastery[skill] = 1
	service.inventories[actor] = {"shared_wear_fixture": 1}
	var result := learn(service, actor, "1", skill, 5)
	ok = report(result.get("level") == 6 and progress.level == 6 and progress.learned[skill] == 5
		and service.weapon_wear_levels(actor) == expected_after, "重击五阶按原武器派生且魔躯只加一重") and ok
	ok = report(service.can_preset_equip(actor, "head", "1", blunt)
		and not service.can_preset_equip(actor, "head", "1", bow), "钝器达门槛，未修习的弓仍受限") and ok
	ok = report(learn(service, actor, "1", skill, 5) == result and learn(service, actor, "2", skill, 5).get("code") == "skill_already_learned",
		"重发和重复修习不增加进度") and ok
	var restored = load("res://c1_reward_probe.gd").new()
	restored.growth_config = config.growth
	restored.restore_state(JSON.parse_string(JSON.stringify(service.save_state())))
	ok = report(restored.weapon_wear_levels(actor) == expected_after and restored.weapon_wear_levels(actor) == expected_after
		and restored.growth_state(actor).level == 6, "存档回读后穿戴重数稳定") and ok
	print("SHARED SKILL WEAR ", "PASS" if ok else "FAIL", " before=", before, " after=", service.weapon_wear_levels(actor))
	return ok


func check_defender_learning_chain(config: Dictionary) -> bool:
	var service = load("res://c1_reward_probe.gd").new()
	service.growth_config = config.growth.duplicate(true)
	var actor := "massive_strike_learning"
	var sword: String = config.growth.weapon_id
	var bow: String = config.growth.bow.weapon_id
	var blunt := "W_0003"
	var skill := "S_10601"
	var rush := "S_10701"
	var slam := "S_12600"
	var books := {}
	for line: String in [rush, slam, skill]:
		var ranks: Dictionary = config.growth.shared_skill_wear[line]
		for rank in range(1, ranks.size() + 1):
			var book := "%s_fixture_%d" % [line, rank]
			service.growth_config.trial.ranks.append({"skill_id": line, "rank": rank, "weapon_id": sword,
				"mastery_required": 2, "book_id": book})
			books[book] = 1
	var progress: Dictionary = service.growth_state(actor)
	progress.owned_weapons.merge({bow: true, blunt: true})
	progress.weapons = {sword: "book", blunt: "book"}
	progress.mastery = {sword: 2, blunt: 2}
	service.inventories[actor] = books
	var ok := report(learn(service, actor, "1", skill, 1).get("code") == "skill_prerequisite_required"
		and books.has("S_10601_fixture_1"), "缺猛击时保留重击一阶书")
	ok = report(learn(service, actor, "5", slam, 1).get("code") == "skill_prerequisite_required"
		and books.has("S_12600_fixture_1") and progress.level == 0, "缺突进时保留猛击一阶书") and ok
	ok = report(learn(service, actor, "6", rush, 1).get("rank") == 1
		and learn(service, actor, "7", slam, 1).get("rank") == 1, "先学突进再学猛击") and ok
	progress.weapon_id = bow
	ok = report(learn(service, actor, "2", skill, 1).get("code") == "skill_weapon_required", "弓不能修习重击") and ok
	progress.weapon_id = blunt
	ok = report(learn(service, actor, "3", skill, 1).get("rank") == 1, "钝器能修习重击") and ok
	for weapon: String in [sword, bow, blunt]:
		service.record_mastery(actor, weapon, skill, 1)
	ok = report(progress.skill_mastery.get(skill) == 2, "剑与钝器共用熟练，弓命中不计") and ok
	progress.weapon_id = sword
	ok = report(learn(service, actor, "4", skill, 2).get("rank") == 2
		and progress.level == 4 and not progress.skill_mastery.has(skill), "切剑后用同一份熟练度修习二阶") and ok
	ok = report(learn(service, actor, "8", skill, 4).get("code") == "skill_previous_rank"
		and books.has("S_10601_fixture_4"), "不能跳过重击三阶") and ok
	var command := 20
	for line: String in [rush, slam, skill]:
		var ranks: Dictionary = config.growth.shared_skill_wear[line]
		for rank in range(int(progress.learned[line]) + 1, ranks.size() + 1):
			service.record_mastery(actor, sword, line, rank - 1)
			service.record_mastery(actor, blunt, line, rank - 1)
			var result := learn(service, actor, str(command), line, rank)
			ok = report(result.get("rank") == rank, "%s 修习第 %d 阶" % [line, rank]) and ok
			command += 1
	ok = report(progress.learned == {rush: 3, slam: 5, skill: 5}
		and books.is_empty() and progress.level == 10 and progress.pending == 3,
		"十三阶各记一次，十重突破前暂存三份") and ok
	var restored = load("res://c1_reward_probe.gd").new()
	restored.growth_config = service.growth_config
	restored.restore_state(JSON.parse_string(JSON.stringify(service.save_state())))
	var recovered: Dictionary = restored.growth_state(actor)
	ok = report(restored.weapon_wear_levels(actor) == {sword: 10, blunt: 10, bow: 0}
		and int(recovered.learned.get(rush, 0)) == 3 and int(recovered.learned.get(slam, 0)) == 5
		and int(recovered.learned.get(skill, 0)) == 5 and int(recovered.pending) == 3,
		"重登保留正确阶数与穿戴重数") and ok
	var quest: String = config.growth.trial.quest_id
	var target := "defender_chain_trial"
	ok = report(attempt_trial(restored, actor, "40", quest, "accept").get("state") == "active", "恢复后可接突破") and ok
	restored.apply_combat_event({"type": "hit", "actor": actor, "instance": target, "weapon_id": sword})
	restored.complete_trial(actor, target)
	ok = report(attempt_trial(restored, actor, "41", quest, "breakthrough").get("level") == 13
		and restored.weapon_wear_levels(actor) == {sword: 13, blunt: 13, bow: 0},
		"突破后结算三份待用进度") and ok
	print("DEFENDER LEARNING CHAIN ", "PASS" if ok else "FAIL", " ranks=", progress.learned)
	return ok


func check_full_growth(service, trial: Dictionary) -> bool:
	var actor := "full_growth"
	var progress: Dictionary = service.growth_state(actor)
	var command_id := 100
	var ok := true
	for level in range(80):
		ok = report(progress.level == level, "当前重数 %d" % level) and ok
		var boundary: Dictionary = trial.breakthroughs.get(str(level), {})
		service.award_growth(progress, service.growth_config.weapon_id)
		if boundary.is_empty():
			continue
		ok = report(progress.level == level and progress.pending == 1, "边界暂存 %d" % level) and ok
		var quest: String = boundary.quest_id
		ok = report(attempt_trial(service, actor, str(command_id), quest, "accept").get("state") == "active", "接试炼 %d" % level) and ok
		ok = report(attempt_trial(service, actor, str(command_id + 1), quest, "breakthrough").get("code") == "trial_not_complete",
			"禁止跳过试炼 %d" % level) and ok
		var instance := "trial_%d" % level
		service.apply_combat_event({"type": "hit", "actor": actor, "instance": instance, "weapon_id": service.growth_config.weapon_id})
		service.complete_trial(actor, instance)
		var result := attempt_trial(service, actor, str(command_id + 2), quest, "breakthrough")
		ok = report(result.get("level") == level + 1 and progress.pending == 0, "试炼通过 %d" % level) and ok
		ok = report(attempt_trial(service, actor, str(command_id + 2), quest, "breakthrough") == result, "试炼回放 %d" % level) and ok
		command_id += 3
	service.award_growth(progress, service.growth_config.weapon_id)
	ok = report(progress.level == 81 and progress.pending == 0, "八十重后继续结算") and ok
	var starter: Dictionary = service.growth_config
	progress.mastery[starter.weapon_id] = int(starter.mastery_required)
	service.inventories[actor] = {starter.intro_id: 1, starter.book_id: 1}
	ok = report(service.unlock_weapon(actor, {"command_id": "200", "weapon_id": starter.weapon_id}).get("level") == 82,
		"八十重后的武器入门计一份") and ok
	ok = report(learn(service, actor, "201", starter.skill_id, 1).get("level") == 83 \
		and progress.learned.get(starter.skill_id) == 1 and progress.pending == 0, "八十重后的招式学习计一份") and ok

	var banked_actor := "banked"
	var banked: Dictionary = service.growth_state(banked_actor)
	banked.level = 10
	for count in range(13):
		service.award_growth(banked, service.growth_config.weapon_id)
	var quest: String = trial.quest_id
	ok = report(attempt_trial(service, banked_actor, "1", quest, "accept").get("state") == "active", "累计进度开放首个试炼") and ok
	service.apply_combat_event({"type": "hit", "actor": banked_actor, "instance": "banked_trial", "weapon_id": service.growth_config.weapon_id})
	service.complete_trial(banked_actor, "banked_trial")
	ok = report(attempt_trial(service, banked_actor, "2", quest, "breakthrough").get("level") == 20 \
		and banked.pending == 3 and not banked.has("trial_state"), "累计进度保留到下一道关") and ok
	ok = report(attempt_trial(service, banked_actor, "3", quest, "accept").get("code") == "trial_progress_required",
		"旧试炼不可用于新关口") and ok
	var last: Dictionary = service.growth_state("last_boundary")
	last.level = 70
	last.pending = 42
	last.trial_state = "ready"
	var final_quest: String = trial.breakthroughs["70"].quest_id
	ok = report(attempt_trial(service, "last_boundary", "1", final_quest, "breakthrough").get("level") == 112 \
		and last.pending == 0, "最后一次试炼结清跨过八十重的进度") and ok
	print("GROWTH PAST 80 ", "PASS" if ok else "FAIL")
	return ok


func check_catalog_capacity(config: Dictionary) -> bool:
	var service = load("res://c1_reward_probe.gd").new()
	service.growth_config = config.growth.duplicate(true)
	service.workshop = config.workshop
	var definitions: Array = service.growth_config.trial.ranks
	var actor := "catalog_capacity"
	var progress: Dictionary = service.growth_state(actor)
	var learned_count := 0
	var ok := true
	for line in range(223):
		# 测试 223 条技能线和 639 次真实学习命令的容量，与正式技能定义隔离。
		var skill := "capacity_skill_%d" % line
		for rank in range(1, 4 if line < 193 else 3):
			var book := "capacity_book_%d_%d" % [line, rank]
			definitions.append({"skill_id": skill, "rank": rank, "weapon_id": "", "book_id": book})
			service.inventories[actor] = {book: 1}
			progress.common_xp = config.growth.common_xp_required
			var id := 1000 + learned_count * 3
			var result := learn(service, actor, str(id), skill, rank)
			learned_count += 1
			ok = report(result.get("rank") == rank, "办理学习 %s 第%d阶" % [skill, rank]) and ok
			if progress.get("pending", 0) > 0:
				var boundary: Dictionary = service.trial_for_level(int(progress.level))
				var quest: String = boundary.quest_id
				attempt_trial(service, actor, str(id + 1), quest, "accept")
				var instance := "capacity_trial_%d" % id
				service.contributors[instance] = {actor: true}
				service.complete_trial(actor, instance)
				attempt_trial(service, actor, str(id + 2), quest, "breakthrough")
	ok = report(learned_count == 639 and progress.level == 639 and progress.learned.size() == 223, "639份学习进度全部入账") and ok
	var state: Dictionary = service.save_state()
	state.merge({"positions": {}, "combat_sequence": 1, "workshop_open": false, "remaining_normal_wave": 1})
	var store_script := load("res://c3_asset_store.gd")
	var store = store_script.new()
	store.path = ProjectSettings.globalize_path("user://growth_capacity_%d.json" % OS.get_process_id())
	var saved: bool = store.commit(state)
	var reopened = store_script.new()
	reopened.path = store.path
	var loaded: Dictionary = reopened.load_state()
	var restored: Dictionary = loaded.get("state", {}).get("growth", {}).get(actor, {})
	ok = report(saved and loaded.ok and restored.get("level") == 639 \
		and restored.get("learned", {}).size() == 223, "高重数和学成记录可回读") and ok
	var panel = load("res://playable_client.gd").new()
	ok = report(panel.growth_stage(80) == "渊魔第10重" and panel.growth_stage(639) == "总第639重",
		"渊魔之后显示总重数") and ok
	panel.free()
	DirAccess.remove_absolute(store.path)
	DirAccess.remove_absolute(store.path + ".backup")
	print("GROWTH 639 LEARNING COMMANDS ", "PASS" if ok else "FAIL")
	return ok


func attempt_trial(service, actor: String, id: String, quest: String, action: String) -> Dictionary:
	return service.growth_trial(actor, {"command_id": id, "quest_id": quest, "action": action})


func report(condition: bool, label: String) -> bool:
	if not condition:
		push_error(label)
	return condition
