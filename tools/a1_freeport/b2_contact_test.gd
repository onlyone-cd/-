extends Node3D

const Combat = preload("res://b2_combat_probe.gd")
const HitVolumes = preload("res://b2_hit_volumes.gd")


func run(map_mask: int) -> bool:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://b2_combat_config.json"))
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var outside := Vector3(1.5625, 26, -17)
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(outside, outside + Vector3.DOWN * 10, map_mask))
	if floor_hit.is_empty():
		return false
	var combat := Combat.new()
	combat.configure(config)
	var elite_id := combat.spawn("elite", Vector2.ZERO)
	var elite := HitVolumes.new()
	elite.position = floor_hit.position
	add_child(elite)
	elite.add_capsules(config.definitions.elite, elite_id)
	var wall := find_gate_wall(space, map_mask)
	if wall.is_empty():
		push_error("B2 未找到原城门阻挡对照点")
		return false
	var normal_id := combat.spawn("normal", Vector2.ZERO)
	var normal := HitVolumes.new()
	normal.position = wall.position + Vector3(1.4, -1.1, -0.3)
	add_child(normal)
	normal.add_capsules(config.definitions.normal, normal_id)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var horn_origin := elite.position + Vector3(0.036, 2.808, 6.5)
	var body_origin := elite.position + Vector3(0.0, 2.24, -5.5)
	var wall_origin: Vector3 = wall.position - Vector3.RIGHT * 0.6
	var horn := elite.strike(horn_origin, horn_origin - Vector3.BACK * Combat.REACH, elite_id, false, map_mask)
	var body := elite.strike(body_origin, body_origin + Vector3.BACK * Combat.REACH, elite_id, false, map_mask)
	var wall_control := normal.strike(wall_origin, wall_origin + Vector3.RIGHT * Combat.REACH, normal_id, false, 0)
	var blocked := normal.strike(wall_origin, wall_origin + Vector3.RIGHT * Combat.REACH, normal_id, false, map_mask)
	var broken := elite.strike(horn_origin, horn_origin - Vector3.BACK * Combat.REACH, elite_id, true, map_mask)
	print("B2_CONTACT horn=", horn, " body=", body, " no_wall_control=", wall_control,
		" map_blocks=", blocked, " broken_horn=", broken, " wall_point=", wall.position)
	var shots := {"horn": [elite_id, horn_origin, -Vector3.BACK, elite],
		"body": [elite_id, body_origin, Vector3.BACK, elite], "wall": [normal_id, wall_origin, Vector3.RIGHT, normal]}
	for actor: String in shots:
		var shot: Array = shots[actor]
		combat.start_attack(actor, shot[0], Vector2(shot[2].x, shot[2].z), 1)
	var combat_tick := 1 + combat.ticks(config.params.atk_windup)
	var events := combat.advance(combat_tick, {"horn": true, "body": true, "wall": true},
		func(actor, target, _aim, is_broken):
			var shot: Array = shots[actor]
			return shot[3].strike(shot[1], shot[1] + shot[2] * Combat.REACH, target, is_broken, map_mask))
	var correct_damage: bool = events.size() == 2 \
		and combat.monsters[elite_id].hp == config.params.monster_hp_elite - 2 * config.params.char_atk \
		and combat.monsters[elite_id].part_damage == config.params.char_atk \
		and combat.monsters[normal_id].hp == config.params.monster_hp_normal
	var ok := horn == 1 and body == 0 and wall_control == 0 and blocked == -1 and broken != 1 and correct_damage
	print("B2_CONTACT ", "PASS" if ok else "FAIL", " valid_hits=", events.size())
	return ok


func find_gate_wall(space: PhysicsDirectSpaceState3D, map_mask: int) -> Dictionary:
	# 只在原城门附近找横向实体，排除上下坡及地面。
	for z in range(2, 24):
		var start := Vector3(2, 24.5, z)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, start + Vector3.RIGHT * 14, map_mask))
		if not hit.is_empty() and hit.position.x > 3.0 and hit.normal.x < -0.7:
			return hit
	return {}
