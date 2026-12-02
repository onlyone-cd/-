extends SceneTree

# 固定靶不死亡。按实际战斗时间轴和技能冷却比较两种技能每个有效命中的累计速度。
const MULTIPLIERS := [1, 10, 100]


func _initialize() -> void:
	var combat_config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://b2_combat_config.json"))
	var reward_config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://c1_reward_config.json"))
	var sword: Dictionary = reward_config.growth
	var bow: Dictionary = sword.bow
	var sword_times := measure(combat_config, reward_config, sword, {})
	var bow_times := measure(combat_config, reward_config, bow, bow)
	if sword_times.size() != MULTIPLIERS.size() or bow_times.size() != MULTIPLIERS.size():
		push_error("固定靶熟练度耗时测试未达到全部门槛")
		quit(1)
		return
	print("MASTERY TIMING PASS ", JSON.stringify({"sword_seconds": sword_times, "burst_seconds": bow_times}))
	quit(0)


func measure(combat_config: Dictionary, reward_config: Dictionary, skill: Dictionary, bow: Dictionary) -> Dictionary:
	var combat = load("res://b2_combat_probe.gd").new()
	combat.configure(combat_config)
	var rewards = load("res://c1_reward_probe.gd").new()
	rewards.growth_config = reward_config.growth
	var actor := "timing"
	rewards.growth_state(actor).learned[skill.skill_id] = 1
	var target: String = combat.spawn("normal", Vector2(0, 2))
	combat.monsters[target].hp = 1_000_000_000.0
	var pose := {actor: Vector2.ZERO}
	var ready_tick := 0
	var result := {}
	for tick in range(250_000):
		if tick >= ready_tick and combat.start_attack(actor, target, Vector2.DOWN, tick, 1.0, skill.skill_id, skill.weapon_id, bow, {}, 1):
			ready_tick = tick + combat.ticks(skill.cooldown_seconds)
		for event: Dictionary in combat.advance(tick, pose, hit_sword, hit_arrow):
			if event.type != "hit":
				continue
			rewards.apply_combat_event(event)
			var points: int = rewards.growth_state(actor).skill_mastery[skill.skill_id]
			for multiplier: int in MULTIPLIERS:
				var threshold := int(skill.mastery_required) * multiplier
				if points >= threshold and not result.has(str(threshold)):
					result[str(threshold)] = float(tick) / Engine.physics_ticks_per_second
			if result.size() == MULTIPLIERS.size():
				return result
	return result


func hit_sword(_actor: String, _target: String, _aim: Vector2, _broken: bool) -> int:
	return 0


func hit_arrow(_actor: String, _target: String, _reach: float) -> Dictionary:
	return {"from": Vector3.ZERO, "to": Vector3(0, 0, 8), "contact": 0}
