extends RefCounted

# 固定靶法术链路，以武器伤害中值隔离智力与装备词条。
func cast(combat: RefCounted, spell: Dictionary, stats: Dictionary, caster: Dictionary,
		actor: String, target: String, distance: float, tick: int) -> String:
	var weapon: String = caster.weapon
	if weapon not in spell.weapon_forms:
		return "weapon"
	if distance > float(spell.reach):
		return "range"
	if int(caster.energy) < int(spell.energy):
		return "energy"
	if tick < int(caster.get("ready_at", 0)):
		return "cooldown"
	var damage: float = (stats.magic_attack_min + stats.magic_attack_max) * 0.5 * spell.apply_ratio
	var projectile := {"source_action_id": spell.source_action_id, "flight_reach": spell.flight_reach,
		"height": spell.height, "speed": spell.speed}
	# 固定靶速度候选只缩放读条。弹道与 Act 时间保持原定义。
	var cast_seconds: float = spell.cast_seconds / float(caster.get("cast_speed_factor", 1.0))
	var timing := {"source_action_id": spell.source_action_id, "hit_seconds": cast_seconds + spell.release_seconds,
		"duration_seconds": cast_seconds + spell.act_by_weapon[weapon]}
	if not combat.start_attack(actor, target, Vector2.DOWN, tick, damage, spell.skill_id, weapon, projectile, timing, 1):
		return "busy"
	caster.energy -= int(spell.energy)
	caster.ready_at = tick + combat.ticks(cast_seconds + spell.cooldown_seconds)
	return "started"
