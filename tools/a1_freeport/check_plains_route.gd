extends SceneTree

const REED_HUNT = preload("res://reed_hunt.gd")
const PLAINS_ENTRY = preload("res://plains_entry.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var map := Node3D.new()
	root.add_child(map)
	map.set_script(load("res://main.gd"))
	var bundle: Dictionary = map.read_shared_collision("res://shared_collision_plains.json")
	if bundle.is_empty():
		quit(1)
		return
	var terrain: Dictionary = bundle.data.terrain
	var hunt := REED_HUNT.new()
	var plains := PLAINS_ENTRY.new()
	map.add_child(hunt)
	map.add_child(plains)
	hunt.build_collision(terrain)
	plains.build_collision(terrain)
	var seam := REED_HUNT.south_edge(terrain)
	var x := float(terrain.walk_x)
	var seam_error := 0.0
	for column in range(-REED_HUNT.COLUMNS_EACH_SIDE, REED_HUNT.COLUMNS_EACH_SIDE + 1):
		var a := hunt.ground_vertex(terrain, column, REED_HUNT.ROWS)
		var b := plains.ground_vertex(terrain, column, 0)
		seam_error = maxf(seam_error, a.distance_to(b))
	await physics_frame
	await physics_frame
	var walker: CharacterBody3D = map.make_walker(map.b2_floor_at(x, seam + 10.0), 1)
	var crossings := 0
	var height_step := 0.0
	var ok := seam_error < 0.0001
	var far_point := seam - int(terrain.plains.rows) * float(terrain.step_z) + 4.0
	for target_z: float in [far_point, seam + 10.0, far_point, seam + 10.0]:
		var step_limit := ceili(absf(walker.position.z - target_z) * 60.0 / map.WALK_SPEED) + 120
		for _step in range(step_limit):
			await physics_frame
			var before := walker.position
			if absf(target_z - before.z) < 0.075:
				break
			var drive := Vector2((x - before.x) * 3.0, (target_z - before.z) * 60.0).limit_length(map.WALK_SPEED)
			map.move_probe_walker(walker, drive, 1.0 / 60.0, float(bundle.data.source_step_height))
			if PLAINS_ENTRY.contains_plains(terrain, before) != PLAINS_ENTRY.contains_plains(terrain, walker.position):
				crossings += 1
			if absf(before.z - seam) < 0.5:
				height_step = maxf(height_step, absf(walker.position.y - before.y))
				ok = ok and walker.is_on_floor()
		if absf(target_z - walker.position.z) >= 0.075:
			push_error("平原路点未到达：目标 Z=%.2f，实际 %s" % [target_z, walker.position])
			ok = false
			break
	var barriers := check_source_barriers(map, plains, terrain)
	var rocks := check_source_rocks(map, plains, terrain)
	var trees := check_source_trees(map, plains, terrain)
	ok = ok and crossings == 4 and height_step < 0.04 and barriers >= 10 and rocks == 2 and trees.x == trees.y
	print("PLAINS ROUTE ", "PASS" if ok else "FAIL", " marker=", terrain.plains.marker,
		" crossings=", crossings, " seam_z=", seam, " shared_vertex_error=", seam_error,
		" step_y=", height_step, " source_barrier_hits=", barriers, " rock_hits=", rocks, " far_z=", far_point,
		" tree_hits=", trees.x, "/", trees.y)
	if ok and DisplayServer.get_name() != "headless":
		ok = await capture(map, terrain, seam)
	quit(0 if ok else 1)


func check_source_barriers(map: Node3D, plains: Node3D, terrain: Dictionary) -> int:
	var body := plains.get_node_or_null("SourceObjects")
	if body == null:
		return 0
	var space := map.get_world_3d().direct_space_state
	var hits := 0
	for item: Dictionary in terrain.plains.placements:
		if not str(item.kind).contains("fense"):
			continue
		var point: Vector3 = map.as_vector(item.position) + Vector3.UP * 0.65
		var ray := PhysicsRayQueryParameters3D.create(point + Vector3.LEFT * 0.8, point + Vector3.RIGHT * 0.8, 1)
		if space.intersect_ray(ray).get("collider") == body:
			hits += 1
	return hits


func check_source_rocks(map: Node3D, plains: Node3D, terrain: Dictionary) -> int:
	var body := plains.get_node_or_null("SourceObjects")
	if body == null:
		return 0
	var space := map.get_world_3d().direct_space_state
	var hits := 0
	for item: Dictionary in terrain.plains.placements:
		if item.kind != "teress_rock_k03":
			continue
		var center: Vector3 = map.as_vector(item.position)
		var ray := PhysicsRayQueryParameters3D.create(center + Vector3.UP * 5.0, center + Vector3.UP * 0.35, 1)
		if space.intersect_ray(ray).get("collider") == body:
			hits += 1
	return hits


func check_source_trees(map: Node3D, plains: Node3D, terrain: Dictionary) -> Vector2i:
	var body := plains.get_node_or_null("SourceObjects")
	var space := map.get_world_3d().direct_space_state
	var results := Vector2i.ZERO
	for item: Dictionary in terrain.plains.placements:
		if not PLAINS_ENTRY.TREE_MESH_SOURCES.has(item.kind):
			continue
		results.y += 1
		var center: Vector3 = map.as_vector(item.position) + Vector3.UP
		var ray := PhysicsRayQueryParameters3D.create(center + Vector3.LEFT * 2.0, center + Vector3.RIGHT * 2.0, 1)
		if body != null and space.intersect_ray(ray).get("collider") == body:
			results.x += 1
		else:
			push_error("未命中源树干碰撞：%s" % item.name)
	return results


func capture(map: Node3D, terrain: Dictionary, seam: float) -> bool:
	var hunt := REED_HUNT.new()
	var plains := PLAINS_ENTRY.new()
	root.add_child(hunt)
	plains.prop_meshes = PLAINS_ENTRY.prepare_prop_meshes(map, terrain)
	root.add_child(plains)
	while not hunt.advance_scenery(terrain):
		await process_frame
	while not plains.advance_scenery(terrain):
		await process_frame
	var leaf_atlas: Texture2D
	for item: Dictionary in terrain.plains.placements:
		var display := plains.get_node_or_null(NodePath(str(item.name).replace(".", "_"))) as MeshInstance3D
		var textured := false
		if display != null:
			var frond_atlas: Texture2D
			for surface in range(display.mesh.get_surface_count()):
				var material := display.mesh.surface_get_material(surface)
				if material is StandardMaterial3D:
					textured = textured or material.albedo_texture != null
					if material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
						frond_atlas = material.albedo_texture
				elif material is ShaderMaterial:
					var texture := material.get_shader_parameter("leaf_texture") as Texture2D
					if texture == null or (frond_atlas != null and frond_atlas != texture):
						push_error("树冠贴图缺失或枝片贴图重复：%s" % item.name)
						return false
					if leaf_atlas != null and leaf_atlas != texture:
						push_error("树木复合贴图未共用：%s" % item.name)
						return false
					leaf_atlas = texture
		if not textured:
			push_error("摆件或贴图未挂载：%s" % item.name)
			return false
	if leaf_atlas != null:
		print("PLAINS TREE ATLAS PASS ", leaf_atlas.resource_path)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -30, 0)
	root.add_child(light)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("cfdbdc")
	world.environment.ambient_light_energy = 0.65
	root.add_child(world)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(float(terrain.walk_x) + 2.5, 27.0, seam + 3.5)
	camera.look_at(Vector3(float(terrain.walk_x), 23.0, seam - 16.0))
	camera.current = true
	await process_frame
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png("res://plains_entry_test.png") != OK:
		return false
	camera.position = Vector3(float(terrain.walk_x), 26.0, seam - 53.0)
	camera.look_at(Vector3(float(terrain.walk_x) + 7.0, 23.0, seam - 63.0))
	await process_frame
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png("res://plains_rocks_test.png") != OK:
		return false
	var photographed := {}
	for item: Dictionary in terrain.plains.placements:
		if not PLAINS_ENTRY.TREE_MESH_SOURCES.has(item.kind) or photographed.has(item.kind):
			continue
		var center: Vector3 = map.as_vector(item.position)
		camera.position = center + Vector3(7.0 if center.x < float(terrain.walk_x) else -7.0, 4.0, 13.0)
		camera.look_at(center + Vector3.UP * 6.0)
		await process_frame
		await RenderingServer.frame_post_draw
		var name: String = item.kind.trim_prefix("k_teress_").replace("californiabuckeye_rt", "buckeye")
		if root.get_texture().get_image().save_png("res://plains_%s_test.png" % name) != OK:
			return false
		photographed[item.kind] = true
	return true
