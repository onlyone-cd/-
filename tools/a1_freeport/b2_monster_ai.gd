extends RefCounted

# 样板近战范围和追击速度。伤害与前摇来自项目测试数值表。
const ATTACK_RANGE := 2.5
const CHASE_SPEED := 4.0
const LEASH_DISTANCE := 14.0
const COMBAT = preload("res://b2_combat_probe.gd")
var windup_ticks: int
var damage: int
var damage_max := 0
var guard_attack := {}
var guard_impact: Callable
var physical_source_level := 0
var chase_speed := CHASE_SPEED
var spell_speed_factor := 1.0
var ready_tick := 0
var impact_tick := -1
var strike_center := Vector3.ZERO
var strike_facing := Vector3.ZERO
var attack_id := 0
var target_id: String
var home := Vector3.INF
var returning := false
var navigation_map: RID
var navigation_goal := Vector3.INF
var navigation_path := PackedVector3Array()
var navigation_step := 0


func choose_engaged_players(players: Dictionary) -> Dictionary:
	var engaged := {}
	for id: String in players:
		var player: Dictionary = players[id]
		if player.hp > 0 and player.walker.position.distance_to(home) <= LEASH_DISTANCE:
			engaged[id] = player
	return engaged


func return_home(world: Node3D, hunter: CharacterBody3D, tick: int, delta: float, step_height: float) -> Dictionary:
	var offset := home - hunter.position
	var flat := Vector2(offset.x, offset.z)
	if not returning:
		if target_id.is_empty():
			return {}
		impact_tick = -1
		target_id = ""
		returning = true
		navigation_goal = Vector3.INF
		return {"type": "monster_return", "tick": tick, "distance_cm": roundi(flat.length() * 100)}
	if flat.length() > 0.08 or absf(offset.y) > 0.18:
		move_toward_goal(world, hunter, home, delta, step_height)
		return {}
	returning = false
	navigation_goal = Vector3.INF
	return {"type": "monster_home", "tick": tick, "distance_cm": roundi(flat.length() * 100),
		"height_error_cm": roundi(absf(offset.y) * 100)}


func advance(world: Node3D, hunter: CharacterBody3D, players: Dictionary, tick: int, delta: float, step_height: float) -> Dictionary:
	if home.is_finite():
		players = choose_engaged_players(players)
		if returning or players.is_empty():
			return return_home(world, hunter, tick, delta, step_height)
	if players.is_empty():
		impact_tick = -1
		target_id = ""
		return {}
	if impact_tick >= 0:
		if tick < impact_tick:
			return {}
		var victim: Dictionary = players.get(target_id, {})
		var hit := not victim.is_empty() and in_arc(victim.walker.position) \
			and clear_path(world, strike_center, victim.walker.position, hunter.collision_mask)
		var resolved_damage := 0
		var guard_result := {}
		if hit:
			resolved_damage = randi_range(damage, damage_max) if damage_max > damage else damage
			if guard_impact.is_valid() and not guard_attack.is_empty():
				var offset: Vector3 = strike_center - victim.walker.position
				guard_result = guard_impact.call(victim, guard_attack, resolved_damage, tick, Vector2(offset.x, offset.z).normalized())
			if not guard_result.is_empty():
				resolved_damage = int(guard_result.damage)
			elif physical_source_level > 0 and victim.has("armor_points"):
				resolved_damage = COMBAT.physical_damage_taken(resolved_damage, physical_source_level, victim.combat_level,
					victim.armor_points, float(victim.get("toughness_physical_reduction", 0.0)))
			elif victim.has("toughness_physical_reduction"):
				resolved_damage = maxi(1, roundi(resolved_damage * (1.0 - float(victim.toughness_physical_reduction))))
			victim.hp = maxi(0, int(victim.hp) - resolved_damage)
		impact_tick = -1
		ready_tick = tick + windup_ticks
		var result := {"type": "monster_resolve", "attack": attack_id, "target": target_id, "hit": hit,
			"hp": victim.get("hp", 0), "damage": resolved_damage, "tick": tick}
		if not guard_result.get("guard", "").is_empty():
			result.guard = guard_result.guard
			result.guard_action_id = guard_result.get("guard_action_id", "")
		return result
	if not players.has(target_id):
		var closest := INF
		for id: String in players:
			var distance := hunter.position.distance_squared_to(players[id].walker.position)
			if distance < closest:
				closest = distance
				target_id = id
	var target: CharacterBody3D = players[target_id].walker
	var offset := target.position - hunter.position
	var flat := Vector2(offset.x, offset.z)
	if flat.length() > ATTACK_RANGE:
		move_toward_goal(world, hunter, target.position, delta, step_height)
		return {}
	if not clear_path(world, hunter.position, target.position, hunter.collision_mask):
		if navigation_map.is_valid():
			move_toward_goal(world, hunter, target.position, delta, step_height)
		return {}
	if tick < ready_tick:
		return {}
	strike_center = hunter.position
	strike_facing = Vector3(flat.x, 0.0, flat.y).normalized()
	impact_tick = tick + windup_ticks
	attack_id += 1
	return {"type": "monster_windup", "attack": attack_id, "target": target_id,
		"tick": tick, "impact_tick": impact_tick, "center_cm": [roundi(strike_center.x * 100), roundi(strike_center.y * 100), roundi(strike_center.z * 100)],
		"facing": [strike_facing.x, strike_facing.z], "range_cm": roundi(ATTACK_RANGE * 100)}


func in_arc(point: Vector3) -> bool:
	var offset := point - strike_center
	var flat := Vector3(offset.x, 0, offset.z)
	return absf(offset.y) < 1.8 and flat.length() <= ATTACK_RANGE and flat.normalized().dot(strike_facing) >= 0.5


func clear_path(world: Node3D, from: Vector3, to: Vector3, mask: int) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP, to + Vector3.UP, mask)
	return world.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func move_toward_goal(world: Node3D, hunter: CharacterBody3D, goal: Vector3, delta: float, step_height: float) -> void:
	if navigation_map.is_valid():
		if navigation_goal.distance_squared_to(goal) > 0.25:
			navigation_goal = goal
			navigation_path = NavigationServer3D.map_get_path(navigation_map, hunter.position, goal, true)
			navigation_step = 0
		# 中间拐点留少量容差，末端继续向目标靠近至回位容差内。
		while navigation_step < navigation_path.size() - 1:
			var corner := navigation_path[navigation_step] - hunter.position
			if Vector2(corner.x, corner.z).length_squared() > 0.01:
				break
			navigation_step += 1
		if navigation_path.is_empty():
			return
		goal = navigation_path[navigation_step]
	var offset := goal - hunter.position
	var horizontal := Vector2(offset.x, offset.z).limit_length(chase_speed * spell_speed_factor * delta)
	world.move_probe_walker(hunter, horizontal / delta, delta, step_height)
