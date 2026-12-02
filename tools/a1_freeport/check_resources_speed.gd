extends SceneTree

const RECOVERY := preload("res://b2_resource_recovery.gd")
const REWARDS := preload("res://c1_reward_probe.gd")
const COMBAT := preload("res://b2_combat_probe.gd")
const MAGIC := preload("res://b2_magic_probe.gd")
const STRIKE := preload("res://b2_massive_strike.gd")
const ACTOR := "resources"
const MAXIMUMS := {"hp": 300, "energy": 500, "stamina": 100}


func _initialize() -> void:
	var config := read_config("b2_combat_config.json")
	var growth_config := read_config("c1_reward_config.json")
	var resources: Dictionary = config.resources
	var recovery := RECOVERY.new()
	recovery.constants = resources.constants
	var rewards := REWARDS.new()
	rewards.growth_config = growth_config.growth
	rewards.workshop = growth_config.workshop
	rewards.flow_kits = read_config("flow_kits.json").kits
	rewards.growth_state(ACTOR).level = 40
	rewards.growth_state(ACTOR).wear_progress = {growth_config.growth.weapon_id: 40}
	rewards.equipment[ACTOR] = {"1": resources.equipment["64033111"], "2": resources.equipment["64033112"],
		"3": resources.equipment["64043500"], "4": config.magic_probe.equipment["64010309"]}
	var normal := recovery.rates(rewards.stats_for(ACTOR), [])
	var health_helm := rewards.equip_item(ACTOR, {"command_id": "1", "equipment_id": "1"})
	var hp_rates := recovery.rates(health_helm.stats, [])
	var energy_helm := rewards.equip_item(ACTOR, {"command_id": "2", "equipment_id": "2"})
	var boots := rewards.equip_item(ACTOR, {"command_id": "3", "equipment_id": "3"})
	var equipped := recovery.rates(boots.stats, [])
	var combined := recovery.rates(boots.stats, [resources.buffs["2034"], resources.buffs["1552"]])
	var ok: bool = normal.hp == 20 and normal.energy == 60 and normal.stamina == 50 and normal.move_speed_factor == 1.0 \
		and hp_rates.hp == 40 and recovery.rates(energy_helm.stats, []).hp == 20 \
		and equipped.energy == 63 and combined.energy == 44 and combined.stamina == 65 \
		and is_equal_approx(equipped.move_speed_factor, 1.03) and is_equal_approx(combined.move_speed_factor, 1.08) \
		and is_equal_approx(combined.battle_move_speed_factor, 1.05)
	ok = check_recovery(recovery, normal) and ok
	ok = check_speed(config, recovery, rewards, combined) and ok
	print("RESOURCE AND SPEED ", "PASS" if ok else "FAIL",
		" rates=", JSON.stringify({"base": normal, "gear": equipped, "gear_and_buffs": combined}))
	quit(0 if ok else 1)


func check_recovery(recovery: RECOVERY, normal: Dictionary) -> bool:
	var state := {"hp": 100, "energy": 50, "stamina": 5}
	recovery.advance(4.5, state, MAXIMUMS, normal)
	var ok: bool = state.hp == 100 and state.energy == 50 and state.stamina == 5
	recovery.advance(0.5, state, MAXIMUMS, normal)
	ok = state.hp == 120 and state.energy == 110 and state.stamina == 55 and ok
	state = {"hp": 100, "energy": 50, "stamina": 5, "in_combat": true, "guarding": true}
	recovery.advance(20.0, state, MAXIMUMS, normal)
	ok = state.hp == 105 and state.energy == 146 and state.stamina == 5 and ok
	state.guarding = false
	recovery.advance(5.0, state, MAXIMUMS, normal)
	ok = state.stamina == 35 and ok
	state = {"hp": 100, "energy": 50, "stamina": 5, "sitting": true}
	recovery.advance(5.0, state, MAXIMUMS, normal)
	ok = state.hp == 130 and state.energy == 140 and state.stamina == 80 and ok
	recovery.advance(60.0, state, MAXIMUMS, normal)
	ok = state.hp == 300 and state.energy == 500 and state.stamina == 100 and ok
	for blocked: Dictionary in [{"hp": 0, "energy": 0, "stamina": 0},
			{"hp": 1, "energy": 0, "stamina": 0, "disable_regen": true}]:
		var before := blocked.duplicate()
		recovery.advance(10.0, blocked, MAXIMUMS, normal)
		ok = blocked == before and ok
	return ok


func check_speed(config: Dictionary, recovery: RECOVERY, rewards: REWARDS, combined: Dictionary) -> bool:
	var combat := COMBAT.new()
	combat.configure(config)
	var target := combat.spawn("elite", Vector2(0, 4))
	combat.monsters[target].hp = 10000.0
	var spell: Dictionary = config.magic_probe
	var staff: Dictionary = rewards.equip_item(ACTOR, {"command_id": "4", "equipment_id": "4"}).stats
	var caster := {"weapon": "sta", "hp": 200, "energy": 40, "stamina": 50, "in_combat": true,
		"cast_speed_factor": combined.cast_speed_factor}
	var magic := MAGIC.new()
	var ok: bool = magic.cast(combat, spell, staff, caster, ACTOR, target, 4.0, 0) == "started" and caster.energy == 20
	var trace := func(_actor, _target, _reach, height):
		return {"from": Vector3(0, height, 0), "to": Vector3(0, height, 4), "contact": 0}
	var hits: Array[int] = []
	for tick in range(108):
		for event: Dictionary in combat.advance(tick, {ACTOR: Vector2.ZERO}, Callable(), trace):
			if event.type == "hit":
				hits.append(event.tick)
	ok = hits == [78] and ok
	recovery.advance(5.0, caster, MAXIMUMS, combined)
	ok = caster.energy == 37 and caster.stamina == 89 and ok

	var attack_speed: Dictionary = recovery.rates(staff, [config.resources.buffs["1120"]])
	var fighter := {"weapon": "1hs", "learned_rank": 1, "combat_stance": true, "has_counter_license": true,
		"stamina": 60, "attack": 100.0, "attack_speed_factor": attack_speed.attack_speed_factor}
	var strike := STRIKE.new()
	strike.profile = config.massive_strike
	strike.on_absolute_guard(fighter, combat, 120)
	ok = strike.cast(combat, fighter, ACTOR, target, Vector2.DOWN, 120) == "started" and ok
	var contact := func(_actor, _target, _aim, _broken): return 0
	for tick in range(120, 231):
		for event: Dictionary in combat.advance(tick, {ACTOR: Vector2.ZERO}, contact):
			if event.type == "hit":
				hits.append(event.tick)
		if tick == 229:
			ok = combat.attacks.has(ACTOR) and ok
	print("RESOURCE SPEED TIMELINE ", JSON.stringify({"hit_ticks": hits, "energy_after_regen": caster.energy,
		"stamina_after_regen": caster.stamina, "strike_ready_at": fighter.ready_at}))
	return hits == [78, 179] and not combat.attacks.has(ACTOR) and fighter.ready_at == 1020 and ok


func read_config(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://" + name))
