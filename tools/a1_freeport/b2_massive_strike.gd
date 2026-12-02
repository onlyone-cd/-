extends RefCounted

# 重击的反击资格由权威格挡或原指定命中授予。
var profile: Dictionary


func on_absolute_guard(fighter: Dictionary, combat: RefCounted, tick: int) -> void:
	grant_counter_focus(fighter, combat, tick)


func grant_counter_focus(fighter: Dictionary, combat: RefCounted, tick: int) -> void:
	if fighter.has_counter_license and fighter.weapon in profile.ranks[0].weapon_forms:
		fighter.counter_until = tick + combat.ticks(profile.focus_seconds)


func counter_damage_factor(fighter: Dictionary, weapon: String, skill_id: String, tick: int, magical := false) -> float:
	# 重击进入 Act 即取消反击。普通招式到伤害帧再读当前状态。
	if skill_id == profile.skill_id or weapon not in profile.ranks[0].weapon_forms \
			or weapon != fighter.get("weapon", "") or tick >= int(fighter.get("counter_until", 0)):
		return 1.0
	var buff: Dictionary = profile.get("counter_buff", {})
	return 1.0 + float(buff.get("magic_attack_amp" if magical else "physical_attack_amp", 0.0))


func cast(combat: RefCounted, fighter: Dictionary, actor: String, target: String, aim: Vector2,
		tick: int, weapon_id := "") -> String:
	var rank: int = fighter.learned_rank
	if rank < 1 or rank > profile.ranks.size():
		return "unlearned"
	var skill: Dictionary = profile.ranks[rank - 1]
	if fighter.weapon not in skill.weapon_forms:
		return "weapon"
	if not fighter.combat_stance:
		return "stance"
	if tick < int(fighter.get("ready_at", 0)):
		return "cooldown"
	if tick >= int(fighter.get("counter_until", 0)):
		return "counter"
	if fighter.stamina < skill.stamina:
		return "stamina"
	# 固定靶速度候选按同一倍率缩放命中和动作结束时间。
	var speed := float(fighter.get("attack_speed_factor", 1.0))
	var timing := {"source_action_id": skill.source_action_id, "hit_seconds": skill.hit_seconds / speed,
		"duration_seconds": skill.duration_by_weapon[fighter.weapon] / speed, "hit_capsule": skill.hit_capsule_m}
	var damage: float = fighter.attack * skill.apply_ratio
	var weapon: String = fighter.weapon if weapon_id.is_empty() else weapon_id
	if not combat.start_attack(actor, target, aim, tick, damage, profile.skill_id, weapon, {}, timing, rank):
		return "attack_unavailable"
	# 原招无施法阶段，进入 Act 时消耗一次性反击状态。
	fighter.erase("counter_until")
	fighter.stamina -= int(skill.stamina)
	fighter.ready_at = tick + combat.ticks(skill.cooldown_seconds)
	return "started"
