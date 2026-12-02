extends SceneTree

const HUNT = preload("res://reed_hunt.gd")
const PLAINS = preload("res://plains_entry.gd")
const STEP := 1.0 / 60.0
const ARRIVAL := 0.075


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var map := Node3D.new()
	root.add_child(map)
	map.set_script(load("res://main.gd"))
	var args := OS.get_cmdline_user_args()
	var west := "--plains-west-preflight" in args
	var path := "res://shared_collision_plains_quest.json"
	if west:
		path = "res://shared_collision_plains_west_probe.json"
	elif "--play-plains-inland" in args:
		path = map.playable_collision_path()
	var bundle: Dictionary = map.read_shared_collision(path)
	if bundle.is_empty():
		quit(1)
		return
	var terrain: Dictionary = bundle.data.terrain
	map.mount_shared_collision(bundle.data, true)
	await physics_frame
	await physics_frame
	var seam := HUNT.south_edge(terrain)
	var x := float(terrain.walk_x)
	var markers: Dictionary = terrain.plains.quest_markers
	var npc: Vector3 = map.as_vector(markers.quest_npc.position)
	var objective: Vector3 = map.as_vector(markers.objective.position)
	if west and "--plains-west-overlook" in args and DisplayServer.get_name() != "headless":
		quit(0 if await capture(map, terrain, npc, objective, true) else 1)
		return
	var return_point := Vector2(x, seam + 10.0)
	var walker: CharacterBody3D = map.make_walker(map.b2_floor_at(return_point.x, return_point.y), 1 | map.CL2_LAYER)
	var route := PLAINS.quest_walk_points(terrain, 10.0)
	if west and "--plains-west-nav" in args and not await check_west_navigation(map, route):
		quit(1)
		return
	var crossings := 0
	var visits := 0
	for target: Vector2 in route:
		var max_steps := ceili(target.distance_to(Vector2(walker.position.x, walker.position.z)) / (map.WALK_SPEED * STEP)) + 150
		for index in range(max_steps):
			await physics_frame
			var before := walker.position
			var offset := target - Vector2(before.x, before.z)
			if offset.length() <= ARRIVAL:
				break
			map.move_probe_walker(walker, (offset / STEP).limit_length(map.WALK_SPEED), STEP,
				float(bundle.data.source_step_height))
			if PLAINS.contains_plains(terrain, before) != PLAINS.contains_plains(terrain, walker.position):
				crossings += 1
		if target.distance_to(Vector2(walker.position.x, walker.position.z)) > ARRIVAL or not walker.is_on_floor():
			push_error("地标路线未完成：目标 %s，实际 %s" % [target, walker.position])
			quit(1)
			return
		visits += 1
	print("PLAINS QUEST ROUTE ", "PASS" if crossings == 2 else "FAIL", " visits=", visits, " crossings=", crossings,
		" npc=", npc, " objective=", objective)
	var ok := crossings == 2
	if ok and DisplayServer.get_name() != "headless":
		ok = await capture(map, terrain, npc, objective, west)
	quit(0 if ok else 1)


func check_west_navigation(map: Node3D, route: PackedVector2Array) -> bool:
	var nav := NavigationMesh.new()
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav.geometry_collision_mask = 1
	nav.cell_size = 0.25
	nav.cell_height = 0.125
	nav.agent_radius = 0.50
	nav.agent_height = 1.875
	nav.agent_max_climb = 0.5
	var end := route[7]
	nav.filter_baking_aabb = AABB(Vector3(end.x - 12.0, 10.0, end.y - 14.0), Vector3(68.0, 40.0, 65.0))
	var geometry := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav, geometry, map)
	NavigationServer3D.bake_from_source_geometry_data(nav, geometry)
	# 独立测试地图需要自行激活导航 RID，避免受场景默认地图状态影响。
	var nav_map := NavigationServer3D.map_create()
	NavigationServer3D.map_set_use_async_iterations(nav_map, false)
	NavigationServer3D.map_set_cell_size(nav_map, nav.cell_size)
	NavigationServer3D.map_set_cell_height(nav_map, nav.cell_height)
	NavigationServer3D.map_set_active(nav_map, true)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_navigation_mesh(region, nav)
	NavigationServer3D.region_set_map(region, nav_map)
	NavigationServer3D.map_force_update(nav_map)
	var deadline := Time.get_ticks_msec() + 3000
	while NavigationServer3D.map_get_closest_point(nav_map, Vector3(end.x, 29.0, end.y)) == Vector3.ZERO \
			and Time.get_ticks_msec() < deadline:
		await physics_frame
	var start := Vector3(route[5].x, 28.0, route[5].y)
	var finish := Vector3(end.x, 29.0, end.y)
	var path := NavigationServer3D.map_get_path(nav_map, start, finish, true)
	var ok := path.size() >= 2 and path[0].distance_to(start) <= 3.0 and path[-1].distance_to(finish) <= 3.0
	print("PLAINS WEST NAV ", "PASS" if ok else "FAIL", " polygons=", nav.get_polygon_count(), " corners=", path.size(),
		" start_nearest=", NavigationServer3D.map_get_closest_point(nav_map, start),
		" finish_nearest=", NavigationServer3D.map_get_closest_point(nav_map, finish), " iteration=", NavigationServer3D.map_get_iteration_id(nav_map))
	NavigationServer3D.free_rid(region)
	NavigationServer3D.free_rid(nav_map)
	return ok


func capture(map: Node3D, terrain: Dictionary, npc: Vector3, objective: Vector3, west: bool) -> bool:
	var visual := PLAINS.new()
	map.add_child(visual)
	visual.prop_meshes = PLAINS.prepare_prop_meshes(map, terrain)
	while not visual.advance_scenery(terrain):
		await process_frame
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -30, 0)
	root.add_child(light)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	if west:
		var start := Vector3(float(terrain.walk_x) - 26.0, 70.0, PLAINS.south_edge(terrain) - 182.0)
		camera.position = start
		camera.look_at(start + Vector3(-47.0, -40.0, -42.0))
		await RenderingServer.frame_post_draw
		return root.get_texture().get_image().save_png("res://plains_west_route_probe.png") == OK
	for entry: Array in [[npc, "plains_quest_npc"], [objective, "plains_quest_objective"]]:
		var point: Vector3 = entry[0]
		camera.position = point + Vector3(10, 7, 13)
		camera.look_at(point + Vector3.UP)
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png("res://%s.png" % entry[1]) != OK:
			return false
	return true
