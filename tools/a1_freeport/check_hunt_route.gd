extends SceneTree

const REED_HUNT = preload("res://reed_hunt.gd")
const PLAYABLE_CLIENT = preload("res://playable_client.gd")
const EXPECTED_RUN_SPEED := 5.5
const MAX_SLOW_SMITH_STEPS := 1


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var map := Node3D.new()
	root.add_child(map)
	map.set_script(load("res://main.gd"))
	if not is_equal_approx(float(map.WALK_SPEED), EXPECTED_RUN_SPEED):
		push_error("本机普通跑速基线为 %.1f 米/秒，实际 %.2f 米/秒" % [EXPECTED_RUN_SPEED, map.WALK_SPEED])
		quit(1)
		return
	var bundle: Dictionary = map.read_shared_collision("res://shared_collision.json")
	map.mount_shared_collision(bundle.data)
	var hunt := REED_HUNT.new()
	map.add_child(hunt)
	hunt.build_collision(bundle.data.terrain)
	await physics_frame
	await physics_frame
	var x := float(bundle.data.terrain.walk_x)
	var seam := float(bundle.data.terrain.z_offset)
	var outside: Vector3 = map.b2_floor_at(x, seam - 0.02)
	var inside: Vector3 = map.b2_floor_at(x, seam + 0.02)
	var walker: CharacterBody3D = map.make_walker(map.b2_floor_at(x, REED_HUNT.START_Z), 1 | map.CL2_LAYER, true)
	var max_y_step := 0.0
	var crossings := 0
	var steps := 0
	var ramp_frames := 0
	var ramp_min_speed := INF
	for destination: float in [REED_HUNT.FIGHT_Z + 3.2, REED_HUNT.START_Z]:
		var step_limit := ceili(absf(walker.position.z - destination) * 60.0 / map.WALK_SPEED) + 120
		for _step in range(step_limit):
			await physics_frame
			var before := walker.position
			if absf(before.z - destination) < 0.05:
				break
			var drive := Vector2((x - before.x) * 3.0, (destination - before.z) * 60.0).limit_length(map.WALK_SPEED)
			map.move_probe_walker(walker, drive, 1.0 / 60.0, float(bundle.data.source_step_height))
			if before.z >= -11.9 and before.z <= -10.65 and drive.y > 5.4 and walker.position.y > before.y + 0.015:
				ramp_frames += 1
				ramp_min_speed = minf(ramp_min_speed, (walker.position.z - before.z) * 60.0)
			if (before.z < seam) != (walker.position.z < seam):
				crossings += 1
			if absf(before.z - seam) < 0.5:
				max_y_step = maxf(max_y_step, absf(walker.position.y - before.y))
			steps += 1
		if absf(walker.position.z - destination) >= 0.05:
			break
	var ok: bool = inside.is_finite() and outside.is_finite() and absf(inside.y - outside.y) < 0.02 \
		and crossings == 2 and max_y_step < 0.04 and absf(walker.position.z - REED_HUNT.START_Z) < 0.05
	print("REED HUNT ROUTE ", "PASS" if ok else "FAIL", " crossings=", crossings,
		" seam_y_step=", snappedf(max_y_step, 0.0001), " physics_steps=", steps, " position=", walker.position)
	var ramp_ok := ramp_frames > 10 and ramp_min_speed > 4.8
	print("FREEPORT UPHILL ", "PASS" if ramp_ok else "FAIL", " frames=", ramp_frames,
		" min_mps=", snappedf(ramp_min_speed, 0.001))
	ok = ok and ramp_ok
	var waypoints: Array[Vector2] = map.smith_route_points(bundle.data.terrain)
	var home: Vector2 = waypoints[0]
	waypoints.append_array(map.smith_return_points(bundle.data.terrain))
	var start: Vector3 = map.b2_floor_at(x, REED_HUNT.START_Z)
	var baseline: CharacterBody3D = map.make_walker(start, 1 | map.CL2_LAYER)
	var current: CharacterBody3D = map.make_walker(start, 1 | map.CL2_LAYER, true)
	var height := float(bundle.data.source_step_height)
	var old := await walk_waypoints(map, baseline, waypoints, height, false)
	var updated := await walk_waypoints(map, current, waypoints, height, true)
	ok = (ok and old.reached == waypoints.size() and updated.reached == waypoints.size()
		and Vector2(current.position.x, current.position.z).distance_to(home) <= PLAYABLE_CLIENT.TEST_WAYPOINT_TOLERANCE
		and updated.slow_steps <= MAX_SLOW_SMITH_STEPS)
	print("REED HUNT AUTO TURNS ", "PASS" if ok else "FAIL", " old=", old, " updated=", updated)
	var angle_check := await check_turn_angles(map, height)
	ok = ok and angle_check
	walker = current
	print("REED HUNT SMITH ROUNDTRIP ", "PASS" if ok else "FAIL", " position=", walker.position)
	quit(0 if ok else 1)


func walk_waypoints(map: Node3D, walker: CharacterBody3D, waypoints: Array[Vector2], step_height: float, use_new: bool) -> Dictionary:
	var result := {"reached": 0, "steps": 0, "slow_steps": 0}
	for destination in waypoints:
		var reached := false
		var drive := Vector2.ZERO
		for step in range(1300):
			await physics_frame
			var before := Vector2(walker.position.x, walker.position.z)
			if use_new or step % 4 == 0:
				# 基线每四步重算，现行预测每步重算，两组用同一全速和碰撞。
				var offset := destination - before
				if offset.length() <= PLAYABLE_CLIENT.TEST_WAYPOINT_TOLERANCE:
					reached = true
					break
				drive = (PLAYABLE_CLIENT.test_waypoint_direction(offset, map.WALK_SPEED / 60.0)
					if use_new else (offset / 0.80).limit_length())
			map.move_probe_walker(walker, drive * map.WALK_SPEED, 1.0 / 60.0, step_height)
			result.steps += 1
			var distance := before.distance_to(Vector2(walker.position.x, walker.position.z))
			result.slow_steps += int(distance * 60.0 < map.WALK_SPEED * 0.5)
		if not reached:
			push_error("工匠往返路点未到达 %s，实测 %s" % [destination, walker.position])
			break
		result.reached += 1
	return result


func check_turn_angles(map: Node3D, step_height: float) -> bool:
	var ok := true
	for angle: int in [45, 90, 180]:
		var walker: CharacterBody3D = map.make_walker(map.b2_floor_at(14.0, 32.0), 1 | map.CL2_LAYER, true)
		await physics_frame
		map.move_probe_walker(walker, Vector2.RIGHT * map.WALK_SPEED, 1.0 / 60.0, step_height)
		await physics_frame
		var before := Vector2(walker.position.x, walker.position.z)
		var direction := Vector2.RIGHT.rotated(deg_to_rad(angle))
		map.move_probe_walker(walker, direction * map.WALK_SPEED, 1.0 / 60.0, step_height)
		var speed := (Vector2(walker.position.x, walker.position.z) - before).dot(direction) * 60.0
		print("FREEPORT TURN SPEED angle=", angle, " first_step_mps=", snappedf(speed, 0.001))
		ok = ok and absf(speed - EXPECTED_RUN_SPEED) <= 0.025
		walker.queue_free()
	return ok
