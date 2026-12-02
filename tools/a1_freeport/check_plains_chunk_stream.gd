extends SceneTree

const PLAINS = preload("res://plains_entry.gd")
const HUNT = preload("res://reed_hunt.gd")
const STREAM = preload("res://plains_chunk_stream.gd")
const LOOK = preload("res://plains_render_profile.gd")
const LAYOUT = preload("res://plains_chunk_layout.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var map := Node3D.new()
	root.add_child(map)
	map.set_script(load("res://main.gd"))
	var inland := LAYOUT.inland_enabled()
	var west := LAYOUT.west_enabled()
	var path: String = map.playable_collision_path() if inland or west else "res://shared_collision_plains_quest.json"
	var bundle: Dictionary = map.read_shared_collision(path)
	if bundle.is_empty():
		quit(1)
		return
	var terrain: Dictionary = bundle.data.terrain
	var stream := STREAM.new()
	stream.configure(terrain, bundle.sha256)
	map.add_child(stream)
	if west:
		quit(0 if await check_west(stream, terrain) else 1)
		return
	var seam := PLAINS.south_edge(terrain)
	var x := float(terrain.walk_x)
	var approach := Vector2(x, seam + 23.0)
	var turn := Vector2(x, seam + 26.0)
	var overlook := Vector2(x, seam + 55.0)
	var outside := Vector2(x, seam + 115.0)
	var memory_idle := int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var nodes_idle := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var ok := stream.tiles.size() == (8 if inland else 6)
	# 模拟刚进入预载范围便立即掉头，直到后台请求完成并丢弃。
	stream.advance(approach)
	ok = await advance_to(stream, outside, 0) and stream.get_child_count() == 0 and ok
	ok = await advance_to(stream, approach, 2) and ok
	var held := stream.mounted_ground
	stream.advance(turn)
	ok = stream.mounted_ground == held and stream.get_child_count() == 3 and ok
	# 朝新块移动时以预载位置等待，记录进入该块前已经挂好走面。
	var approach_inner := Vector2(x + 1.0, seam - 55.0)
	ok = await advance_to(stream, approach_inner, 4) and ok
	var point := Vector2(x + 20.0, seam - 66.0)
	stream.advance(point)
	var memory_mounted := int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var nodes_mounted := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	ok = stream.missing_ground_frames == 0 and stream.failures == 0 and ok
	var near_tiles := 0
	if stream.overview != null:
		for tile: Node3D in stream.overview.get_children():
			near_tiles += int(not tile.get_node("Terrain").visible)
	ok = near_tiles == 4 and stream.overview_loads >= 1 and check_prop_lods(stream) and ok
	if ok and DisplayServer.get_name() != "headless":
		map.data = terrain
		map.add_terrain(0, int(terrain.height) - 1, map)
		var reed := HUNT.new()
		map.add_child(reed)
		while not reed.advance_scenery(terrain):
			await process_frame
		var camera := setup_camera()
		var target: Array = terrain.plains.quest_markers.quest_npc.position
		var focus := Vector3(target[0], target[1], target[2])
		ok = await capture(camera, focus + Vector3(10.0, 7.0, 13.0), focus + Vector3.UP, "near")
		stream.advance(overlook)
		ok = await capture(camera, Vector3(x + 4.0, 36.0, seam + 55.0), Vector3(x, 24.0, seam - 50.0), "distance") and ok
		if inland:
			ok = await capture(camera, Vector3(x + 12.0, 115.0, seam - 110.0),
				Vector3(x - 16.0, 24.0, seam - 163.0), "inland") and ok
	ok = check_lod_hysteresis(stream, x, seam) and ok
	ok = await advance_to(stream, outside, 0) and stream.get_child_count() == 0 and ok
	var memory_released := int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var nodes_released := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	ok = await advance_to(stream, approach, 2) and ok
	ok = await advance_to(stream, approach_inner, 4) and ok
	ok = await advance_to(stream, outside, 0) and stream.get_child_count() == 0 and ok
	var nodes_released_again := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	ok = nodes_released_again == nodes_released and stream.missing_ground_frames == 0 and ok
	ok = stream.mid_tiles_peak > 0 and stream.far_tiles_peak > 0 and ok
	print("PLAINS CHUNK STREAM ", "PASS" if ok else "FAIL", " metrics=", JSON.stringify(stream.metrics()))
	print("PLAINS CHUNK RESOURCES memory=", [memory_idle, memory_mounted, memory_released,
		int(Performance.get_monitor(Performance.MEMORY_STATIC))],
		" nodes=", [nodes_idle, nodes_mounted, nodes_released, nodes_released_again])
	quit(0 if ok else 1)


func check_west(stream: Node3D, terrain: Dictionary) -> bool:
	var outside := Vector2(float(terrain.walk_x), PLAINS.south_edge(terrain) + 115.0)
	var route := PLAINS.quest_walk_points(terrain, 115.0)
	var point := outside
	var west_id := "F_0107_01_C02_R03"
	var ok: bool = stream.tiles.size() == 16
	for trip in 2:
		for index in route.size():
			while point.distance_to(route[index]) > 0.01:
				point = point.move_toward(route[index], 10.0)
				if not await settle_west_stream(stream, point):
					return false
			if index == 7:
				ok = ok and stream.states.get(west_id, {}).has("detail") and stream.overview_tiles.has(west_id)
				ok = ok and not stream.overview_tiles[west_id].terrain.visible
				if trip == 0 and DisplayServer.get_name() != "headless":
					var camera := setup_camera()
					ok = await capture(camera, Vector3(point.x + 25.0, 73.0, point.y + 44.0),
						Vector3(point.x + 8.0, 29.0, point.y + 5.0), "west_stream") and ok
			if index == 10:
				ok = ok and not stream.states.has(west_id) and stream.overview_tiles[west_id].terrain.visible
		ok = ok and stream.states.is_empty() and stream.overview == null
	ok = ok and stream.missing_ground_frames == 0 and stream.failures == 0 and stream.overview_unloads == 2
	print("PLAINS WEST STREAM ", "PASS" if ok else "FAIL", " metrics=", JSON.stringify(stream.metrics()))
	return ok


func settle_west_stream(stream: Node3D, point: Vector2) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		stream.advance(point)
		var ready := true
		for tile: Dictionary in stream.tiles:
			if LAYOUT.horizontal_distance(tile.rect, point) <= LAYOUT.PRELOAD_METRES:
				ready = ready and stream.states.get(tile.id, {}).has("detail")
		if ready and not stream.overview_pending and not stream.states.values().any(
				func(state: Dictionary): return state.has("path")):
			await process_frame
			return true
		await process_frame
	push_error("泰雷斯西侧流送未就绪：%s" % point)
	return false


func advance_to(stream: Node3D, point: Vector2, ground_count: int) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		stream.advance(point)
		if ground_count == 0:
			if stream.states.is_empty() and not stream.overview_pending and stream.overview == null:
				await process_frame
				return true
		elif (stream.overview != null and stream.get_child_count() == ground_count + 1
				and stream.mounted_detail == stream.mounted_ground):
			return true
		await process_frame
	return false


func check_prop_lods(stream: Node3D) -> bool:
	var counts := 0
	for id: String in stream.overview_tiles:
		var proxy: Dictionary = stream.overview_tiles[id]
		var placements: int = proxy.mid.get_meta("placements")
		counts += placements
		if placements != proxy.far.get_meta("placements") or (proxy.mid.visible and proxy.far.visible):
			return false
		if (proxy.mid.visible or proxy.far.visible) == (proxy.tier == "near"):
			return false
		if placements > 0 and (proxy.mid.mesh == null or proxy.far.mesh == null
				or proxy.mid.get_meta("triangles") < proxy.far.get_meta("triangles")):
			return false
	return counts == (49 if LAYOUT.inland_enabled() else 39)


func check_lod_hysteresis(stream: Node3D, x: float, seam: float) -> bool:
	var id: String = stream.tiles[0].id
	var distances := [61.0, 67.0, 73.0, 67.0, 61.0]
	var expected := ["mid", "mid", "far", "far", "mid"]
	for index in distances.size():
		stream.advance(Vector2(x, seam + distances[index]))
		if stream.overview_tiles[id].tier != expected[index] or not check_prop_lods(stream):
			return false
	return true


func setup_camera() -> Camera3D:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -30, 0)
	light.light_energy = 1.25
	root.add_child(light)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("cfdbdc")
	world.environment.ambient_light_energy = 0.65
	root.add_child(world)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	LOOK.configure(world.environment, light, camera)
	return camera


func capture(camera: Camera3D, position: Vector3, focus: Vector3, name: String) -> bool:
	camera.position = position
	camera.look_at(focus)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().save_png("res://plains_lod_%s.png" % name) == OK
