extends RefCounted

const COMBAT := preload("res://b2_combat_probe.gd")
const LEVELS := {"partial": 0, "perfect": 1, "absolute": 2}
var profile: Dictionary


func sync_fighter(fighter: Dictionary, rewards: RefCounted, actor: String) -> void:
	var progress: Dictionary = rewards.growth_state(actor)
	var weapon: String = profile.weapon_forms.get(progress.weapon_id, "")
	var worn: Dictionary = rewards.slots.get(actor, {})
	var offhand: Dictionary = rewards.equipment.get(actor, {}).get(worn.get("lweapon"), {})
	var shield: bool = offhand.get("item_id", "") in profile.shield_items
	if weapon != fighter.get("weapon") or shield != fighter.get("shield"):
		end_guard(fighter)
		fighter.erase("counter_until")
	fighter.weapon = weapon
	fighter.shield = shield
	fighter.shield_item_id = offhand.get("item_id", "") if shield else ""
	var learned: Dictionary = progress.learned
	var mastery := int(learned.get(profile.skills.mastery, 0))
	fighter.mastery_rank = int(profile.mastery_ranks[mastery - 1]) if mastery > 0 and mastery <= profile.mastery_ranks.size() else 0
	fighter.has_counter_license = int(learned.get(profile.skills.counter, 0)) > 0
	fighter.bastion_rank = int(learned.get(profile.skills.bastion, 0))


func begin_guard(fighter: Dictionary, weapon: String, shield: bool, tick: int) -> bool:
	if not profile.guard_weapons.has(weapon):
		return false
	fighter.weapon = weapon
	fighter.shield = shield
	fighter.guard_started_tick = tick
	return true


func start_guard(fighter: Dictionary, weapon: String, shield: bool, tick: int) -> String:
	var actions: Dictionary = profile.guard_actions.get(weapon, {})
	if actions.is_empty() or not fighter.combat_stance or fighter.has("guard_started_tick"):
		return ""
	var action: Dictionary = actions.shield if shield else actions.weapon
	if fighter.stamina < action.stamina:
		return ""
	if not begin_guard(fighter, weapon, shield, tick):
		return ""
	fighter.stamina -= int(action.stamina)
	fighter.guard_action = action.source_action_id
	return action.source_action_id


func end_guard(fighter: Dictionary) -> void:
	fighter.erase("guard_started_tick")
	fighter.erase("guard_action")


func cast_bastion(fighter: Dictionary, combat: RefCounted, tick: int) -> String:
	var rank := int(fighter.get("bastion_rank", 0))
	if rank < 1 or rank > profile.bastion_ranks.size():
		return "unlearned"
	var skill: Dictionary = profile.bastion_ranks[rank - 1]
	if fighter.weapon not in skill.weapon_forms:
		return "weapon"
	if not fighter.combat_stance:
		return "stance"
	if tick < int(fighter.get("bastion_ready_tick", 0)):
		return "cooldown"
	if fighter.energy < skill.energy or fighter.stamina < skill.stamina:
		return "resource"
	fighter.energy -= int(skill.energy)
	fighter.stamina -= int(skill.stamina)
	fighter.bastion_buff = skill
	fighter.absolute_guard_until = tick + combat.ticks(skill.duration_seconds)
	fighter.bastion_ready_tick = tick + combat.ticks(skill.cooldown_seconds)
	return "started"


func bastion_damage_factor(fighter: Dictionary, tick: int, damage_type: String) -> float:
	if tick >= int(fighter.get("absolute_guard_until", 0)):
		return 1.0
	var buff: Dictionary = fighter.get("bastion_buff", {})
	return 1.0 + float(buff.get(damage_type + "_taken_amp", 0.0))


func apply_bastion_damage(damage: int, fighter: Dictionary, tick: int, damage_type: String) -> int:
	return roundi(damage * bastion_damage_factor(fighter, tick, damage_type))


func resolve(combat: RefCounted, fighter: Dictionary, attack: Dictionary, incoming: int,
		tick: int, facing_dot: float, roll: float) -> Dictionary:
	var rank: int = fighter.mastery_rank
	var age_ticks := tick - int(fighter.get("guard_started_tick", -1))
	var guarding := fighter.has("guard_started_tick") and age_ticks >= 0
	var shield: bool = fighter.get("shield", false)
	var ap: int = fighter.armor_points
	if guarding and age_ticks <= combat.ticks(2.0):
		ap *= (rank + 1) * (2 if shield else 1)
	var damage := COMBAT.physical_damage_taken(incoming, attack.level, fighter.level, ap,
		float(fighter.get("toughness_physical_reduction", 0.0)))
	var guard_type := ""
	if guarding and facing_dot >= 0.5:
		guard_type = guard_level(fighter, attack, shield, tick, roll)
		if guard_type == "partial":
			damage = int(damage * maxf((0.32 if shield else 0.5) - rank * 0.1, 0.0))
		elif guard_type in ["perfect", "absolute"]:
			damage = 0
	return {"damage": apply_bastion_damage(damage, fighter, tick, "physical"),
		"guard": guard_type, "effective_armor": ap}


func resolve_monster_impact(victim: Dictionary, attack: Dictionary, incoming: int, tick: int,
		direction: Vector2, combat: RefCounted, strike: RefCounted, roll := -1.0) -> Dictionary:
	var fighter: Dictionary = victim.get("guard_fighter", {})
	var guarding: bool = fighter.has("guard_started_tick") and fighter.get("weapon", "") in profile.guard_weapons
	if not guarding and bastion_damage_factor(fighter, tick, "physical") == 1.0:
		return {}
	fighter.armor_points = victim.armor_points
	fighter.level = victim.combat_level
	fighter.toughness_physical_reduction = victim.get("toughness_physical_reduction", 0.0)
	var facing: Vector2 = fighter.get("guard_facing", Vector2.ZERO)
	var outcome := resolve(combat, fighter, attack, incoming, tick, facing.dot(direction),
		randf() * 100.0 if roll < 0.0 else roll)
	if outcome.guard == "absolute":
		strike.on_absolute_guard(fighter, combat, tick)
	if not outcome.guard.is_empty():
		outcome.guard_action_id = fighter.get("guard_action", "")
	return outcome


func guard_level(fighter: Dictionary, attack: Dictionary, shield: bool, tick: int, roll: float) -> String:
	var level := "partial"
	if shield and tick < int(fighter.get("absolute_guard_until", 0)):
		level = "absolute"
	elif shield and not attack.partial_hit and roll < perfect_guard_percent(fighter, attack):
		level = "perfect"
	if LEVELS[level] < LEVELS[attack.crash] or (level == "partial" and attack.perfect_only):
		return ""
	return level


func perfect_guard_percent(fighter: Dictionary, attack: Dictionary) -> float:
	var level := COMBAT.source_level_factor(fighter.level, attack.level)
	var grade_difference := maxi(int(fighter.get("grade", 3)) - 3, 0) - maxi(int(attack.grade) - 3, 0)
	return clampf(snappedf(sqrt(10.0 - level) * 30.0, 0.1) + 10.0
		+ float(fighter.mastery_rank) * 7.0 + grade_difference * 2.5, 0.0, 100.0)
