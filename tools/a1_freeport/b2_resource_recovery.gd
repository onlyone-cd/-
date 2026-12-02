extends RefCounted

const RESOURCE_CODES := {"hp": "HP", "energy": "EN", "stamina": "STA"}
var constants: Dictionary


# 流派面板的已装备词条和当前 Buff 词条以同一原属性名归并。
func rates(stats: Dictionary, buffs: Array[Dictionary]) -> Dictionary:
	var modifiers: Dictionary = stats.resource_modifiers.duplicate()
	for buff: Dictionary in buffs:
		for field: String in buff:
			modifiers[field] = float(modifiers.get(field, 0.0)) + float(buff[field])
	var values := {}
	for resource: String in RESOURCE_CODES:
		var code: String = RESOURCE_CODES[resource]
		var base: float = constants[code + "_REGEN_AMOUNT"]
		var flat := float(modifiers.get("Mod" + code + "Regen", 0.0))
		var amp := float(modifiers.get("Mod" + code + "RegenAmp", 0.0))
		values[resource] = maxi(0, int(snappedf((base + flat) * (1.0 + amp), 0.00001)))
	values.move_speed_factor = 1.0 + float(modifiers.get("ModMoveSpeed", 0.0))
	values.battle_move_speed_factor = 1.0 + float(modifiers.get("ModBattleMoveSpeed", 0.0))
	values.attack_speed_factor = 1.0 + float(modifiers.get("ModAttackSpeed", 0.0))
	values.cast_speed_factor = 1.0 + float(modifiers.get("ModCastSpeed", 0.0))
	return values


func advance(delta: float, state: Dictionary, maximums: Dictionary, values: Dictionary) -> void:
	if state.hp <= 0 or state.get("disable_regen", false):
		return
	var interval: float = constants.REGEN_TICK
	var elapsed := float(state.get("regen_elapsed", 0.0)) + delta
	# 固定步与分段推进在同一恢复边界结算。
	var steps := floori((elapsed + 0.000001) / interval)
	state.regen_elapsed = maxf(0.0, elapsed - steps * interval)
	var fractions: Dictionary = state.get_or_add("regen_fraction", {})
	for step in range(steps):
		for resource: String in RESOURCE_CODES:
			if state[resource] >= maximums[resource] or values[resource] <= 0:
				continue
			if resource == "stamina" and state.get("guarding", false):
				continue
			var amount := float(values[resource])
			if state.get("in_combat", false):
				amount *= float(constants[RESOURCE_CODES[resource] + "_REGEN_RATE_IN_COMBAT"])
			amount += float(fractions.get(resource, 0.0))
			if state.get("sitting", false):
				amount *= float(constants.SITTING_REGEN_RATE)
			var whole := int(amount)
			fractions[resource] = amount - whole
			state[resource] = mini(int(maximums[resource]), int(state[resource]) + whole)
