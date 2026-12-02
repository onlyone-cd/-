extends RefCounted

const REGIONAL_QUEST_ID := "Q_0003"
const REGIONAL_ITEM_ID := "I_90000015"
const REGIONAL_ITEM_COUNT := 2
const DEFAULT_PRESET_CAPACITY := 3
const PLAINS_COLLECTION = preload("res://plains_source_collection.gd")
var source_quest: Dictionary
var copper_route: Dictionary
var mine_ready_at := {}
var rules: Dictionary
var contributors := {}
var resolved_events := {}
var rewards := {}
var inventories := {}
var commands := {}
var sequence := 0
var workshop: Dictionary
var equipment := {}
var gold := {}
var equipment_sequence := 0
var slots := {}
var tutorials := {}
var regional_quests := {}
var growth_config := {}
var source_supply := {}
var staged_books_enabled := false
var early_guide_enabled := false
var live_skill_books := {}
var gather_site_pools := {}
var guide_sources := {}
var growth := {}
var flow_kits: Array = []
var elite_objective := "part_break"


func use_elite_kill_reward(death_pool: String) -> void:
	# Demo 沿用样板材料和数量，结算来源改为精英死亡。
	var reward: Dictionary = rules.part_break.duplicate()
	reward.erase("part")
	reward.source_pool = death_pool
	rules.erase("part_break")
	elite_objective = "elite_kill"
	rules[elite_objective] = reward


func save_state() -> Dictionary:
	return {"inventories": inventories, "equipment": equipment, "gold": gold, "slots": slots, "tutorials": tutorials,
		"rewards": rewards, "commands": commands, "resolved_events": resolved_events, "sequence": sequence,
		"equipment_sequence": equipment_sequence, "growth": growth, "regional_quests": regional_quests}


func restore_state(state: Dictionary) -> void:
	inventories = state.inventories
	equipment = state.equipment
	gold = state.gold
	slots = state.slots
	tutorials = state.tutorials
	regional_quests = state.get("regional_quests", {})
	rewards = state.rewards
	commands = state.commands
	resolved_events = state.resolved_events
	sequence = int(state.sequence)
	equipment_sequence = int(state.equipment_sequence)
	growth = state.get("growth", {})
	if growth_config.has("equipment_level_by_item"):
		for actor: String in slots:
			var worn: Dictionary = slots[actor]
			for slot: String in worn.keys():
				var item: Dictionary = equipment.get(actor, {}).get(worn[slot], {})
				if not item.is_empty() and needs_wear_level(actor, item.item_id, growth_state(actor).weapon_id):
					worn.erase(slot)


func growth_state(actor: String) -> Dictionary:
	var progress: Dictionary = growth.get_or_add(actor, {"mastery": {}, "learned": {}, "level": 0})
	progress.get_or_add("skill_mastery", {})
	if not progress.has("weapon_id"):
		progress.weapon_id = growth_config.weapon_id
	if not progress.has("owned_weapons"):
		var legacy_weapons: Dictionary = progress.get("weapons", {})
		progress.owned_weapons = {progress.weapon_id: true}
		progress.weapons = {}
		for weapon: String in legacy_weapons:
			progress.owned_weapons[weapon] = true
			var source: String = legacy_weapons[weapon]
			var skill: String = weapon_definition(weapon).get("skill_id", "")
			if source == "book":
				progress.weapons[weapon] = source
			elif source == "starter" and progress.learned.has(skill):
				progress.weapons[weapon] = "legacy"
		if progress.get("flow_kits_granted", false) or tutorials.has(actor):
			grant_training_weapons(progress)
	if progress.has("equipment_presets"):
		var legacy: Dictionary = progress.equipment_presets
		var presets: Dictionary = progress.get_or_add("equipment_loadouts", {})
		var preferred: Dictionary = progress.get_or_add("preferred_loadouts", {})
		for weapon: String in [growth_config.get("weapon_id", ""), growth_config.get("bow", {}).get("weapon_id", "")]:
			if legacy.has(weapon) and not preferred.has(weapon):
				var slot := first_empty_loadout(presets, preset_capacity(progress))
				if not slot.is_empty():
					presets[slot] = {"weapon_id": weapon, "slots": legacy[weapon].duplicate()}
					preferred[weapon] = slot
		progress.erase("equipment_presets")
	if progress.get("trial_state") == "completed" and not trial_for_level(int(progress.level)).is_empty():
		progress.erase("trial_state")
	return progress


func preset_capacity(progress: Dictionary) -> int:
	return int(progress.get("equipment_loadout_capacity", DEFAULT_PRESET_CAPACITY))


func weapon_wear_levels(actor: String) -> Dictionary:
	var progress := growth_state(actor)
	var counts: Dictionary = progress.get("wear_progress", {})
	var shared: Dictionary = growth_config.get("shared_skill_wear", {})
	if not progress.has("wear_progress"):
		for weapon: String in progress.weapons:
			counts[weapon] = int(counts.get(weapon, 0)) + 1
		for skill: String in progress.learned:
			if shared.has(skill):
				continue
			var rank := int(progress.learned[skill])
			var definition := skill_rank(skill, rank)
			if not definition.is_empty():
				var group: String = definition.weapon_id
				counts[group] = int(counts.get(group, 0)) + rank
		progress.wear_progress = counts
	# 共用技能由唯一学习记录派生，避免切换或存档回读时重复登记。
	counts = counts.duplicate()
	for skill: String in shared:
		var learned := int(progress.learned.get(skill, 0))
		for rank: String in shared[skill]:
			if int(rank) <= learned:
				for weapon: String in shared[skill][rank]:
					counts[weapon] = int(counts.get(weapon, 0)) + 1
	var levels := {}
	for weapon: String in progress.owned_weapons:
		levels[weapon] = mini(int(progress.level), int(counts.get("", 0)) + int(counts.get(weapon, 0)))
	return levels


func item_wear_level(item_id: String) -> int:
	return int(growth_config.get("equipment_level_by_item", {}).get(item_id, 0))


func needs_wear_level(actor: String, item_id: String, weapon: String) -> bool:
	var level := item_wear_level(item_id)
	return level > 0 and level > int(weapon_wear_levels(actor).get(weapon, 0))


func first_empty_loadout(presets: Dictionary, capacity: int) -> String:
	for index in range(1, capacity + 1):
		if not presets.has(str(index)):
			return str(index)
	return ""


func preferred_loadout(progress: Dictionary, weapon: String) -> String:
	var presets: Dictionary = progress.get("equipment_loadouts", {})
	var preferred: String = progress.get("preferred_loadouts", {}).get(weapon, "")
	if presets.get(preferred, {}).get("weapon_id") == weapon:
		return preferred
	for index in range(1, preset_capacity(progress) + 1):
		if presets.get(str(index), {}).get("weapon_id") == weapon:
			return str(index)
	return ""


func initialize_weapon(actor: String, requested: Variant, allow_extra := false) -> bool:
	if growth.has(actor):
		return false
	var bow: Dictionary = growth_config.get("bow", {})
	var weapon: String = bow.weapon_id if not bow.is_empty() and requested == bow.weapon_id else growth_config.weapon_id
	if allow_extra and requested is String and requested != "W_0004" and growth_config.get("extra_weapons", {}).has(requested):
		weapon = requested
	growth[actor] = {"mastery": {}, "learned": {}, "level": 0, "weapon_id": weapon,
		"owned_weapons": {weapon: true}, "weapons": {}}
	return true


func grant_training_weapons(progress: Dictionary) -> void:
	# 现有本机教学和流派试装共用剑弓训练武器。
	var bow: Dictionary = growth_config.get("bow", {})
	if not bow.is_empty():
		progress.owned_weapons[growth_config.weapon_id] = true
		progress.owned_weapons[bow.weapon_id] = true


func grant_flow_kits(actor: String) -> bool:
	if flow_kits.is_empty():
		return false
	var progress := growth_state(actor)
	if progress.get("flow_kits_granted", false):
		return false
	grant_training_weapons(progress)
	var owned: Dictionary = equipment.get_or_add(actor, {})
	var presets: Dictionary = progress.get_or_add("equipment_loadouts", {})
	for index in flow_kits.size():
		var kit: Dictionary = flow_kits[index]
		var worn := {}
		for row: Array in kit.items:
			equipment_sequence += 1
			var instance := str(equipment_sequence)
			var slot: String = row[1]
			owned[instance] = {"item_id": "I_" + row[0], "slot": slot,
				"label": "%s · %s" % [kit.name, {"head": "头盔", "body": "胸甲", "leg": "腿甲", "hands": "手套"}[slot]],
				"flow_stats": row.slice(2)}
			worn[slot] = instance
		var number := first_empty_loadout(presets, preset_capacity(progress))
		if not number.is_empty() and not growth_config.has("equipment_level_by_item"):
			# 配装可先预存，实际使用仍检查角色已持有的武器。
			presets[number] = {"weapon_id": kit.weapon, "slots": worn, "label": kit.name + "配装"}
	progress.flow_kits_granted = true
	return true


func record_mastery(actor: String, weapon: String, skill: String, cast_rank: int, points := -1) -> bool:
	var progress := growth_state(actor)
	if points < 0:
		points = int(growth_config.mastery_per_hit)
	if skill.is_empty():
		progress.mastery[weapon] = int(progress.mastery.get(weapon, 0)) + points
		return true
	if cast_rank < 1 or cast_rank != int(progress.learned.get(skill, 0)):
		return false
	var next_rank := skill_rank(skill, cast_rank + 1)
	if next_rank.is_empty() or weapon not in skill_rank_weapons(skill, cast_rank + 1, next_rank):
		return false
	if early_guide_enabled and next_rank.get("uses_weapon_mastery", false):
		progress.mastery[weapon] = int(progress.mastery.get(weapon, 0)) + points
	else:
		progress.skill_mastery[skill] = int(progress.skill_mastery.get(skill, 0)) + points
	return true


func award_kill_experience(event: Dictionary) -> void:
	var eligible: Dictionary = contributors.get(event.instance, {})
	# 死亡消耗本实例的参与记录，重发不会再次增加经验。
	contributors.erase(event.instance)
	if growth_config.is_empty():
		return
	var points := int(growth_config.common_xp_per_kill)
	if early_guide_enabled:
		var level := int(event.get("monster_level", 0))
		if level <= 0:
			return
		var rules: Dictionary = growth_config.live_progression
		points = mini(int(rules.kill_points_cap), level * int(rules.kill_points_per_monster_level))
	for actor: String in eligible:
		var progress := growth_state(actor)
		progress.common_xp = int(progress.get("common_xp", 0)) + points
		if early_guide_enabled and eligible[actor] is Dictionary:
			var training: Dictionary = eligible[actor]
			record_mastery(actor, training.weapon, training.skill, training.rank, points)


func weapon_definition(weapon: Variant) -> Dictionary:
	if weapon == growth_config.get("weapon_id"):
		return growth_config
	var bow: Dictionary = growth_config.get("bow", {})
	if weapon == bow.get("weapon_id"):
		return bow
	return growth_config.get("extra_weapons", {}).get(weapon, {})


func equipped_weapon_skill_rank(actor: String, skill: String) -> int:
	if early_guide_enabled and skill == "S_0001":
		return 0
	var progress := growth_state(actor)
	if skill != weapon_definition(progress.weapon_id).get("skill_id"):
		return 0
	return int(progress.learned.get(skill, 0))


func uses_source_stats() -> bool:
	return early_guide_enabled or not flow_kits.is_empty()


func skill_rank_step(weapon: String) -> float:
	if not uses_source_stats():
		return float(growth_config.get("trial", {}).get("rank_ratio_step", 0.0))
	var flow: Dictionary = growth_config.flow
	return float(flow.bow_rank_step if weapon == growth_config.bow.weapon_id else flow.sword_rank_step)


func unlock_weapon(actor: String, message: Dictionary) -> Dictionary:
	var id: Variant = message.get("command_id")
	var weapon: Variant = message.get("weapon_id")
	var definition := weapon_definition(weapon)
	if not is_id(id) or not definition.has("intro_id"):
		return pickup_error(id if is_id(id) else "", "invalid_weapon")
	return run_command(actor, id, ["unlock_weapon", weapon], func():
		var progress := growth_state(actor)
		if progress.weapons.has(weapon):
			return pickup_error(id, "weapon_already_unlocked")
		if not spend_growth_book(actor, definition.intro_id):
			return pickup_error(id, "skill_book_required")
		weapon_wear_levels(actor)
		progress.weapons[weapon] = "book"
		award_growth(progress, weapon)
		return {"type": "S2C_UnlockWeaponResult", "command_id": id, "weapon_id": weapon, "level": progress.level})


func switch_weapon(actor: String, message: Dictionary, blocked: bool) -> Dictionary:
	var id: Variant = message.get("command_id")
	var weapon: Variant = message.get("weapon_id")
	if not is_id(id) or weapon_definition(weapon).is_empty():
		return pickup_error(id if is_id(id) else "", "invalid_weapon")
	var ignore_preset: bool = message.get("ignore_preset", false) == true
	var requested: Variant = message.get("preset_slot", "")
	if not requested is String or (not requested.is_empty() and (not is_id(requested) or ignore_preset)):
		return pickup_error(id, "invalid_equipment_preset_slot")
	var request := ["switch_weapon", weapon, "ignore_preset"] if ignore_preset else ["switch_weapon", weapon]
	if not requested.is_empty():
		request.append(requested)
	return run_command(actor, id, request, func():
		var progress := growth_state(actor)
		if not progress.owned_weapons.has(weapon):
			return pickup_error(id, "weapon_not_owned")
		if progress.weapon_id == weapon and requested.is_empty():
			return pickup_error(id, "weapon_already_equipped")
		if blocked:
			return pickup_error(id, "weapon_switch_busy")
		var chosen: String = "" if ignore_preset else (preferred_loadout(progress, weapon) if requested.is_empty() else requested)
		if growth_config.has("equipment_level_by_item"):
			chosen = preferred_loadout(progress, weapon) if requested.is_empty() else requested
			if chosen.is_empty():
				return pickup_error(id, "equipment_preset_required")
		if not requested.is_empty() and not valid_loadout_slot(progress, requested):
			return pickup_error(id, "invalid_equipment_preset_slot")
		if not chosen.is_empty():
			var entry: Dictionary = progress.get("equipment_loadouts", {}).get(chosen, {})
			if entry.get("weapon_id") != weapon:
				return pickup_error(id, "equipment_preset_unavailable")
			var preset: Dictionary = entry.slots
			for slot: String in preset:
				if not can_preset_equip(actor, slot, preset[slot], weapon):
					return pickup_error(id, "equipment_preset_unavailable")
			slots[actor] = preset.duplicate()
			progress.get_or_add("preferred_loadouts", {})[weapon] = chosen
		progress.weapon_id = weapon
		return {"type": "S2C_SwitchWeaponResult", "command_id": id, "weapon_id": weapon,
			"equipment_preset_applied": not chosen.is_empty(), "preset_slot": chosen})


func save_equipment_preset(actor: String, message: Dictionary) -> Dictionary:
	var id: Variant = message.get("command_id")
	var weapon: Variant = message.get("weapon_id")
	if not is_id(id) or weapon_definition(weapon).is_empty():
		return pickup_error(id if is_id(id) else "", "invalid_weapon")
	var requested: Variant = message.get("preset_slot", "")
	if not requested is String or (not requested.is_empty() and not is_id(requested)):
		return pickup_error(id, "invalid_equipment_preset_slot")
	var request := ["save_equipment_preset", weapon]
	if not requested.is_empty():
		request.append(requested)
	var supplied: Variant = message.get("slots")
	if supplied != null:
		if not supplied is Dictionary or supplied.size() > 24:
			return pickup_error(id, "equipment_preset_unavailable")
		var keys: Array = supplied.keys()
		keys.sort()
		for slot: String in keys:
			if not is_id(supplied[slot]):
				return pickup_error(id, "equipment_preset_unavailable")
			request.append([slot, supplied[slot]])
		request.append("explicit_slots")
	return run_command(actor, id, request, func():
		var progress := growth_state(actor)
		if not progress.owned_weapons.has(weapon):
			return pickup_error(id, "weapon_not_owned")
		if supplied == null and progress.weapon_id != weapon:
			return pickup_error(id, "equipment_preset_weapon_changed")
		var presets: Dictionary = progress.get("equipment_loadouts", {})
		var chosen: String = preferred_loadout(progress, weapon) if requested.is_empty() else requested
		if chosen.is_empty():
			chosen = first_empty_loadout(presets, preset_capacity(progress))
		if not valid_loadout_slot(progress, chosen):
			return pickup_error(id, "invalid_equipment_preset_slot")
		var worn: Dictionary = slots.get(actor, {}) if supplied == null else supplied
		var preset := {}
		for slot: String in worn:
			# 老档可能在弓形态保留剑实例，保存时排除不属于当前形态的主手。
			if not equipment.get(actor, {}).has(worn[slot]):
				return pickup_error(id, "equipment_preset_unavailable")
			if slot == "rweapon" and not weapon_item_matches(actor, worn[slot], weapon):
				if supplied != null:
					return pickup_error(id, "equipment_preset_unavailable")
				continue
			if not can_preset_equip(actor, slot, worn[slot], weapon):
				return pickup_error(id, "equipment_preset_unavailable")
			preset[slot] = worn[slot]
		presets[chosen] = {"weapon_id": weapon, "slots": preset}
		progress.equipment_loadouts = presets
		progress.get_or_add("preferred_loadouts", {})[weapon] = chosen
		return {"type": "S2C_SaveEquipmentPresetResult", "command_id": id,
			"weapon_id": weapon, "item_count": preset.size(), "preset_slot": chosen})


func can_preset_equip(actor: String, slot: String, equipment_id: Variant, weapon: String) -> bool:
	var item: Dictionary = equipment.get(actor, {}).get(equipment_id, {})
	if item.has("source_equipment") and not source_equipment_block_reason(actor, item, weapon).is_empty():
		return false
	return not item.is_empty() and item.slot == slot \
		and (slot != "rweapon" or weapon_item_matches(actor, equipment_id, weapon)) \
		and not needs_wear_level(actor, item.item_id, weapon) \
		and not needs_copper_level(actor, item.item_id)


func valid_loadout_slot(progress: Dictionary, slot: String) -> bool:
	var index := int(slot)
	return str(index) == slot and index >= 1 and index <= preset_capacity(progress)


func weapon_item_matches(actor: String, equipment_id: Variant, weapon: String) -> bool:
	var item: Dictionary = equipment.get(actor, {}).get(equipment_id, {})
	if not copper_route.is_empty() and item.get("item_id") == copper_route.recipe.item_id:
		return weapon == growth_config.weapon_id
	return item.get("weapon_id") == weapon


func needs_copper_level(actor: String, item_id: String) -> bool:
	return not copper_route.is_empty() and item_id == copper_route.recipe.item_id \
		and int(growth_state(actor).level) < int(copper_route.recipe.required_level)


func learn_skill(actor: String, message: Dictionary) -> Dictionary:
	var command_id: Variant = message.get("command_id")
	var skill: Variant = message.get("skill_id")
	var rank: Variant = message.get("rank")
	var definition := {} if early_guide_enabled and skill == "S_0001" else skill_rank(skill, rank)
	if not is_id(command_id) or definition.is_empty():
		return pickup_error(command_id if is_id(command_id) else "", "invalid_skill")
	# 存档 JSON 会将数字读回为浮点数，阶数用稳定字符串组成幂等键。
	return run_command(actor, command_id, ["learn_skill", skill, str(int(rank))], func():
		var progress := growth_state(actor)
		var learned := int(progress.learned.get(skill, 0))
		if learned >= int(rank):
			return pickup_error(command_id, "skill_already_learned")
		if learned + 1 != int(rank):
			return pickup_error(command_id, "skill_previous_rank")
		var weapon: String = definition.weapon_id
		var common := weapon.is_empty()
		var shared: Dictionary = growth_config.get("shared_skill_wear", {})
		if shared.has(skill):
			weapon = progress.weapon_id
			if not progress.owned_weapons.has(weapon) or weapon not in skill_rank_weapons(skill, int(rank), definition):
				return pickup_error(command_id, "skill_weapon_required")
		if not common and (shared.has(skill) or weapon_definition(weapon).has("intro_id")) and not progress.weapons.has(weapon):
			return pickup_error(command_id, "weapon_locked")
		var prerequisite: Dictionary = growth_config.get("source_skill_prerequisites", {}).get(skill, {}).get(str(int(rank)), {})
		if not prerequisite.is_empty() and int(progress.learned.get(prerequisite.skill_id, 0)) < int(prerequisite.rank):
			return pickup_error(command_id, "skill_prerequisite_required")
		if common and int(progress.get("common_xp", 0)) < int(growth_config.common_xp_required):
			return pickup_error(command_id, "skill_common_xp_required")
		var uses_weapon_mastery: bool = learned == 0 or definition.get("uses_weapon_mastery", false)
		var mastery: Dictionary = progress.mastery if uses_weapon_mastery else progress.skill_mastery
		var mastery_key: String = weapon if uses_weapon_mastery else skill
		if not common and int(mastery.get(mastery_key, 0)) < int(definition.mastery_required):
			return pickup_error(command_id, "skill_mastery_required")
		if not spend_growth_book(actor, definition.book_id):
			return pickup_error(command_id, "skill_book_required")
		if common:
			progress.common_xp = int(progress.common_xp) - int(growth_config.common_xp_required)
		else:
			progress.skill_mastery.erase(skill)
		weapon_wear_levels(actor)
		progress.learned[skill] = int(rank)
		award_growth(progress, weapon, not growth_config.get("shared_skill_wear", {}).has(skill))
		return {"type": "S2C_LearnSkillResult", "command_id": command_id, "skill_id": skill,
			"rank": int(rank), "level": progress.level})


func source_skill_learning(actor: String, line: String) -> Dictionary:
	var catalog: Dictionary = growth_config.get("source_growth_catalog", {})
	var entry: Dictionary = catalog.get(line, {})
	if entry.is_empty():
		return {}
	var progress := growth_state(actor)
	var skill: String = entry.skill_id
	var learned := int(progress.learned.get(skill, 0))
	var ranks := {}
	for rank: String in entry.ranks:
		var book: Dictionary = skill_rank(skill, int(rank)) if not skill.is_empty() else {}
		var book_id: String = book.get("book_id", "")
		var sources: Array[Dictionary] = []
		if not book_id.is_empty() and staged_books_enabled:
			if early_guide_enabled and book_id in early_book_pool():
				sources.append(live_book_source(book, "泰雷斯 · 开荒猎区", 0))
				sources.append(live_book_source(book, "泰雷斯 · 苔蜘蛛", 0))
			for pool: Dictionary in growth_config.get("staged_book_sources", {}).values():
				if book_id in pool.books and (not early_guide_enabled or pool.title != "苔蜘蛛"):
					if early_guide_enabled:
						sources.append(live_book_source(book, pool.title, int(pool.min_level)))
					else:
						sources.append({"title": pool.title, "min_level": pool.min_level,
							"available": pool.mode == "guarantee" or float(pool.get("rate", 0)) > 0.0})
		ranks[rank] = {"variants": entry.ranks[rank], "book_id": book_id,
			"owned_books": int(inventories.get(actor, {}).get(book_id, 0)), "sources": sources}
	return {"line": line, "skill_id": skill, "learned": learned, "ranks": ranks}


func apply_live_progression() -> bool:
	var rules: Dictionary = growth_config.get("live_progression", {})
	var mastery := int(rules.get("weapon_mastery_per_rank", 0))
	var common_xp := int(rules.get("common_xp_required", 0))
	if mastery <= 0 or common_xp <= 0 or not rules.get("book_rates", {}).has("white") \
			or int(rules.get("kill_points_per_monster_level", 0)) <= 0 or int(rules.get("kill_points_cap", 0)) <= 0:
		return false
	growth_config.common_xp_required = common_xp
	var definitions: Array = [growth_config, growth_config.get("bow", {})]
	definitions.append_array(growth_config.get("trial", {}).get("ranks", []))
	for ranks: Dictionary in growth_config.get("staged_book_ranks", {}).values():
		definitions.append_array(ranks.values())
	for definition: Dictionary in definitions:
		if definition.has("book_id"):
			# 现有项目书缺少品质时登记白色，品质与技能阶数分别配置。
			definition.get_or_add("book_quality", "white")
			if definition.skill_id != "S_0001":
				live_skill_books[definition.book_id] = definition
		if not String(definition.get("weapon_id", "")).is_empty():
			definition.mastery_required = mastery * int(definition.get("rank", 1))
	return true


func skill_rank(skill: Variant, rank: Variant) -> Dictionary:
	if rank == 1:
		for definition: Dictionary in [growth_config, growth_config.get("bow", {})]:
			if not definition.is_empty() and skill == definition.skill_id:
				return definition
	for definition: Dictionary in growth_config.get("trial", {}).get("ranks", []):
		if skill == definition.skill_id and rank == definition.rank:
			return definition
	if staged_books_enabled and (rank is int or rank is float) and rank == floorf(rank):
		return growth_config.get("staged_book_ranks", {}).get(skill, {}).get(str(int(rank)), {})
	return {}


func skill_rank_weapons(skill: String, rank: int, definition: Dictionary) -> Array:
	return growth_config.get("shared_skill_wear", {}).get(skill, {}).get(str(rank), [definition.weapon_id])


func award_growth(progress: Dictionary, group: String, count_wear := true) -> void:
	if count_wear:
		var counts: Dictionary = progress.get_or_add("wear_progress", {})
		counts[group] = int(counts.get(group, 0)) + 1
	var level := int(progress.level)
	if trial_for_level(level).is_empty():
		progress.level = level + 1
		if not trial_for_level(int(progress.level)).is_empty():
			progress.erase("trial_state")
	else:
		progress.pending = int(progress.get("pending", 0)) + 1


func trial_for_level(level: int) -> Dictionary:
	var trial: Dictionary = growth_config.get("trial", {})
	return trial.get("breakthroughs", {}).get(str(level), {})


func growth_trial(actor: String, message: Dictionary) -> Dictionary:
	var id: Variant = message.get("command_id")
	var action: Variant = message.get("action")
	var quest: Variant = message.get("quest_id")
	var breakthroughs: Dictionary = growth_config.trial.get("breakthroughs", {})
	if not is_id(id) or action not in ["accept", "breakthrough"] \
			or not breakthroughs.values().any(func(trial): return trial.quest_id == quest):
		return pickup_error(id if is_id(id) else "", "invalid_trial")
	return run_command(actor, id, ["growth_trial", action, quest], func():
		var progress := growth_state(actor)
		if trial_for_level(int(progress.level)).get("quest_id") != quest or int(progress.get("pending", 0)) < 1:
			return pickup_error(id, "trial_progress_required")
		if action == "accept":
			if not progress.get("trial_state", "").is_empty():
				return pickup_error(id, "trial_already_started")
			progress.trial_state = "active"
		else:
			if progress.get("trial_state") != "ready":
				return pickup_error(id, "trial_not_complete")
			progress.trial_state = "completed"
			var current_level := int(progress.level)
			var used := int(progress.pending)
			for boundary: String in breakthroughs:
				var next_level := int(boundary)
				if next_level > current_level:
					used = mini(used, next_level - current_level)
			progress.level = current_level + used
			progress.pending = int(progress.pending) - used
			if not trial_for_level(int(progress.level)).is_empty():
				progress.erase("trial_state")
		return {"type": "S2C_GrowthTrialResult", "command_id": id, "quest_id": quest,
			"level": progress.level, "state": "active" if action == "accept" else "completed"})


func complete_trial(actor: String, instance: String, monster_level := 0) -> void:
	var progress := growth_state(actor)
	if progress.get("trial_state") == "active" and contributors.get(instance, {}).has(actor):
		progress.trial_state = "ready"
	award_kill_experience({"instance": instance, "monster_level": monster_level})


func spend_growth_book(actor: String, item_id: String) -> bool:
	var bag: Dictionary = inventories.get(actor, {})
	var quantity := int(bag.get(item_id, 0))
	if quantity < 1:
		return false
	if quantity == 1:
		bag.erase(item_id)
	else:
		bag[item_id] = quantity - 1
	return true


func book_craft(actor: String, message: Dictionary) -> Dictionary:
	var id: Variant = message.get("command_id")
	var action: Variant = message.get("action")
	var item: Variant = message.get("item_id")
	if not is_id(id) or action not in ["recycle", "compose"] or not item is String:
		return pickup_error(id if is_id(id) else "", "invalid_book_craft")
	var definition := book_definition(item)
	if definition.is_empty() or not growth_config.has("books"):
		return pickup_error(id, "invalid_book_craft")
	if action == "compose" and definition.has("weapon_ids"):
		return pickup_error(id, "book_compose_pending")
	var books: Dictionary = growth_config.books
	return run_command(actor, id, ["book_craft", action, item], func():
		var bag: Dictionary = inventories.get(actor, {}).duplicate()
		var recycling: bool = action == "recycle"
		var inputs: String = item if recycling else books.fragment_id
		var output: String = books.fragment_id if recycling else item
		var cost: int = 1 if recycling else int(books.compose_cost)
		var count := int(bag.get(inputs, 0))
		if count < cost:
			return pickup_error(id, "skill_book_required" if recycling else "book_fragments_required")
		if recycling and count == 1 and int(growth_state(actor).learned.get(definition.skill_id, 0)) < int(definition.rank):
			return pickup_error(id, "book_keep_first_copy")
		if count == cost:
			bag.erase(inputs)
		else:
			bag[inputs] = count - cost
		if not bag.has(output) and bag.size() + equipment.get(actor, {}).size() >= int(workshop.inventory_slots):
			return pickup_error(id, "inventory_full")
		var quantity: int = int(books.recycle_yield) if recycling else 1
		bag[output] = int(bag.get(output, 0)) + quantity
		inventories[actor] = bag
		return {"type": "S2C_SkillBookCraftResult", "command_id": id, "action": action, "item_id": item,
			"output_id": output, "quantity": quantity})


func book_definition(item: String) -> Dictionary:
	if early_guide_enabled:
		return live_skill_books.get(item, {})
	for definition: Dictionary in [growth_config, growth_config.get("bow", {})]:
		if definition.get("book_id") == item:
			return definition.merged({"rank": 1})
	for definition: Dictionary in growth_config.get("trial", {}).get("ranks", []):
		if definition.book_id == item:
			return definition
	if staged_books_enabled:
		for ranks: Dictionary in growth_config.get("staged_book_ranks", {}).values():
			for definition: Dictionary in ranks.values():
				if definition.book_id == item:
					return definition
	return {}


func duplicate_book_reward(actor: String) -> Dictionary:
	if not growth_config.has("books"):
		return {}
	var progress := growth_state(actor)
	for definition: Dictionary in [growth_config, growth_config.bow]:
		if int(progress.learned.get(definition.skill_id, 0)) >= 1:
			return issue_reward(actor, definition.book_id, 1)
	return {}


func apply_combat_event(event: Dictionary) -> Array[Dictionary]:
	var instance: String = event.instance
	if event.type == "hit":
		var actors: Dictionary = contributors.get_or_add(instance, {})
		actors.get_or_add(event.actor, true)
		if not growth_config.is_empty() and not event.get("periodic", false):
			var weapon: String = event.get("weapon_id", growth_config.weapon_id)
			var skill: String = event.get("skill_id", "")
			var rank := int(event.get("skill_rank", 0))
			var trained := record_mastery(event.actor, weapon, skill, rank)
			if early_guide_enabled and trained:
				actors[event.actor] = {"weapon": weapon, "skill": skill, "rank": rank}
		return []
	var rule_key: String = event.type
	if event.type == "death" and elite_objective == "elite_kill" \
			and rules.elite_kill.source_pool == event.get("source_pool"):
		rule_key = elite_objective
	var rule: Dictionary = rules.get(rule_key, {})
	var eligible: Dictionary = contributors.get(instance, {})
	if event.type == "death":
		award_kill_experience(event)
	var source_notices := source_death_rewards(event, eligible)
	source_notices.append_array(staged_death_books(event, eligible))
	if early_guide_enabled:
		return source_notices
	if rule.is_empty() or rule.source_pool != event.get("source_pool") or rule.get("part") != event.get("part"):
		return source_notices
	# 去重键取战斗实体及事件语义。重复投递可能携带不同帧号，不能借此再签一轮。
	var event_key := JSON.stringify([instance, event.type, event.get("part", "")])
	if resolved_events.has(event_key):
		return source_notices
	resolved_events[event_key] = true
	var notices: Array[Dictionary] = source_notices
	for actor: String in eligible:
		mark_tutorial(actor, "kill" if rule_key == "death" else elite_objective)
		notices.append(issue_reward(actor, rule.item_id, randi_range(int(rule.min_quantity), int(rule.max_quantity))))
		if not early_guide_enabled and not growth_config.is_empty() and event.type == "death" and event.source_pool == growth_config.source_pool:
			var progress := growth_state(actor)
			if not progress.learned.has(growth_config.skill_id):
				offer_growth_book(actor, growth_config.book_id, notices)
			var bow: Dictionary = growth_config.get("bow", {})
			if not bow.is_empty():
				if not progress.weapons.has(growth_config.weapon_id):
					offer_growth_book(actor, growth_config.intro_id, notices)
				if not progress.weapons.has(bow.weapon_id):
					offer_growth_book(actor, bow.intro_id, notices)
				if not progress.learned.has(bow.skill_id):
					offer_growth_book(actor, bow.book_id, notices)
			for definition: Dictionary in growth_config.get("trial", {}).get("ranks", []):
				if definition.book_id != growth_config.get("books", {}).get("compose_only_sample") \
					and int(progress.learned.get(definition.skill_id, 0)) < int(definition.rank):
					offer_growth_book(actor, definition.book_id, notices)
			var extra := duplicate_book_reward(actor)
			if not extra.is_empty():
				notices.append(extra)
	return notices


func staged_death_books(event: Dictionary, eligible: Dictionary, roll := -1.0) -> Array[Dictionary]:
	var notices: Array[Dictionary] = []
	if not staged_books_enabled or event.type != "death" or eligible.size() != 1:
		return notices
	var source: String = event.get("source_pool", "")
	var pool: Dictionary = growth_config.get("staged_book_sources", {}).get(source, {})
	if early_guide_enabled and (source == "107003" or event.get("starter_hunt", false)):
		pool = {"min_level": 0, "max_level": 0, "books": early_book_pool(), "mode": "quality"}
	if pool.is_empty():
		return notices
	var actor: String = eligible.keys()[0]
	var progress := growth_state(actor)
	if int(progress.level) < int(pool.min_level) or (int(pool.max_level) > 0 and int(progress.level) > int(pool.max_level)):
		return notices
	var key := JSON.stringify([event.instance, "staged_books"])
	if resolved_events.has(key):
		return notices
	resolved_events[key] = true
	if early_guide_enabled:
		return roll_live_skill_books(actor, progress, pool.books, roll)
	var candidates := []
	for item_id: String in pool.books:
		var book := book_definition(item_id)
		if book.is_empty() or int(progress.learned.get(book.skill_id, 0)) + 1 != int(book.rank):
			continue
		if progress.weapon_id not in skill_rank_weapons(book.skill_id, int(book.rank), book):
			continue
		if inventories.get(actor, {}).has(item_id) or has_pending_item(actor, item_id):
			continue
		candidates.append(item_id)
	if candidates.is_empty():
		return notices
	if pool.mode == "guarantee":
		notices.append(issue_reward(actor, candidates[0], 1))
	elif pool.mode == "random":
		var rate := clampf(float(pool.get("rate", 0.0)), 0.0, 100.0)
		var chance := roll if roll >= 0.0 else randf() * 100.0
		if chance < rate:
			notices.append(issue_reward(actor, candidates.pick_random(), 1))
	return notices


func live_book_rate(book: Dictionary) -> float:
	var category := "common" if String(book.get("weapon_id", "")).is_empty() else "weapon"
	return float(growth_config.live_progression.book_rates.get(book.get("book_quality", "white"), {}).get(category, 0.0))


func live_book_source(book: Dictionary, title: String, min_level: int) -> Dictionary:
	var rate := live_book_rate(book)
	return {"title": title, "min_level": min_level, "available": rate > 0.0,
		"quality": book.get("book_quality", "white"), "rate": rate}


func roll_live_skill_books(actor: String, progress: Dictionary, books: Array, roll: float) -> Array[Dictionary]:
	var weapon_book := ""
	var common_book := ""
	for item_id: String in books:
		if not early_book_eligible(actor, progress, item_id):
			continue
		if weapon_definition(progress.weapon_id).get("intro_id") == item_id:
			# 入门书是武器解锁道具，沿用原供给。
			return [issue_reward(actor, item_id, 1)]
		var book := book_definition(item_id)
		if String(book.weapon_id).is_empty():
			if common_book.is_empty():
				common_book = item_id
		elif weapon_book.is_empty():
			weapon_book = item_id
		if not weapon_book.is_empty() and not common_book.is_empty():
			break
	var chance := roll if roll >= 0.0 else randf() * 100.0
	var limit := 0.0
	for item_id: String in [weapon_book, common_book]:
		if item_id.is_empty():
			continue
		limit += live_book_rate(book_definition(item_id))
		if chance < limit:
			return [issue_reward(actor, item_id, 1)]
	return []


func early_book_pool() -> Array[String]:
	var items: Array[String] = []
	for weapon: Dictionary in [growth_config, growth_config.bow]:
		items.append(weapon.intro_id)
		items.append(weapon.book_id)
	for weapon: Dictionary in growth_config.get("extra_weapons", {}).values():
		if weapon.has("intro_id"):
			items.append(weapon.intro_id)
	for rank: Dictionary in growth_config.trial.ranks:
		items.append(rank.book_id)
	for ranks: Dictionary in growth_config.staged_book_ranks.values():
		for rank: Dictionary in ranks.values():
			items.append(rank.book_id)
	return items


func early_book_eligible(actor: String, progress: Dictionary, item_id: String) -> bool:
	if inventories.get(actor, {}).has(item_id) or has_pending_item(actor, item_id):
		return false
	var weapon: Dictionary = weapon_definition(progress.weapon_id)
	if weapon.get("intro_id") == item_id:
		return not progress.weapons.has(progress.weapon_id)
	var book := book_definition(item_id)
	if book.is_empty() or int(progress.learned.get(book.skill_id, 0)) + 1 != int(book.get("rank", 1)):
		return false
	var rank := int(book.get("rank", 1))
	if not book.weapon_id.is_empty() and progress.weapon_id not in skill_rank_weapons(book.skill_id, rank, book):
		return false
	var prerequisite: Dictionary = growth_config.get("source_skill_prerequisites", {}).get(book.skill_id, {}).get(str(rank), {})
	return prerequisite.is_empty() or int(progress.learned.get(prerequisite.skill_id, 0)) >= int(prerequisite.rank)


func early_book_guide(actor: String) -> Dictionary:
	var progress := growth_state(actor)
	var result := {"book_id": "", "common_book_id": ""}
	for item_id: String in early_book_pool():
		if not early_book_eligible(actor, progress, item_id):
			continue
		if weapon_definition(progress.weapon_id).get("intro_id") == item_id:
			return result.merged({"book_id": item_id, "intro": true}, true)
		var book := book_definition(item_id)
		var common := String(book.weapon_id).is_empty()
		var key := "common_book_id" if common else "book_id"
		if String(result[key]).is_empty():
			result[key] = item_id
			result["common_rate" if common else "weapon_rate"] = live_book_rate(book)
		if result.has_all(["weapon_rate", "common_rate"]):
			break
	return result


func source_death_rewards(event: Dictionary, eligible: Dictionary) -> Array[Dictionary]:
	var notices: Array[Dictionary] = []
	if event.type != "death" or eligible.size() != 1:
		return notices
	var entries: Array = source_supply.get("loot", {}).get(event.get("source_pool", ""), [])
	if entries.is_empty():
		return notices
	var key := JSON.stringify([event.instance, "source_death"])
	if resolved_events.has(key):
		return notices
	resolved_events[key] = true
	var actor: String = eligible.keys()[0]
	for entry: Dictionary in entries:
		if randf() * 100.0 < float(entry.rate):
			notices.append(issue_reward(actor, entry.item_id, randi_range(int(entry.min), int(entry.max))))
	return notices


func offer_growth_book(actor: String, item_id: String, notices: Array[Dictionary]) -> void:
	if inventories.get(actor, {}).has(item_id):
		return
	if not has_pending_item(actor, item_id):
		notices.append(issue_reward(actor, item_id, 1))


func has_pending_item(actor: String, item_id: String) -> bool:
	for reward: Dictionary in rewards.values():
		if reward.owner == actor and reward.notice.item_id == item_id and reward.receipt.is_empty():
			return true
	return false


func issue_reward(actor: String, item_id: String, quantity: int) -> Dictionary:
	sequence += 1
	var reward_id := str(sequence)
	var notice := {"type": "S2C_RewardAvailable", "reward_id": reward_id, "item_id": item_id, "quantity": quantity}
	rewards[reward_id] = {"owner": actor, "notice": notice, "receipt": {}}
	return {"owner": actor, "notice": notice}


func pickup(actor: String, command_id: Variant, reward_id: Variant) -> Dictionary:
	var valid_command := is_id(command_id)
	if not valid_command or not is_id(reward_id):
		return pickup_error(command_id if valid_command else "", "invalid_pickup")
	var history: Dictionary = commands.get_or_add(actor, {})
	var request := ["pickup", reward_id]
	if history.has(command_id):
		var command: Dictionary = history[command_id]
		if command.request != request:
			return pickup_error(command_id, "command_conflict")
		if command.result.get("code") != "inventory_full":
			return command.result
	var reward: Dictionary = rewards.get(reward_id, {})
	var result: Dictionary
	if reward.is_empty() or reward.owner != actor or (reward.receipt.is_empty() and is_retired_reward(reward.notice.item_id)):
		result = pickup_error(command_id, "reward_unavailable")
	else:
		if reward.receipt.is_empty():
			var inventory: Dictionary = inventories.get_or_add(actor, {})
			var notice: Dictionary = reward.notice
			var source_item: Dictionary = source_supply.get("equipment", {}).get(notice.item_id, {})
			var quantity := int(notice.quantity)
			var extra_slots := quantity if not source_item.is_empty() else int(not inventory.has(notice.item_id))
			if workshop.has("inventory_slots") \
					and inventory.size() + equipment.get(actor, {}).size() + extra_slots > int(workshop.inventory_slots):
				result = pickup_error(command_id, "inventory_full")
				history[command_id] = {"request": request, "result": result}
				return result
			var total := int(inventory.get(notice.item_id, 0)) + quantity
			# 同一进程内顺序执行，先更新背包再保存领取结果，中间不让出控制权。
			if source_item.is_empty():
				inventory[notice.item_id] = total
			else:
				var owned: Dictionary = equipment.get_or_add(actor, {})
				for index in quantity:
					add_source_equipment(owned, source_item)
				total = 0
			if workshop.has("recipe") and tutorials.has(actor):
				var progress: Dictionary = tutorials[actor]
				progress.picked[notice.item_id] = true
				if workshop.recipe.materials.keys().all(func(item_id): return progress.picked.has(item_id)):
					mark_tutorial(actor, "pickup")
			reward.receipt = {"type": "S2C_AssetGranted", "reward_id": reward_id, "item_id": notice.item_id,
				"quantity": notice.quantity, "inventory_total": total}
		result = reward.receipt.duplicate()
		result.command_id = command_id
	history[command_id] = {"request": request, "result": result}
	return result


func pending_rewards(actor: String) -> Array[Dictionary]:
	var notices: Array[Dictionary] = []
	for reward: Dictionary in rewards.values():
		if reward.owner == actor and reward.receipt.is_empty() and not is_retired_reward(reward.notice.item_id):
			notices.append(reward.notice)
	return notices


func is_retired_reward(item: String) -> bool:
	return early_guide_enabled and item in ["I_90000001", "I_90000005", "I_90000006", "I_90000007",
		"I_90000014", REGIONAL_ITEM_ID]


func lookup_recipe(npc_id: Variant, recipe_id: Variant, nearby: bool) -> Dictionary:
	var recipe: Dictionary = workshop.recipe
	if not npc_id is String or not recipe_id is String:
		return pickup_error("", "recipe_unavailable")
	if not copper_route.is_empty() and recipe_id == copper_route.recipe.recipe_id:
		recipe = copper_route.recipe
	if early_guide_enabled or npc_id != recipe.npc_id or recipe_id != recipe.recipe_id:
		var candidate: Dictionary = source_supply.get("recipes", {}).get(recipe_id, {})
		if early_guide_enabled and candidate.is_empty():
			candidate = source_supply.get("project_recipes", {}).get(recipe_id, {})
		if candidate.is_empty() or not candidate.npcs.any(func(binding): return binding.npc_id == npc_id):
			return pickup_error("", "recipe_unavailable")
		if not candidate.blocked.is_empty():
			return pickup_error("", candidate.blocked)
		if early_guide_enabled and candidate.get("craft_condition_pending", true):
			return pickup_error("", "recipe_condition_required")
		recipe = candidate
	if not nearby:
		return pickup_error("", "npc_out_of_range")
	var response := recipe.duplicate(true)
	response.erase("source_fields")
	response.erase("npcs")
	response.erase("blocked")
	response.npc_id = npc_id
	response.type = "S2C_Recipe"
	if early_guide_enabled:
		response.required_level = int(recipe.craft_level)
		response.material_sources = recipe_material_sources(recipe.materials)
	return response


func recipe_material_sources(materials: Dictionary) -> Dictionary:
	var result := {}
	for item: String in materials:
		var active: Array[String] = []
		var total: Array = source_supply.material_sources.get(item, [])
		for pool: String in total:
			if guide_sources.has(pool) and guide_sources[pool] not in active:
				active.append(guide_sources[pool])
		result[item] = {"active": active, "source_count": total.size()}
	return result


func early_craft_stages(smiths: Array) -> Dictionary:
	var stages := {}
	for level: int in [10, 20, 30]:
		stages[str(level)] = {"armor": {}, "weapons": {}}
	for recipe: Dictionary in source_supply.recipes.values() + source_supply.get("project_recipes", {}).values():
		var item: Dictionary = source_supply.equipment.get(recipe.item_id, {})
		if recipe.blocked != "" or recipe.craft_condition_pending or item.is_empty() or item.sex not in ["all", ""]:
			continue
		if item.condition not in ["", "0"]:
			var conditions: Array = source_supply.conditions.get(item.condition, [])
			if conditions.is_empty() or conditions.any(func(condition):
				return condition.get("type") != "level" or not String(condition.get("param1", "")).is_valid_int()):
				continue
		if item.source_fields.get("tier", "").to_lower() != "common" or int(recipe.quantity) != 1:
			continue
		var slot: String = recipe.slot
		var weapon: String = item.weapon_id
		var armor: String = item.source_fields.get("armor_type", "")
		if (slot != "rweapon" or weapon.is_empty()) and (slot not in ["head", "body", "leg", "hands", "feet"]
				or armor not in ["cloth", "light", "medium", "heavy"]):
			continue
		var required := maxi(int(recipe.wear_level), int(recipe.craft_level))
		if required > 30:
			continue
		var npc := ""
		for binding: Dictionary in recipe.npcs:
			if binding.field == "3" and binding.npc_id in smiths:
				npc = binding.npc_id
				break
		if npc.is_empty():
			continue
		var sources := recipe_material_sources(recipe.materials)
		if sources.values().any(func(source): return source.active.is_empty()):
			continue
		var entry := {"recipe_id": recipe.recipe_id, "item_id": recipe.item_id, "npc_id": npc,
			"level": required, "gold": int(recipe.cost_gold), "materials": recipe.materials, "sources": sources}
		for stage: String in stages:
			if required > int(stage):
				continue
			var groups: Dictionary = stages[stage].armor if slot != "rweapon" else stages[stage].weapons
			var group: Dictionary = groups.get_or_add(armor if slot != "rweapon" else weapon, {})
			var previous: Dictionary = group.get(slot, {})
			if previous.is_empty() or required > int(previous.level) or (required == int(previous.level)
					and (entry.gold < previous.gold or (entry.gold == previous.gold and entry.recipe_id < previous.recipe_id))):
				group[slot] = entry
	return stages


func source_recipe_choices(npc_id: String, actor := "") -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	var weapon: String = growth_state(actor).weapon_id if early_guide_enabled else ""
	var recipes: Array = source_supply.get("recipes", {}).values()
	if early_guide_enabled:
		recipes.append_array(source_supply.get("project_recipes", {}).values())
	for recipe: Dictionary in recipes:
		if not recipe.blocked.is_empty() or not recipe.npcs.any(func(binding): return binding.npc_id == npc_id):
			continue
		if not early_guide_enabled:
			choices.append({"recipe_id": recipe.recipe_id, "item_id": recipe.item_id})
			continue
		var item: Dictionary = source_supply.equipment.get(recipe.item_id, {})
		if item.is_empty() or recipe.craft_condition_pending or maxi(int(recipe.wear_level), int(recipe.craft_level)) > 30:
			continue
		if recipe.slot == "rweapon" and weapon != item.get("weapon_id", ""):
			continue
		var local := not recipe_material_sources(recipe.materials).values().any(func(source): return source.active.is_empty())
		choices.append({"recipe_id": recipe.recipe_id, "item_id": recipe.item_id,
			"wear_level": recipe.wear_level, "local_materials": local})
	if early_guide_enabled:
		choices.sort_custom(func(a, b):
			return a.recipe_id < b.recipe_id if a.wear_level == b.wear_level else a.wear_level < b.wear_level)
	return choices


func sell_material(actor: String, message: Dictionary, nearby: bool) -> Dictionary:
	var id: Variant = message.get("command_id")
	var item: Variant = message.get("item_id")
	var all_items: Variant = message.get("all")
	if not is_id(id) or not item is String or item.length() != 10 or not all_items is bool:
		return pickup_error(id if is_id(id) else "", "invalid_sale")
	return run_command(actor, id, ["sell_material", item, all_items], func():
		if not nearby:
			return pickup_error(id, "npc_out_of_range")
		var price := int(source_supply.get("sale_prices", {}).get(item, 0))
		var bag: Dictionary = inventories.get(actor, {})
		var count := int(bag.get(item, 0))
		if price <= 0 or count <= 0:
			return pickup_error(id, "material_sale_unavailable")
		var quantity := count if all_items else 1
		if count == quantity:
			bag.erase(item)
		else:
			bag[item] = count - quantity
		var balance := int(gold.get(actor, workshop.start_gold)) + price * quantity
		gold[actor] = balance
		return {"type": "S2C_MaterialSale", "command_id": id, "item_id": item, "quantity": quantity,
			"proceeds": price * quantity, "gold": balance})


func craft(actor: String, message: Dictionary, nearby: bool) -> Dictionary:
	var command_id: Variant = message.get("command_id")
	if not is_id(command_id):
		return pickup_error("", "invalid_craft")
	var version: Variant = message.get("recipe_version")
	if not (version is int or version is float) or version < 1 or version != floorf(version):
		return pickup_error(command_id, "invalid_craft")
	var request := ["craft", message.get("npc_id"), message.get("recipe_id"), version]
	var history: Dictionary = commands.get_or_add(actor, {})
	if history.has(command_id):
		var previous: Dictionary = history[command_id]
		return previous.result if previous.request == request else pickup_error(command_id, "command_conflict")
	var result := lookup_recipe(request[1], request[2], nearby)
	if result.type == "S2C_Error":
		result.command_id = command_id
	elif version != result.recipe_version:
		result = pickup_error(command_id, "recipe_unavailable")
	else:
		result = commit_craft(actor, command_id, result)
	history[command_id] = {"request": request, "result": result}
	return result


func commit_craft(actor: String, command_id: String, recipe: Dictionary) -> Dictionary:
	if recipe.has("required_level") and int(growth_state(actor).level) < int(recipe.required_level):
		return pickup_error(command_id, "craft_level_required")
	var remaining: Dictionary = inventories.get(actor, {}).duplicate()
	for item_id: String in recipe.materials:
		var count := int(remaining.get(item_id, 0)) - int(recipe.materials[item_id])
		if count < 0:
			return pickup_error(command_id, "insufficient_materials")
		if count == 0:
			remaining.erase(item_id)
		else:
			remaining[item_id] = count
	var balance := int(gold.get(actor, workshop.start_gold)) - int(recipe.cost_gold)
	if balance < 0:
		return pickup_error(command_id, "insufficient_gold")
	var owned: Dictionary = equipment.get(actor, {})
	var quantity := int(recipe.get("quantity", 1))
	var source_item: Dictionary = source_supply.get("equipment", {}).get(recipe.item_id, {})
	# 原样板配方沿用原成品。普通原配方可产出装备实例或堆叠物品。
	var stackable := recipe.has("quantity") and source_item.is_empty()
	var extra_slots := int(not remaining.has(recipe.item_id)) if stackable else quantity
	if remaining.size() + owned.size() + extra_slots > int(workshop.inventory_slots):
		return pickup_error(command_id, "inventory_full")
	# 全部验证通过后同时提交金币、材料和装备，客户端只提交制作意图。
	var equipment_id := ""
	if stackable:
		remaining[recipe.item_id] = int(remaining.get(recipe.item_id, 0)) + quantity
	else:
		var definition := source_item if recipe.has("quantity") else {"item_id": recipe.item_id, "slot": recipe.slot}
		for index in quantity:
			equipment_id = add_source_equipment(owned, definition)
	equipment[actor] = owned
	inventories[actor] = remaining
	gold[actor] = balance
	if recipe.item_id == workshop.recipe.item_id:
		mark_tutorial(actor, "craft")
	return {"type": "S2C_CraftResult", "command_id": command_id, "equipment_id": equipment_id,
		"item_id": recipe.item_id, "gold": balance, "inventory": remaining.duplicate()}


func add_source_equipment(owned: Dictionary, definition: Dictionary) -> String:
	equipment_sequence += 1
	var equipment_id := str(equipment_sequence)
	var item := definition.duplicate()
	item.erase("source_fields")
	owned[equipment_id] = item
	return equipment_id


func equip_item(actor: String, message: Dictionary) -> Dictionary:
	var command_id: Variant = message.get("command_id")
	var equipment_id: Variant = message.get("equipment_id")
	if not is_id(command_id) or not is_id(equipment_id):
		return pickup_error(command_id if is_id(command_id) else "", "invalid_equip")
	var unequip: bool = message.get("unequip", false) == true
	return run_command(actor, command_id, ["unequip" if unequip else "equip", equipment_id], func():
		var item: Dictionary = equipment.get(actor, {}).get(equipment_id, {})
		if item.is_empty():
			return pickup_error(command_id, "equipment_unavailable")
		var worn: Dictionary = slots.get_or_add(actor, {})
		if unequip:
			if worn.get(item.slot) != equipment_id:
				return pickup_error(command_id, "equipment_unavailable")
			worn.erase(item.slot)
		else:
			var source_error := source_equipment_block_reason(actor, item, growth_state(actor).weapon_id) if item.has("source_equipment") else ""
			if not source_error.is_empty():
				return pickup_error(command_id, source_error)
			if needs_copper_level(actor, item.item_id):
				return pickup_error(command_id, "craft_level_required")
			if item_wear_level(item.item_id) > 0 and needs_wear_level(actor, item.item_id, growth_state(actor).weapon_id):
				return pickup_error(command_id, "equipment_wear_level_required")
			worn[item.slot] = equipment_id
			if item.item_id == workshop.recipe.item_id:
				mark_tutorial(actor, "equip")
		return {"type": "S2C_EquipResult", "command_id": command_id, "equipment_id": equipment_id,
			"item_id": item.item_id, "slot": item.slot, "stats": stats_for(actor)})


func source_equipment_block_reason(actor: String, item: Dictionary, weapon: String) -> String:
	if item.slot in ["", "none"] or item.sex not in ["all", ""]:
		return "equipment_source_condition_required"
	if item.slot == "rweapon" and item.weapon_id != weapon:
		return "equipment_weapon_required"
	var condition: String = item.condition
	if condition not in ["", "0"]:
		var conditions: Array = source_supply.get("conditions", {}).get(condition, [])
		if conditions.is_empty() or conditions.any(func(entry): return entry.get("type") != "level"):
			return "equipment_source_condition_required"
		if needs_wear_level(actor, item.item_id, weapon):
			return "equipment_wear_level_required"
	return ""


func socket_equipment_gem(actor: String, message: Dictionary) -> Dictionary:
	var id: Variant = message.get("command_id")
	var instance: Variant = message.get("equipment_id")
	var item_id: Variant = message.get("gem_item_id")
	if not is_id(id) or not is_id(instance) or not item_id is String:
		return pickup_error(id if is_id(id) else "", "invalid_gem_socket")
	return run_command(actor, id, ["socket_equipment_gem", instance, item_id], func():
		var item: Dictionary = equipment.get(actor, {}).get(instance, {})
		var flow: Dictionary = growth_config.get("flow", {})
		var upgrade: Dictionary = flow.get("equipment_upgrade", {})
		var target: Dictionary = upgrade.get("targets", {}).get(item.get("item_id", ""), {})
		var gem_id: String = item_id.trim_prefix("I_")
		var gem: Dictionary = flow.get("equipment_effects", {}).get("gems", {}).get(gem_id, {})
		if item.is_empty():
			return pickup_error(id, "equipment_unavailable")
		if target.is_empty() or gem.get("item_id") != item_id or int(gem.fields.EnchantRate) != 100:
			return pickup_error(id, "gem_socket_unsupported")
		if not String(item.get("source_gem_id", "")).is_empty():
			return pickup_error(id, "gem_socket_occupied")
		if target.weapon not in gem.fields.EnchantAllowWeapons.split(",") or target.sockets.split(",")[0] != gem.fields.EnchantCategory:
			return pickup_error(id, "gem_socket_incompatible")
		var agent: String = upgrade.agent_item_id
		var bag: Dictionary = inventories.get(actor, {})
		if int(bag.get(item_id, 0)) < 1 or int(bag.get(agent, 0)) < 1:
			return pickup_error(id, "gem_material_required")
		spend_growth_book(actor, item_id)
		spend_growth_book(actor, agent)
		item.source_gem_id = gem_id
		item.source_weapon_form = target.weapon
		item.source_sockets = target.sockets
		return {"type": "S2C_GemSocketResult", "command_id": id, "equipment_id": instance, "gem_item_id": item_id})


func equipment_grade_fields(item: Dictionary) -> Dictionary:
	if not item.has("source_enchant_grade"):
		return {}
	var profile: Dictionary = growth_config.get("flow", {}).get("equipment_upgrade", {})
	return profile.get("grades", {}).get(item.get("item_id", ""), {}).get(str(int(item.source_enchant_grade)), {})


# 复现同包客户端的下一档预览，原表价目与参数仅供查询。
func preview_elemental_enchant(tier: String, current_element: String, current_grade: int, stone_source_id: String) -> Dictionary:
	var profile: Dictionary = growth_config.get("flow", {}).get("equipment_upgrade", {}).get("elemental_preview", {})
	var stones: Dictionary = profile.get("stones", {})
	var grades: Dictionary = profile.get("tiers", {}).get(tier, {})
	var element: String = stones.get(stone_source_id, "")
	if element.is_empty() or grades.is_empty():
		return {}
	if current_grade < 0 or (current_grade == 0 and not current_element.is_empty()):
		return {}
	if current_grade > 0 and (current_element not in stones.values() or not grades.has(str(current_grade))):
		return {}
	var next_grade := current_grade + 1 if current_element == element else 1
	var fields: Dictionary = grades.get(str(next_grade), {})
	if fields.is_empty():
		return {}
	return {"element": element, "grade": next_grade, "source_fields": fields.duplicate()}


func stats_for(actor: String, now_ms := -1) -> Dictionary:
	var stats: Dictionary = workshop.base_stats.duplicate()
	if not growth_config.is_empty():
		var progress := growth_state(actor)
		if not uses_source_stats():
			stats.attack += int(progress.level) * int(growth_config.attack_bonus)
		var trial: Dictionary = growth_config.get("trial", {})
		if not trial.is_empty():
			if not uses_source_stats() and progress.level >= 11:
				stats.attack += int(trial.attack_bonus) - int(growth_config.attack_bonus)
			if not uses_source_stats():
				stats.defense += int(progress.learned.get(trial.passive_id, 0)) * int(trial.passive_defense)
	var worn: Dictionary = slots.get(actor, {})
	var owned: Dictionary = equipment.get(actor, {})
	var plate: Dictionary = workshop.get("recipe", {})
	var hands: Dictionary = owned.get(worn.get(plate.get("slot", ""), ""), {})
	if not plate.is_empty() and hands.get("item_id") == plate.item_id and not hands.get("source_equipment", false):
		for key: String in workshop.equipment_stats:
			stats[key] += workshop.equipment_stats[key]
	var weapon: Dictionary = owned.get(worn.get("rweapon", ""), {})
	if not copper_route.is_empty() and weapon.get("item_id") == copper_route.recipe.item_id and not weapon.get("source_equipment", false) \
			and growth_state(actor).weapon_id == growth_config.weapon_id:
		stats.attack += int(copper_route.attack_increase)
	if uses_source_stats():
		apply_flow_stats(stats, growth_state(actor), worn, owned, now_ms)
	return stats


func apply_flow_stats(stats: Dictionary, progress: Dictionary, worn: Dictionary, owned: Dictionary, now_ms: int) -> void:
	var level := maxi(0, int(progress.level))
	var flow: Dictionary = growth_config.flow
	# 旧配置沿用同值默认，成长按总重派生，避免换武器或载入时重复计入。
	var base := int(flow.get("attribute_base", 50)) + maxi(0, level - int(flow.get("first_attribute_level", 2)) + 1) * int(flow.get("attribute_per_level", 1))
	var totals := [base, base, base, base, 0, 0]
	var energy_from_equipment := 0
	var magic_armor := 0
	var resists := {"FR": 0, "CR": 0, "LR": 0, "PR": 0, "HR": 0, "UR": 0}
	var resource_modifiers := {}
	var effect_stats := equipment_effect_stats(progress, worn, owned, now_ms)
	for instance: String in worn.values():
		var item: Dictionary = owned.get(instance, {})
		var modifiers: Array = item.get("flow_stats", [])
		var grade := equipment_grade_fields(item)
		if not grade.is_empty():
			modifiers = [int(grade.get("ModSTR", 0)), int(grade.get("ModDEX", 0)), int(grade.get("ModINT", 0)),
				int(grade.get("ModCON", 0)), int(grade.get("ModHPMax", 0)), int(grade.get("AP", 0)), int(grade.get("ModENMax", 0))]
		for index in mini(modifiers.size(), totals.size()):
			totals[index] += int(modifiers[index])
		energy_from_equipment += int(modifiers[6]) if modifiers.size() > 6 else int(
			flow.get("energy_by_item", {}).get(item.get("item_id", ""), 0))
		magic_armor += int(grade.get("MagicAP", item.get("magic_armor_points",
			flow.get("magic_armor_by_item", {}).get(item.get("item_id", ""), 0))))
		for code: String in resists:
			resists[code] += int(item.get("resists", {}).get(code, 0))
		var resource_fields: Dictionary = item.get("resource_modifiers",
			flow.get("resource_modifiers_by_item", {}).get(item.get("item_id", ""), {}))
		for field: String in resource_fields:
			resource_modifiers[field] = float(resource_modifiers.get(field, 0.0)) + float(resource_fields[field])
	totals[0] += int(effect_stats.get("ModSTR", 0))
	totals[1] = int(float(totals[1]) * (1.0 + float(effect_stats.get("ModDEXRate", 0.0))))
	var offense := float(totals[0])
	if progress.weapon_id == growth_config.bow.weapon_id:
		offense = (offense + float(totals[1])) * 0.5
	# 以默认四维时的输出为试玩基准，保留同源公式的相对差异。
	var extra: Dictionary = growth_config.get("extra_weapons", {}).get(progress.weapon_id, {})
	var base_attack := float(stats.attack) if extra.is_empty() else (float(extra.physical_min) + float(extra.physical_max)) * 0.5
	var weapon_item: Dictionary = owned.get(worn.get("rweapon", ""), {})
	if weapon_item.is_empty() and early_guide_enabled and progress.weapon_id == growth_config.bow.weapon_id:
		# 指引开局的训练弓沿用原训练武器伤害，与三把进阶弓共用装备计算。
		weapon_item = source_supply.get("equipment", {}).get("I_00000006", {})
	if weapon_item.get("source_equipment", false):
		base_attack = (float(weapon_item.physical_min) + float(weapon_item.physical_max)) * 0.5
	stats.attack = snappedf(base_attack * attack_attribute_factor(offense) / 0.9, 0.01)
	stats.strength = totals[0]
	stats.dexterity = totals[1]
	stats.intelligence = totals[2]
	stats.constitution = totals[3]
	stats.armor_points = int(totals[5] * (1.0 + float(effect_stats.get("APRate", 0.0))))
	stats.magic_armor_points = int(magic_armor * (1.0 + float(effect_stats.get("MagicAPRate", 0.0))))
	stats.stamina_max = int(100 * (1.0 + float(effect_stats.get("ModSTAMaxAmp", 0.0))))
	stats.equipment_effect_modifiers = effect_stats
	stats.resists = resists
	stats.resource_modifiers = resource_modifiers
	# 参考暴击基础值读取存储四维，装备和 Buff 暴击项另外结算。
	stats.base_physical_critical_percent = floori(base / 2.0) * 0.08
	stats.base_magic_critical_percent = floori(base / 2.0) * 0.05
	if early_guide_enabled and progress.weapon_id == "W_0008":
		var passives: Dictionary = growth_config.get("dual_pierce_passives", {})
		var bonuses := {}
		for skill: String in passives:
			for rank in range(1, int(progress.learned.get(skill, 0)) + 1):
				var fields: Dictionary = passives[skill].get(str(rank), {})
				for field: String in fields:
					bonuses[field] = float(bonuses.get(field, 0.0)) + float(fields[field])
		stats.stamina_max += int(bonuses.get("ModSTAMax", 0))
		stats.dual_physical_reduction = -float(bonuses.get("ModPhysicAtkAmpForMe", 0.0))
		stats.dual_magic_reduction = -float(bonuses.get("ModMagicAtkAmpForMe", 0.0))
		stats.dual_physical_critical_percent = 100.0 * float(bonuses.get("ModCriticalPhysic", 0.0))
		stats.base_physical_critical_percent += stats.dual_physical_critical_percent
		stats.base_magic_critical_percent += 100.0 * float(bonuses.get("ModCriticalMagic", 0.0))
	# 参考 CSBasicAttributeCalculator::CalcMaxEN，等级项沿用原式的 1–60 区间。
	stats.energy_max = 50 + 2 * (clampi(level, 1, 60) - 1) + maxi(int(stats.intelligence) - 20, 0) * 5 + energy_from_equipment
	var magic_factor := attack_attribute_factor(float(stats.intelligence))
	if early_guide_enabled and progress.weapon_id in ["W_0001", "W_0006"]:
		var affinity_ranks: Dictionary = growth_config.get("magic_affinity", {})
		var affinity := 0.0
		for rank in range(1, int(progress.learned.get("S_53700", 0)) + 1):
			affinity += float(affinity_ranks.get(str(rank), 0.0))
		magic_factor *= 1.0 + affinity
	var magic_weapon := weapon_item if not weapon_item.is_empty() else extra
	if magic_weapon.is_empty() and early_guide_enabled and progress.weapon_id == growth_config.weapon_id:
		magic_weapon = source_supply.get("equipment", {}).get("I_00000009", {})
	stats.magic_attack_min = float(magic_weapon.get("magic_min", 0)) * magic_factor
	stats.magic_attack_max = float(magic_weapon.get("magic_max", 0)) * magic_factor
	# 魔躯体质收益已计入逐重生命。这里另外只结算装备体质与生命词条。
	var breakthroughs := 0
	for boundary: String in growth_config.get("trial", {}).get("breakthroughs", {}):
		breakthroughs += int(level > int(boundary))
	stats.hp_max = int(flow.get("hp_base", 300)) + level * int(flow.hp_per_level) + breakthroughs * int(flow.hp_per_breakthrough) \
		+ (totals[3] - base) * 10 + totals[4]
	var trial: Dictionary = growth_config.trial
	var rank := clampi(int(progress.learned.get(trial.passive_id, 0)), 0, 3)
	stats.toughness_physical_reduction = rank * float(flow.toughness_per_rank)
	if stats.has("dual_physical_reduction"):
		stats.toughness_physical_reduction = 1.0 - (1.0 - stats.toughness_physical_reduction) \
			* (1.0 - stats.dual_physical_reduction)


static func attack_attribute_factor(attribute: float) -> float:
	return snappedf((attribute - 50.0) * 0.002 + 0.9, 0.01)


func equipment_effect_stats(progress: Dictionary, worn: Dictionary, owned: Dictionary, now_ms: int) -> Dictionary:
	var config: Dictionary = growth_config.flow.get("equipment_effects", {})
	var item_ids := {}
	for instance: String in worn.values():
		item_ids[owned.get(instance, {}).get("item_id", "")] = true
	var modifiers := {}
	for set_def: Dictionary in config.get("sets", []):
		var count := 0
		for item_id: String in set_def.members:
			count += int(item_ids.has(item_id))
		if count >= int(set_def.count):
			add_effect_modifiers(modifiers, set_def.buff, ["ModDEXRate", "ModSTAMaxAmp", "ModEXPRate", "ModDropItemRate"])
	var gem := equipped_effect_gem(config, worn, owned)
	if not gem.is_empty():
		add_effect_modifiers(modifiers, gem.trigger, ["ModSTR"])
	var timers: Dictionary = progress.get("equipment_effects", {})
	if not timers.is_empty():
		var now := now_ms if now_ms >= 0 else int(Time.get_unix_time_from_system() * 1000)
		for effect_id: String in timers:
			if now < int(timers[effect_id].active_until_ms) and config.get("effects", {}).has(effect_id):
				add_effect_modifiers(modifiers, config.effects[effect_id], ["APRate", "MagicAPRate"])
	return modifiers


func try_equipment_effect(actor: String, event: String, now_ms: int, roll := -1.0) -> String:
	var config: Dictionary = growth_config.get("flow", {}).get("equipment_effects", {})
	var gem := equipped_effect_gem(config, slots.get(actor, {}), equipment.get(actor, {}))
	if gem.is_empty() or event != gem.trigger.TriggeredBuffTiming:
		return ""
	var effect_id: String = gem.trigger.TriggeredBuff
	var timers: Dictionary = growth_state(actor).get_or_add("equipment_effects", {})
	var previous: Dictionary = timers.get(effect_id, {})
	if now_ms < maxi(int(previous.get("active_until_ms", 0)), int(previous.get("ready_at_ms", 0))):
		return ""
	var chance_roll := randf() * 100.0 if roll < 0.0 else roll
	if chance_roll >= float(gem.trigger.TriggeredBuffRate):
		return ""
	timers[effect_id] = {
		"active_until_ms": now_ms + roundi(float(config.effects[effect_id].Duration) * 1000.0),
		"ready_at_ms": now_ms + roundi(float(gem.trigger.TriggeredBuffCooltime) * 1000.0),
	}
	return effect_id


func next_equipment_effect_expiry(actor: String, now_ms: int) -> int:
	var next_expiry := 0
	for timer: Dictionary in growth.get(actor, {}).get("equipment_effects", {}).values():
		var expiry := int(timer.get("active_until_ms", 0))
		if expiry > now_ms and (next_expiry == 0 or expiry < next_expiry):
			next_expiry = expiry
	return next_expiry


func equipped_effect_gem(config: Dictionary, worn: Dictionary, owned: Dictionary) -> Dictionary:
	var weapon: Dictionary = owned.get(worn.get("rweapon", ""), {})
	var gem: Dictionary = config.get("gems", {}).get(weapon.get("source_gem_id", ""), {})
	if gem.is_empty() or gem.fields.EnchantCategory not in weapon.get("source_sockets", "").split(",") \
			or weapon.get("source_weapon_form", "") not in gem.fields.EnchantAllowWeapons.split(","):
		return {}
	return gem


func add_effect_modifiers(values: Dictionary, source: Dictionary, fields: Array[String]) -> void:
	for field: String in fields:
		if source.has(field):
			values[field] = float(values.get(field, 0.0)) + float(source[field])


func sync_swap_health(session: Dictionary, previous_max: int, next_max: int) -> void:
	if not session.has("hp") or previous_max <= 0 or next_max <= 0:
		return
	var hp: int = session.hp
	var ratio := float(session.get("swap_hp_ratio", 1.0))
	if hp != int(session.get("swap_display_hp", -1)):
		ratio = clampf(float(hp) / previous_max, 0.0, 1.0)
	session.swap_hp_ratio = ratio
	session.hp = maxi(1, floori(ratio * next_max)) if hp > 0 else 0
	session.swap_display_hp = session.hp


func gather_copper(actor: String, message: Dictionary, nearby: bool) -> Dictionary:
	var command_id: Variant = message.get("command_id")
	var site: Variant = message.get("site_id")
	if not is_id(command_id) or not site is String:
		return pickup_error("", "invalid_gather")
	return run_command(actor, command_id, ["gather", site], func():
		if not nearby:
			return pickup_error(command_id, "gather_out_of_range")
		var now := Time.get_ticks_msec()
		if now < int(mine_ready_at.get(site, 0)):
			return pickup_error(command_id, "gather_cooling_down")
		var item := "I_00050011"
		var bag: Dictionary = inventories.get_or_add(actor, {})
		if early_guide_enabled:
			var found := {}
			for entry: Dictionary in source_supply.get("loot", {}).get(gather_site_pools.get(site, ""), []):
				if randf() * 100.0 < float(entry.rate):
					found[entry.item_id] = randi_range(int(entry.min), int(entry.max))
			var extra := found.keys().filter(func(id): return not bag.has(id)).size()
			if bag.size() + extra + equipment.get(actor, {}).size() > int(workshop.inventory_slots):
				return pickup_error(command_id, "inventory_full")
			mine_ready_at[site] = now + int(copper_route.recovery_seconds) * 1000
			for id: String in found:
				bag[id] = int(bag.get(id, 0)) + int(found[id])
			return {"type": "S2C_GatherResult", "command_id": command_id, "item_id": item,
				"quantity": found.get(item, 0), "items": found}
		if not bag.has(item) and bag.size() + equipment.get(actor, {}).size() >= int(workshop.inventory_slots):
			return pickup_error(command_id, "inventory_full")
		# 采集点按会话回补，已处理命令的入包结果随资产保存。
		mine_ready_at[site] = now + int(copper_route.recovery_seconds) * 1000
		var amount := 0
		if randf() * 100.0 < float(copper_route.rate):
			amount = randi_range(int(copper_route.minimum), int(copper_route.maximum))
			bag[item] = int(bag.get(item, 0)) + amount
		return {"type": "S2C_GatherResult", "command_id": command_id, "item_id": item, "quantity": amount})


func quest_action(actor: String, message: Dictionary, nearby: bool) -> Dictionary:
	var command_id: Variant = message.get("command_id")
	var quest_id: Variant = message.get("quest_id")
	var action: Variant = message.get("action")
	if early_guide_enabled:
		return pickup_error(command_id if is_id(command_id) else "", "quest_unavailable")
	if not is_id(command_id) or action not in ["accept", "deliver"]:
		return pickup_error(command_id if is_id(command_id) else "", "invalid_quest_action")
	return run_command(actor, command_id, ["quest", quest_id, action], func():
		if quest_id != workshop.tutorial.quest_id:
			return pickup_error(command_id, "quest_unavailable")
		if not nearby:
			return pickup_error(command_id, "quest_out_of_range")
		var quest: Dictionary = tutorials.get(actor, {})
		if action == "accept" and quest.is_empty():
			quest = {"state": "active", "picked": {}, "progress": {"kill": false, elite_objective: false,
				"pickup": false, "craft": false, "equip": false}}
			tutorials[actor] = quest
			if not growth_config.get("bow", {}).is_empty():
				grant_training_weapons(growth_state(actor))
			if staged_books_enabled and not early_guide_enabled:
				offer_starter_books(actor)
			recognize_tutorial_history(actor, quest)
		if action == "deliver" and (quest.is_empty() or quest.progress.values().has(false)):
			return pickup_error(command_id, "quest_incomplete")
		if action == "deliver" and quest.state == "active":
			gold[actor] = int(gold.get(actor, workshop.start_gold)) + int(workshop.tutorial.reward_gold)
			quest.state = "completed"
		return {"type": "S2C_QuestResult", "command_id": command_id, "quest_id": quest_id, "action": action,
			"state": quest.state, "progress": quest.progress.duplicate(), "gold": gold.get(actor, workshop.start_gold)})


func offer_starter_books(actor: String) -> void:
	var progress := growth_state(actor)
	var weapon := weapon_definition(progress.weapon_id)
	var notices: Array[Dictionary] = []
	if weapon.has("intro_id") and not progress.weapons.has(progress.weapon_id):
		offer_growth_book(actor, weapon.intro_id, notices)
	if weapon.has("book_id") and not progress.learned.has(weapon.skill_id):
		offer_growth_book(actor, weapon.book_id, notices)
	var passive_id: String = growth_config.get("trial", {}).get("passive_id", "")
	var passive := skill_rank(passive_id, 1)
	if not passive.is_empty() and not progress.learned.has(passive_id):
		offer_growth_book(actor, passive.book_id, notices)


func regional_quest_action(actor: String, message: Dictionary, nearby: bool) -> Dictionary:
	var command_id: Variant = message.get("command_id")
	var action: Variant = message.get("action")
	if not is_id(command_id) or action not in ["accept", "deliver"]:
		return pickup_error(command_id if is_id(command_id) else "", "invalid_quest_action")
	return run_command(actor, command_id, ["quest", REGIONAL_QUEST_ID, action], func():
		if not nearby:
			return pickup_error(command_id, "quest_out_of_range")
		var progress: String = regional_quests.get(actor, "")
		if action == "accept" and progress.is_empty():
			progress = "active"
		if action == "deliver" and progress != "completed":
			var inventory: Dictionary = inventories.get(actor, {})
			var marks := int(inventory.get(REGIONAL_ITEM_ID, 0))
			if progress != "active" or marks < REGIONAL_ITEM_COUNT:
				return pickup_error(command_id, "quest_incomplete")
			if marks == REGIONAL_ITEM_COUNT:
				inventory.erase(REGIONAL_ITEM_ID)
			else:
				inventory[REGIONAL_ITEM_ID] = marks - REGIONAL_ITEM_COUNT
			progress = "completed"
		regional_quests[actor] = progress
		return {"type": "S2C_QuestResult", "quest_id": REGIONAL_QUEST_ID, "command_id": command_id, "state": progress})


func issue_regional_quest_item(actor: String) -> Dictionary:
	if regional_quests.get(actor) != "active":
		return {}
	var total := int(inventories.get(actor, {}).get(REGIONAL_ITEM_ID, 0))
	for notice: Dictionary in pending_rewards(actor):
		if notice.item_id == REGIONAL_ITEM_ID:
			total += int(notice.quantity)
	return issue_reward(actor, REGIONAL_ITEM_ID, 1) if total < REGIONAL_ITEM_COUNT else {}


func source_quest_state(actor: String) -> String:
	return regional_quests.get("%s/%s" % [source_quest.quest_id, actor], "")


func source_quest_action(actor: String, message: Dictionary, nearby: bool) -> Dictionary:
	var command_id: Variant = message.get("command_id")
	var action: Variant = message.get("action")
	if not is_id(command_id) or action not in ["accept", "deliver"]:
		return pickup_error(command_id if is_id(command_id) else "", "invalid_quest_action")
	return run_command(actor, command_id, ["quest", source_quest.quest_id, action], func():
		if not nearby:
			return pickup_error(command_id, "quest_out_of_range")
		var progress := source_quest_state(actor)
		if action == "accept" and progress.is_empty():
			if int(growth_state(actor).level) < int(source_quest.required_level):
				return pickup_error(command_id, "quest_level_required")
			progress = "active"
		if action == "deliver" and progress != "completed":
			var inventory: Dictionary = inventories.get(actor, {}).duplicate()
			if progress != "active" or not PLAINS_COLLECTION.consume_on_delivery(source_quest.collection, inventory):
				return pickup_error(command_id, "quest_incomplete")
			for item_id: String in source_quest.items:
				inventory[item_id] = int(inventory.get(item_id, 0)) + int(source_quest.items[item_id])
			if inventory.size() + equipment.get(actor, {}).size() > int(workshop.inventory_slots):
				return pickup_error(command_id, "inventory_full")
			inventories[actor] = inventory
			gold[actor] = int(gold.get(actor, workshop.start_gold)) + int(source_quest.reward_gold)
			progress = "completed"
		regional_quests["%s/%s" % [source_quest.quest_id, actor]] = progress
		return {"type": "S2C_QuestResult", "quest_id": source_quest.quest_id, "command_id": command_id,
			"state": progress, "gold": gold.get(actor, workshop.start_gold)})


func issue_source_quest_item(actor: String, roll: float) -> Dictionary:
	var item_id: String = source_quest.item_id
	var pending := 0
	for notice: Dictionary in pending_rewards(actor):
		if notice.item_id == item_id:
			pending += int(notice.quantity)
	var owned := int(inventories.get(actor, {}).get(item_id, 0))
	var quantity := PLAINS_COLLECTION.drop_quantity(source_quest.collection, source_quest_state(actor) == "active",
		true, owned, pending, roll)
	return issue_reward(actor, item_id, quantity) if quantity > 0 else {}


func mark_tutorial(actor: String, objective: String) -> void:
	if tutorials.has(actor) and tutorials[actor].state == "active":
		tutorials[actor].progress[objective] = true


func recognize_tutorial_history(actor: String, quest: Dictionary) -> void:
	# 有些玩家接任务前就试打了怪，复用权威凭证而不是要求重刷已走完的波次。
	for reward: Dictionary in rewards.values():
		if reward.owner != actor:
			continue
		var item_id: String = reward.notice.item_id
		if item_id == rules.death.item_id:
			quest.progress.kill = true
		elif item_id == rules[elite_objective].item_id:
			quest.progress[elite_objective] = true
		if not reward.receipt.is_empty():
			quest.picked[item_id] = true
	quest.progress.pickup = workshop.recipe.materials.keys().all(func(item_id): return quest.picked.has(item_id))
	for item: Dictionary in equipment.get(actor, {}).values():
		if item.item_id == workshop.recipe.item_id:
			quest.progress.craft = true
			break
	var equipped: String = slots.get(actor, {}).get(workshop.recipe.slot, "")
	quest.progress.equip = equipment.get(actor, {}).get(equipped, {}).get("item_id") == workshop.recipe.item_id


func run_command(actor: String, command_id: String, request: Array, apply: Callable) -> Dictionary:
	var history: Dictionary = commands.get_or_add(actor, {})
	if history.has(command_id):
		var previous: Dictionary = history[command_id]
		return previous.result if previous.request == request else pickup_error(command_id, "command_conflict")
	var result: Dictionary = apply.call()
	history[command_id] = {"request": request, "result": result}
	return result


func is_id(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length() > 20 or value.begins_with("0"):
		return false
	for index in range(value.length()):
		var digit: int = value.unicode_at(index)
		if digit < 48 or digit > 57:
			return false
	return value.length() < 20 or value <= "18446744073709551615"


func pickup_error(command_id: String, code: String) -> Dictionary:
	return {"type": "S2C_Error", "command_id": command_id, "code": code}
