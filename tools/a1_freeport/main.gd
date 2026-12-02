extends Node3D

const REED_HUNT = preload("res://reed_hunt.gd")
const PLAINS_ENTRY = preload("res://plains_entry.gd")

const WALK_SPEED := 5.5
const MOVE_HISTORY_LIMIT := 120
const FEET_TOLERANCE := 0.18
const MAX_AIR_TIME := 0.10
const NAV_LAYER := 32
const CL2_LAYER := 64
const FIXTURE_LAYER := 128
var data: Dictionary
var floor_ray_bounds := Vector2(16.0, 26.0)
var floor_ray_mask := 1 | CL2_LAYER


func _ready() -> void:
	if "--ember-collision-check" in OS.get_cmdline_user_args():
		var ember_ok := await verify_ember_collision()
		get_tree().quit(0 if ember_ok else 1)
		return
	if "--play-client" in OS.get_cmdline_user_args():
		var bundle := read_shared_collision(playable_collision_path())
		if bundle.is_empty():
			get_tree().quit(1)
			return
		if "--play-predict" in OS.get_cmdline_user_args():
			mount_shared_collision(bundle.data)
		var view := load("res://playable_client.gd").new() as Control
		add_child(view)
		view.setup(bundle)
		return
	if "--b0-socket" in OS.get_cmdline_user_args():
		var bundle := read_shared_collision(playable_collision_path())
		if bundle.is_empty():
			get_tree().quit(1)
			return
		if "--b2-world" in OS.get_cmdline_user_args():
			var args := OS.get_cmdline_user_args()
			var role_index := args.find("--b0-socket") + 1
			if args.size() > role_index and args[role_index] == "server":
				mount_shared_collision(bundle.data)
				await get_tree().physics_frame
		if "--b1-movement" in OS.get_cmdline_user_args():
			var args := OS.get_cmdline_user_args()
			var role_index := args.find("--b0-socket") + 1
			if "--b1-stream" in args and args.size() > role_index and args[role_index] == "client":
				data = bundle.data.terrain
				var streaming := load("res://b1_stream_probe.gd").new() as Node3D
				streaming.name = "StreamProbe"
				add_child(streaming)
				streaming.setup(bundle.data.triangles)
			else:
				mount_shared_collision(bundle.data)
			await get_tree().physics_frame
		if "--b2-combat-view" in OS.get_cmdline_user_args():
			var view := load("res://b2_rig_view.gd").new() as Node3D
			view.name = "CombatView"
			add_child(view)
		var probe := load("res://b0_socket_probe.gd").new() as Node
		add_child(probe)
		probe.start(bundle, OS.get_cmdline_user_args())
		return
	if "--b2-test-contact" in OS.get_cmdline_user_args():
		var bundle := read_shared_collision("res://shared_collision.json")
		if bundle.is_empty():
			get_tree().quit(1)
			return
		mount_shared_collision(bundle.data)
		var tester := load("res://b2_contact_test.gd").new() as Node3D
		add_child(tester)
		var contact_ok: bool = await tester.run(1 | CL2_LAYER)
		get_tree().quit(0 if contact_ok else 1)
		return
	if "--b2-test-combat" in OS.get_cmdline_user_args():
		var test := load("res://b2_combat_test.gd") as GDScript
		get_tree().quit(0 if test.run() else 1)
		return
	if "--a1-test-movement" in OS.get_cmdline_user_args():
		var movement_ok := await verify_movement_boundaries()
		get_tree().quit(0 if movement_ok else 1)
		return
	if "--b0-check-collision" in OS.get_cmdline_user_args():
		var preload_ok := await report_shared_collision()
		get_tree().quit(0 if preload_ok else 1)
		return
	if "--a1-test-shared-collision" in OS.get_cmdline_user_args():
		var shared_ok := await verify_shared_collision()
		get_tree().quit(0 if shared_ok else 1)
		return
	data = JSON.parse_string(FileAccess.get_file_as_string("res://probe_data.json"))
	var seam := int(data.seam)
	# 两个物理区块共用边界顶点，用实际碰撞验证接缝。
	add_terrain(0, seam)
	add_terrain(seam, int(data.height) - 1)
	add_landmarks()
	var has_source_meshes := add_source_meshes()
	var test_route := "--a1-test-route" in OS.get_cmdline_user_args()
	add_camera()
	if "--a1-test-nav-walk" in OS.get_cmdline_user_args():
		var nav_ok := await verify_navigation_route()
		get_tree().quit(0 if nav_ok else 1)
		return
	if "--a1-test-cl2" in OS.get_cmdline_user_args():
		var cl2_ok := await verify_cl2_route()
		get_tree().quit(0 if cl2_ok else 1)
		return
	if (test_route or "--a1-test-meshes" in OS.get_cmdline_user_args()) and not has_source_meshes:
		push_error("A1 原网格探针缺少转换数据")
		get_tree().quit(1)
		return
	if test_route or "--a1-test" in OS.get_cmdline_user_args() or "--a1-test-meshes" in OS.get_cmdline_user_args():
		await test_walk(has_source_meshes, test_route)
	elif ["--a1-shot", "--a1-shot-gate", "--a1-shot-smith"].any(func(arg): return arg in OS.get_cmdline_user_args()):
		await RenderingServer.frame_post_draw
		var shot := "res://a1_gate.png" if "--a1-shot-gate" in OS.get_cmdline_user_args() else "res://a1_freeport.png"
		if "--a1-shot-smith" in OS.get_cmdline_user_args():
			shot = "res://a1_smith.png"
		var error := get_viewport().get_texture().get_image().save_png(shot)
		get_tree().quit(0 if error == OK else 1)


func add_source_meshes(parent: Node3D = null, camera_collision := false) -> bool:
	if not FileAccess.file_exists("res://a1_meshes.json"):
		return false
	var objects: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://a1_meshes.json"))
	for id: String in ["gate", "bridge", "smith_shop", "city"]:
		var anchor := Node3D.new()
		anchor.position = as_vector(data.markers[id].position)
		anchor.rotation.y = float(data.markers[id].yaw)
		var mesh_scale := as_vector(data.markers[id].scale)
		(parent if parent != null else self).add_child(anchor)
		var rendered := MeshInstance3D.new()
		rendered.mesh = build_source_mesh(objects[id].surfaces, mesh_scale)
		anchor.add_child(rendered)

		if parent != null and not camera_collision:
			continue
		# 原 ELU 的隐藏碰撞网格仅进入碰撞层，测试可单独查询各物件。
		var triangles := PackedVector3Array()
		for xyz: Array in objects[id].collision:
			triangles.append(as_vector(xyz) * mesh_scale)
		var body := StaticBody3D.new()
		body.collision_layer = {"bridge": 2, "gate": 4, "smith_shop": 8, "city": 16}[id]
		var collider := CollisionShape3D.new()
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(triangles)
		collider.shape = shape
		body.add_child(collider)
		anchor.add_child(body)
	if parent != null:
		return true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -28, 0)
	sun.light_energy = 1.5
	add_child(sun)
	return true


func build_source_mesh(surfaces: Array, mesh_scale := Vector3.ONE) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for entry: Dictionary in surfaces:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var material: Material
		if entry.get("leaf_card", false):
			var leaves := ShaderMaterial.new()
			leaves.shader = load("res://plains_leaves.gdshader")
			leaves.set_shader_parameter("leaf_texture", load(entry.texture))
			material = leaves
		else:
			var opaque := StandardMaterial3D.new()
			if not entry.texture.is_empty():
				opaque.albedo_texture = load(entry.texture)
			if entry.get("alpha_cutout", false):
				opaque.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				opaque.alpha_scissor_threshold = 84.0 / 255.0
			opaque.cull_mode = BaseMaterial3D.CULL_DISABLED
			material = opaque
		surface.set_material(material)
		for corner: Array in entry.corners:
			surface.set_uv(Vector2(corner[1][0], corner[1][1]))
			if corner.size() > 2:
				surface.set_uv2(Vector2(corner[2][0], corner[2][1]))
			surface.add_vertex(as_vector(corner[0]) * mesh_scale)
		surface.generate_normals()
		surface.commit(mesh)
	return mesh


func verify_smith_route(mask: int, street_layer: int = 16, step_height: float = 0.0, check_capsule_edge: bool = false) -> bool:
	var smith := as_vector(data.markers.smith.position)
	var gate_out := Vector2(data.walk_x, data.walk_z[0])
	var gate_in := Vector2(data.walk_x, data.walk_z[1])
	var waypoints := smith_route_points(data)
	if street_layer == CL2_LAYER and "--nav-waypoints" in OS.get_cmdline_user_args():
		if not FileAccess.file_exists("res://nav_walk.json"):
			push_error("A1 缺少原导航路线导出")
			return false
		var nav: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://nav_walk.json"))
		waypoints = [gate_in]
		for point: Array in nav.waypoints.slice(1):
			waypoints.append(Vector2(point[0], point[2]))
	var space := get_world_3d().direct_space_state
	var start := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(gate_out.x, 35, gate_out.y), Vector3(gate_out.x, -40, gate_out.y), mask))
	if start.is_empty():
		return false
	return await verify_round_trip(start.position, waypoints, smith.y, mask, street_layer, step_height, check_capsule_edge)


func smith_route_points(terrain: Dictionary) -> Array[Vector2]:
	return [Vector2(terrain.walk_x, terrain.walk_z[1]), Vector2(2, 29), Vector2(4, 29), Vector2(4, 30),
		Vector2(5, 30), Vector2(5, 31), Vector2(11, 31), Vector2(11, 32),
		Vector2(76, 32), Vector2(76, 35), Vector2(78, 35), Vector2(78, 38),
		Vector2(87, 38), Vector2(87, 40), Vector2(92, 40), Vector2(92, 37), Vector2(94, 37)]


func smith_return_points(terrain: Dictionary) -> Array[Vector2]:
	var points := smith_route_points(terrain)
	points.pop_back()
	points.reverse()
	# 从工坊向西时绕过街角外凸石阶。
	for index in range(points.size() - 1, -1, -1):
		if is_equal_approx(points[index].x, 78.0):
			points[index].x = 78.55
		if points[index] == Vector2(4, 29):
			points[index] = Vector2(2, 31.2)
			points.insert(index, Vector2(4, 31.2))
	return points


func verify_cl2_route() -> bool:
	var side := "server" if "--server-cl2" in OS.get_cmdline_user_args() else "client"
	var path := "res://%s_cl2.json" % side
	if not FileAccess.file_exists(path):
		push_error("A1 缺少 %s CL2 裁片" % side)
		return false
	var imported: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	add_raw_walk_collision(imported.triangles, CL2_LAYER)
	var args := OS.get_cmdline_user_args()
	var step_height := float(imported.source_step_height) if "--source-step" in args else 0.0
	var check_capsule_edge := "--capsule-edge" in args
	print("A1 CL2 ", side, ", step height ", step_height, ", capsule edge comparison ", check_capsule_edge)
	await get_tree().physics_frame
	return await verify_smith_route(1 | CL2_LAYER, CL2_LAYER, step_height, check_capsule_edge)


func playable_collision_path() -> String:
	if "--play-plains-source-quest" in OS.get_cmdline_user_args():
		return "res://shared_collision_plains_inland.json"
	if "--play-plains-quest-route" in OS.get_cmdline_user_args():
		if "--play-plains-west" in OS.get_cmdline_user_args():
			return "res://shared_collision_plains_west_probe.json"
		if "--play-plains-inland" in OS.get_cmdline_user_args():
			return "res://shared_collision_plains_inland.json"
		return "res://shared_collision_plains_quest.json"
	if "--play-plains" in OS.get_cmdline_user_args():
		return "res://shared_collision_plains.json"
	return "res://shared_collision.json"


func read_shared_collision(path: String, expected_digest: String = "") -> Dictionary:
	var packed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not packed is Dictionary or not packed.get("payload") is String:
		push_error("A1 共用碰撞包缺失或格式错误")
		return {}
	var encoded: String = packed.payload
	if encoded.sha256_text() != packed.get("sha256"):
		push_error("A1 共用碰撞包校验失败")
		return {}
	var shared: Variant = JSON.parse_string(encoded)
	if not shared is Dictionary or shared.get("schema") != 1:
		push_error("A1 共用碰撞包版本不符")
		return {}
	# 摘要能验证文件完整；预检还要求本次运行采用指定的地图基线。
	if not expected_digest.is_empty() and expected_digest != packed.sha256:
		push_error("B0 共用碰撞包与指定地图基线不符")
		return {}
	return {"data": shared, "sha256": packed.sha256}


func mount_shared_collision(shared: Dictionary, include_field := false) -> void:
	data = shared.terrain
	var seam := int(data.seam)
	add_terrain(0, seam)
	add_terrain(seam, int(data.height) - 1)
	add_raw_walk_collision(shared.triangles, CL2_LAYER)
	if include_field or "--play-field" in OS.get_cmdline_user_args():
		var hunt := REED_HUNT.new()
		add_child(hunt)
		hunt.build_collision(data)
		if data.has("plains"):
			var plains := PLAINS_ENTRY.new()
			add_child(plains)
			plains.build_collision(data)


func report_shared_collision() -> bool:
	var args := OS.get_cmdline_user_args()
	var index := args.find("--b0-check-collision")
	if args.size() < index + 3:
		push_error("B0 碰撞预检需要进程标签和包路径")
		return false
	var expected_digest := args[index + 3] if args.size() > index + 3 else ""
	var bundle := read_shared_collision(args[index + 2], expected_digest)
	if bundle.is_empty():
		return false
	mount_shared_collision(bundle.data)
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var landmarks := {}
	for label: String in ["gate", "bridge", "smith"]:
		var point := as_vector(data.markers[label].position)
		# 使用既有地标的走测起点。桥模型参考点位于桥面下方。
		var above := point + Vector3(-5, 12, 0) if label == "bridge" else point + Vector3.UP * 0.3
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(above, above - Vector3.UP * 20, 1 | CL2_LAYER))
		if hit.is_empty() or hit.collider.collision_layer != CL2_LAYER:
			push_error("B0 地标缺少原场景碰撞：%s" % label)
			return false
		landmarks[label] = [hit.position.x, hit.position.y, hit.position.z]
	print("B0_COLLISION ", JSON.stringify({"role": args[index + 1], "pid": OS.get_process_id(),
		"schema": bundle.data.schema, "sha256": bundle.sha256, "zone_id": data.zone_id,
		"field_id": data.field_id, "landmarks": landmarks}))
	return true


func verify_shared_collision() -> bool:
	var bundle := read_shared_collision("res://shared_collision.json")
	if bundle.is_empty():
		return false
	var shared: Dictionary = bundle.data
	mount_shared_collision(shared)
	await get_tree().physics_frame
	print("A1 shared collision: ", data.zone_id, " / ", data.field_id, " / ", bundle.sha256)
	var gate_ok := verify_shared_gate()
	var smith_ok := verify_smith_floor(1 | CL2_LAYER, CL2_LAYER)
	var bridge_ok := await verify_bridge_walk(1 | CL2_LAYER, CL2_LAYER)
	var route_ok := await verify_smith_route(1 | CL2_LAYER, CL2_LAYER, float(shared.source_step_height), true)
	return gate_ok and smith_ok and bridge_ok and route_ok


func create_b1_walker(lateral_offset: float = 0.0) -> CharacterBody3D:
	var above := Vector3(data.walk_x + lateral_offset, 35, data.walk_z[0])
	var mask := 1 | CL2_LAYER
	var hit := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(above, above - Vector3.UP * 75, mask))
	if hit.is_empty():
		return null
	return make_walker(hit.position, mask)


func b2_floor_at(x: float, z: float) -> Vector3:
	var hit := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(x, floor_ray_bounds.y, z), Vector3(x, floor_ray_bounds.x, z), floor_ray_mask))
	return hit.get("position", Vector3.INF)


func load_ember_collision(path: String, expected_digest: String) -> Node3D:
	if expected_digest.is_empty() or FileAccess.get_sha256(path) != expected_digest:
		push_error("烬石首段碰撞包摘要不符")
		return null
	var packed := ResourceLoader.load(path, "PackedScene") as PackedScene
	if packed == null:
		push_error("烬石首段碰撞包无法挂载")
		return null
	var map := packed.instantiate() as Node3D
	if map == null or not (map.has_meta("sites") and map.has_meta("route") and map.has_meta("ground_ray_bounds")):
		if map != null:
			map.free()
		push_error("烬石首段碰撞包缺路线或地标")
		return null
	floor_ray_bounds = map.get_meta("ground_ray_bounds")
	# 烬石地面锚点只查地形。角色移动仍和地形、门柱等两层碰撞。
	floor_ray_mask = 1
	for body: StaticBody3D in map.get_children():
		if body.has_meta("source_model"):
			body.collision_layer = CL2_LAYER
	add_child(map)
	return map


func verify_ember_collision() -> bool:
	var args := OS.get_cmdline_user_args()
	var index := args.find("--ember-collision-check")
	if args.size() != index + 4:
		push_error("烬石碰撞预检需要进程角色、包路径和摘要")
		return false
	var map := load_ember_collision(args[index + 2], args[index + 3])
	if map == null:
		return false
	await get_tree().physics_frame
	await get_tree().physics_frame
	var sites: Dictionary = map.get_meta("sites")
	var landmarks := {}
	for label: String in sites:
		var point: Vector3 = sites[label]
		var floor_point := b2_floor_at(point.x, point.z)
		if not floor_point.is_finite() or absf(floor_point.y - point.y) > FEET_TOLERANCE:
			push_error("烬石地标 %s 的落点与走面不符：%s" % [label, floor_point])
			return false
		landmarks[label] = [floor_point.x, floor_point.y, floor_point.z]
	var prop_hits := {}
	for body: StaticBody3D in map.get_children():
		if body.has_meta("source_model"):
			var kind: String = body.get_meta("source_model")
			if not ember_prop_has_contact(body):
				push_error("烬石地标碰撞无法命中：" + kind)
				return false
			prop_hits[kind] = prop_hits.get(kind, 0) + 1
	var route: PackedVector2Array = map.get_meta("route")
	var gate: Vector3 = sites.gate
	var gate_floor := b2_floor_at(gate.x, gate.z)
	if not await verify_round_trip(gate_floor, Array(route).slice(1), gate_floor.y, 1 | CL2_LAYER, 1, 0.0, true):
		return false
	print("EMBER_COLLISION ", JSON.stringify({"role": args[index + 1], "pid": OS.get_process_id(),
		"sha256": args[index + 3], "landmarks": landmarks, "props": prop_hits, "route_points": route.size()}))
	return true


func ember_prop_has_contact(body: StaticBody3D) -> bool:
	var shape := body.get_child(0) as CollisionShape3D
	var faces := (shape.shape as ConcavePolygonShape3D).get_faces()
	var space := get_world_3d().direct_space_state
	for index in range(0, faces.size(), 3):
		var a := shape.global_transform * faces[index]
		var b := shape.global_transform * faces[index + 1]
		var c := shape.global_transform * faces[index + 2]
		var center := (a + b + c) / 3.0
		var normal := (b - a).cross(c - a).normalized()
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			center + normal * 0.15, center - normal * 0.15, CL2_LAYER))
		if hit.get("collider") == body:
			return true
	return false


func verify_shared_gate() -> bool:
	var p := as_vector(data.markers.gate.position)
	var space := get_world_3d().direct_space_state
	var above := Vector3(data.walk_x, p.y + 2.0, p.z)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(above, above - Vector3.UP * 3.0, CL2_LAYER))
	print("A1 shared gate near reference: ", hit.get("position"))
	return not hit.is_empty() and absf(hit.position.y - p.y) <= FEET_TOLERANCE


func verify_navigation_route() -> bool:
	if not FileAccess.file_exists("res://nav_walk.json"):
		push_error("A1 缺少原导航走面导出")
		return false
	var nav: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://nav_walk.json"))
	if nav.waypoints.size() < 2 or nav.triangles.is_empty():
		return false
	# 用独立碰撞层实测原导航三角形，避免原街面碰撞掩盖导航面的标高。
	add_raw_walk_collision(nav.triangles, NAV_LAYER)
	await get_tree().physics_frame
	var route: Array[Vector2] = []
	for point: Array in nav.waypoints.slice(1):
		route.append(Vector2(point[0], point[2]))
	return await verify_round_trip(as_vector(nav.waypoints[0]), route, float(data.markers.smith.position[1]), NAV_LAYER, NAV_LAYER)


func add_raw_walk_collision(points: Array, layer: int, chunk: Node3D = null) -> void:
	var triangles := PackedVector3Array()
	for point: Array in points:
		triangles.append(as_vector(point))
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(triangles)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.add_child(collider)
	(chunk if chunk != null else self).add_child(body)


func verify_round_trip(start: Vector3, waypoints: Array, destination_y: float, mask: int, walk_layer: int, step_height: float = 0.0, check_capsule_edge: bool = false) -> bool:
	var points := waypoints.duplicate()
	var reverse := waypoints.slice(0, -1)
	reverse.reverse()
	points.append_array(reverse)
	points.append(Vector2(start.x, start.z))
	var space := get_world_3d().direct_space_state
	var walker := make_walker(start, mask)
	var samples := 0
	var supported_frames := 0
	var step_count := 0
	var air_frames := 0
	var edge_frames := 0
	for target: Vector2 in points:
		var remaining := target - Vector2(walker.position.x, walker.position.z)
		var limit := ceili(remaining.length() / WALK_SPEED * Engine.physics_ticks_per_second) + 120
		while remaining.length() > 0.075 and limit > 0:
			await get_tree().physics_frame
			var dt := 1.0 / Engine.physics_ticks_per_second
			var horizontal := remaining.limit_length(WALK_SPEED * dt) / dt
			if move_probe_walker(walker, horizontal, dt, step_height):
				step_count += 1
			var feet := walker.position
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				feet + Vector3.UP * FEET_TOLERANCE, feet - Vector3.UP * FEET_TOLERANCE, mask))
			if hit.is_empty() and check_capsule_edge:
				# 胶囊仍可压在台阶边缘。离地按已有地形测试的时限单独统计。
				air_frames = 0 if walker.is_on_floor() else air_frames + 1
				if edge_frames == 0:
					print("A1 CL2 first center-ray miss: ", feet, ", capsule floor ", walker.is_on_floor())
				edge_frames += 1
			else:
				air_frames = 0
			if hit.is_empty() and (not check_capsule_edge or float(air_frames) / Engine.physics_ticks_per_second > MAX_AIR_TIME):
				var below := space.intersect_ray(PhysicsRayQueryParameters3D.create(
					feet + Vector3.UP * FEET_TOLERANCE, feet - Vector3.UP * 5, mask))
				var below_y: Variant = below.position.y if not below.is_empty() else null
				push_error("A1 工匠路线走面不连续，脚底 %s，下方标高 %s，目标 %s" % [feet, below_y, target])
				print("A1 failure samples ", samples, ", swept steps ", step_count, ", center-ray misses ", edge_frames, ", consecutive airborne ticks ", air_frames)
				report_walk_surfaces(space, feet)
				walker.queue_free()
				return false
			if not hit.is_empty() and hit.collider.collision_layer == walk_layer:
				supported_frames += 1
			samples += 1
			limit -= 1
			remaining = target - Vector2(walker.position.x, walker.position.z)
		if remaining.length() > 0.075:
			push_error("A1 工匠路线被阻挡，位置 %s，目标 %s" % [walker.position, target])
			walker.queue_free()
			return false
		if target == waypoints.back() and absf(walker.position.y - destination_y) > FEET_TOLERANCE:
			push_error("A1 工匠路线抵达了错误楼层：%s" % walker.position)
			walker.queue_free()
			return false
	var returned_to_start_level := absf(walker.position.y - start.y) <= FEET_TOLERANCE
	if not returned_to_start_level:
		push_error("A1 工匠路线返回了错误楼层：%s" % walker.position)
	walker.queue_free()
	print("A1 gate to smith round trip: ", samples, " ground checks, ", supported_frames, " supported on layer ", walk_layer, ", swept steps ", step_count, ", center-ray misses ", edge_frames)
	return supported_frames > 0 and returned_to_start_level


func move_probe_walker(walker: CharacterBody3D, horizontal: Vector2, dt: float, step_height: float, grounded_override: Variant = null) -> bool:
	var before := walker.global_transform
	var grounded: bool = walker.is_on_floor() if grounded_override == null else grounded_override
	walker.velocity = Vector3(horizontal.x, -2.0 if grounded else walker.velocity.y - 9.8 * dt, horizontal.y)
	walker.move_and_slide()
	if step_height <= 0.0:
		return false
	var motion := Vector3(horizontal.x, 0, horizontal.y) * dt
	if grounded and (walker.position - before.origin).dot(motion) < motion.length_squared() * 0.5:
		if try_source_step(walker, before, motion, step_height):
			return true
	if walker.is_on_floor() or walker.velocity.y > 0.0 or absf(walker.position.y - before.origin.y) >= step_height:
		return false
	# 台阶下行时用胶囊确认近处落脚面，同时检查表面坡度。
	var landing := KinematicCollision3D.new()
	if not walker.test_move(walker.global_transform, Vector3.DOWN * step_height, landing):
		return false
	if landing.get_normal().dot(Vector3.UP) < cos(walker.floor_max_angle):
		return false
	walker.global_position += landing.get_travel()
	walker.apply_floor_snap()
	return true


func try_source_step(walker: CharacterBody3D, from: Transform3D, motion: Vector3, height: float) -> bool:
	# 上抬、前移、下探均使用胶囊扫掠，落点还须符合坡度和台阶高度约束。
	var lift := Vector3.UP * height
	if walker.test_move(from, lift):
		return false
	var raised := from.translated(lift)
	if walker.test_move(raised, motion):
		return false
	var forward := raised.translated(motion)
	var landing := KinematicCollision3D.new()
	if not walker.test_move(forward, -2.0 * lift, landing):
		return false
	if landing.get_normal().dot(Vector3.UP) < cos(walker.floor_max_angle):
		return false
	var destination := forward.origin + landing.get_travel()
	if absf(destination.y - from.origin.y) > height:
		return false
	walker.global_position = destination
	walker.apply_floor_snap()
	return true


func verify_movement_boundaries() -> bool:
	if not FileAccess.file_exists("res://client_cl2.json"):
		push_error("A1 移动回归缺少客户端 CL2 导出配置")
		return false
	var imported: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://client_cl2.json"))
	var step_height := float(imported.source_step_height)
	# 测试通道分开摆放，共用自由港胶囊及台阶移动函数。
	for lane: int in [0, 4, 8, 12, 16, 20]:
		add_fixture_box(Vector3(-1, -0.25, lane), Vector3(4, 0.5, 2))
	for lane: int in [0, 4]:
		add_fixture_box(Vector3(2.5, 0.175, lane), Vector3(3, 0.35, 2))
	add_fixture_box(Vector3(0.75, 2.25, 4), Vector3(3.5, 0.4, 2))
	add_fixture_box(Vector3(1.125, 1.2, 8), Vector3(0.25, 2.4, 2))
	add_fixture_box(Vector3(1, -0.2 / cos(PI / 6), 12), Vector3(5, 0.4, 2), PI / 6)
	add_fixture_box(Vector3(1, -0.2 / cos(PI / 3), 16), Vector3(3, 0.4, 2), PI / 3)
	await get_tree().physics_frame
	var up := await walk_fixture(Vector3(0, 0, 0), 2.5, step_height)
	var down := await walk_fixture(Vector3(2.5, 0.35, 0), 0, step_height)
	var low := await walk_fixture(Vector3(0, 0, 4), 2.5, step_height)
	var wall := await walk_fixture(Vector3(0, 0, 8), 2.5, step_height)
	var wall_slide := await walk_fixture(Vector3(0.7, 0, 7.4), 2.5, step_height, 0.95)
	var slope := await walk_fixture(Vector3(0, 0, 12), 2.5, step_height)
	var steep := await walk_fixture(Vector3(0, 0, 16), 1.8, step_height)
	var edge := await walk_fixture(Vector3(0, 0, 20), 2.5, step_height)
	var cases := {
		"step up": [up, up.position.x > 2.4 and absf(up.position.y - 0.35) < 0.05 and up.sweeps > 0],
		"step down": [down, absf(down.position.x) < 0.1 and absf(down.position.y) < 0.05 and down.sweeps > 0],
		"low ceiling": [low, low.position.x < 1.05 and low.peak < 0.1 and low.sweeps == 0],
		"wall": [wall, wall.position.x < 0.8 and wall.sweeps == 0],
		"wall slide": [wall_slide, wall_slide.position.x < 0.8 and absf(wall_slide.position.z - 8.35) < 0.05 and wall_slide.grounded and wall_slide.sweeps == 0],
		"walkable slope": [slope, slope.position.x > 2.4 and absf(slope.position.y - 1.5 * tan(PI / 6)) < 0.12 and slope.grounded],
		"steep slope": [steep, steep.position.x < 1.1 and steep.peak < 0.16 and steep.sweeps == 0],
		"open edge": [edge, edge.position.x > 2.4 and edge.position.y < -1.0 and not edge.grounded and edge.sweeps == 0],
	}
	var all_ok := true
	for label: String in cases:
		var result: Array = cases[label]
		print("A1 movement ", label, ": ", "PASS" if result[1] else "FAIL", " ", result[0])
		all_ok = all_ok and result[1]
	return all_ok


func add_fixture_box(center: Vector3, size: Vector3, tilt: float = 0.0) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = FIXTURE_LAYER
	body.position = center
	body.rotation.z = tilt
	body.add_child(collider)
	add_child(body)


func bake_b2_obstacle_navigation(origin: Vector3, center: Vector3, size: Vector3, cl2_points: Array) -> RID:
	add_fixture_box(center, size)
	# 走面和障碍共用服务端碰撞源，仅烘焙专项覆盖的局部区域。
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1 | FIXTURE_LAYER
	mesh.cell_size = 0.15
	mesh.cell_height = 0.1
	mesh.agent_radius = 0.45
	mesh.agent_height = 1.8
	mesh.agent_max_climb = 0.3
	mesh.filter_baking_aabb = AABB(origin + Vector3(-7, -2, -4), Vector3(14, 6, 17))
	var geometry := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, geometry, self)
	# 原 CL2 走面的顶点顺序与 Godot 导航输入相反。双面物理碰撞仍用原顺序。
	var nav_faces := PackedVector3Array()
	for index in range(0, cl2_points.size(), 3):
		nav_faces.append(as_vector(cl2_points[index]))
		nav_faces.append(as_vector(cl2_points[index + 2]))
		nav_faces.append(as_vector(cl2_points[index + 1]))
	geometry.add_faces(nav_faces, Transform3D.IDENTITY)
	NavigationServer3D.bake_from_source_geometry_data(mesh, geometry)
	if mesh.get_polygon_count() == 0:
		return RID()
	var region := NavigationRegion3D.new()
	region.navigation_mesh = mesh
	var map := get_world_3d().get_navigation_map()
	NavigationServer3D.map_set_cell_size(map, mesh.cell_size)
	NavigationServer3D.map_set_cell_height(map, mesh.cell_height)
	add_child(region)
	return map


func walk_fixture(start: Vector3, target_x: float, step_height: float, side_travel: float = 0.0) -> Dictionary:
	var walker := make_walker(start, FIXTURE_LAYER, true)
	var sweeps := 0
	var peak := walker.position.y
	var dt := 1.0 / Engine.physics_ticks_per_second
	var target := Vector2(target_x, start.z + side_travel)
	for tick in range(75):
		await get_tree().physics_frame
		var remaining := target - Vector2(walker.position.x, walker.position.z)
		var horizontal := remaining.limit_length(WALK_SPEED * dt) / dt if tick >= 4 else Vector2.ZERO
		if tick >= 4 and side_travel != 0.0:
			# 贴墙时保持斜向输入，避免目标追踪把输入逐渐转成正对墙。
			horizontal = Vector2(WALK_SPEED * 0.6, clampf(remaining.y / dt, 0.0, WALK_SPEED * 0.8))
		if move_probe_walker(walker, horizontal, dt, step_height) and tick >= 4:
			sweeps += 1
		peak = maxf(peak, walker.position.y)
	var result := {"position": walker.position, "grounded": walker.is_on_floor(), "sweeps": sweeps, "peak": peak}
	walker.queue_free()
	return result


func report_walk_surfaces(space: PhysicsDirectSpaceState3D, feet: Vector3) -> void:
	# 分别向下检查原地形、城门、街面及独立导航走面。
	for offset: float in [-0.25, 0.0, 0.25]:
		var point := feet + Vector3(0, 0, offset)
		var heights := {}
		for layer: int in [1, 4, 16, NAV_LAYER, CL2_LAYER]:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				point + Vector3.UP, point - Vector3.UP * 5, layer))
			if not hit.is_empty():
				heights[layer] = hit.position.y
		print("A1 route surfaces x=%.4f z=%.4f %s" % [point.x, point.z, heights])


func verify_bridge_walk(mask: int = 3, bridge_layer: int = 2) -> bool:
	var p := as_vector(data.markers.bridge.position)
	var space := get_world_3d().direct_space_state
	var start := p + Vector3(-5, 12, 0)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, start - Vector3.UP * 20, mask))
	if hit.is_empty() or hit.collider.collision_layer != bridge_layer:
		push_error("A1 桥面起点没有落在原桥碰撞上")
		return false
	var walker := make_walker(hit.position, mask)
	var bridge_frames := 0
	var ticks := 0
	var reached := true
	for target: float in [p.x + 5, p.x - 5]:
		var direction := signf(target - walker.position.x)
		var leg_ticks := 0
		while absf(target - walker.position.x) > 0.1 and leg_ticks < 200:
			await get_tree().physics_frame
			var dt := 1.0 / Engine.physics_ticks_per_second
			walker.velocity.x = direction * minf(WALK_SPEED, absf(target - walker.position.x) / dt)
			walker.velocity.y = -2.0 if walker.is_on_floor() else walker.velocity.y - 9.8 * dt
			walker.move_and_slide()
			leg_ticks += 1
			ticks += 1
			if walker.is_on_floor():
				var feet := walker.position
				var contact := space.intersect_ray(PhysicsRayQueryParameters3D.create(
					feet + Vector3.UP * 0.5, feet - Vector3.UP * 0.5, mask))
				if not contact.is_empty() and contact.collider.collision_layer == bridge_layer:
					bridge_frames += 1
		reached = reached and absf(target - walker.position.x) <= 0.1
	walker.queue_free()
	print("A1 source bridge walk: ", bridge_frames, "/", ticks, " frames supported by bridge")
	return reached and bridge_frames >= ticks - 4


func verify_smith_floor(mask: int = 25, street_layer: int = 16) -> bool:
	var p := as_vector(data.markers.smith.position)
	var space := get_world_3d().direct_space_state
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		p + Vector3.UP * 0.3, p - Vector3.UP * 15, mask))
	if floor_hit.is_empty():
		push_error("A1 工匠源站位下方没有走面")
		return false
	var difference: float = absf(p.y - floor_hit.position.y)
	var layer: int = floor_hit.collider.collision_layer
	print("A1 smith spawn: source-to-floor ", difference, " m, layer ", layer)
	return layer == street_layer and difference <= FEET_TOLERANCE


func verify_gate_opening() -> bool:
	var p := as_vector(data.markers.gate.position)
	var space := get_world_3d().direct_space_state
	var pillar := p + Vector3(10, 0, 22)
	var opening := Vector3(data.walk_x, p.y, pillar.z)
	var pillar_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		pillar + Vector3.UP * 25, pillar - Vector3.UP, 4))
	var open_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		opening + Vector3.UP * 1.8, opening - Vector3.UP, 4))
	print("A1 gate original collision: pillar=", not pillar_hit.is_empty(),
		", opening clear at player height=", open_hit.is_empty())
	return not pillar_hit.is_empty() and open_hit.is_empty()


func make_walker(floor_point: Vector3, mask: int, constant_floor_speed := false,
		size_multiplier := 1.0) -> CharacterBody3D:
	var walker := CharacterBody3D.new()
	walker.collision_layer = 0
	walker.collision_mask = mask
	walker.floor_snap_length = 0.35
	# 预测客户端和本机权威玩家共同启用。接地坡面按表面距离保持移动速度。
	walker.floor_constant_speed = constant_floor_speed
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28 * size_multiplier
	capsule.height = 1.8 * size_multiplier
	collision.shape = capsule
	collision.position.y = capsule.height / 2.0
	walker.add_child(collision)
	walker.position = floor_point + Vector3.UP * 0.03
	add_child(walker)
	return walker


func as_vector(xyz: Array) -> Vector3:
	return Vector3(xyz[0], xyz[1], xyz[2])


func verify_bridge_collision() -> bool:
	var p := as_vector(data.markers.bridge.position)
	var space := get_world_3d().direct_space_state
	var hits := 0
	for offset: float in [-2.0, 0.0, 2.0]:
		var above := p + Vector3(offset, 20.0, 0.0)
		var below := p + Vector3(offset, -2.0, 0.0)
		var query := PhysicsRayQueryParameters3D.create(above, below, 2)
		if not space.intersect_ray(query).is_empty():
			hits += 1
	print("A1 source bridge collision: ", hits, "/3 rays")
	return hits == 3


func vertex(x: int, row: int) -> Vector3:
	return Vector3(data.x_offset + x * data.step_x, data.heights[row * int(data.width) + x],
		data.z_offset + row * data.step_z)


func add_terrain(first_row: int, last_row: int, chunk: Node3D = null, collision := true, blend_hunt_edge := false) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(first_row, last_row):
		for x in range(int(data.width) - 1):
			for index: Vector2i in [Vector2i(x, row), Vector2i(x + 1, row), Vector2i(x, row + 1),
					Vector2i(x + 1, row), Vector2i(x + 1, row + 1), Vector2i(x, row + 1)]:
				surface.set_uv(Vector2(float(index.x) / (data.width - 1), float(index.y) / (data.height - 1)))
				surface.add_vertex(vertex(index.x, index.y))
	surface.generate_normals()
	surface.index()
	var mesh := surface.commit()
	var render := MeshInstance3D.new()
	render.mesh = mesh
	var material := StandardMaterial3D.new()
	# 服务端构建只保留权威走面数据，颜色纹理随本地客户端加载。
	if not OS.has_feature("dedicated_server") and ResourceLoader.exists("res://terrain.png"):
		material.albedo_texture = load("res://terrain.png")
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	render.material_override = material
	var grass_path := "res://hunt_textures/field_grass.png"
	var soil_path := "res://hunt_textures/field_path.png"
	if blend_hunt_edge and material.albedo_texture != null and ResourceLoader.exists(grass_path) and ResourceLoader.exists(soil_path):
		var shader := Shader.new()
		shader.code = """shader_type spatial;
uniform sampler2D baked : source_color, filter_linear_mipmap;
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float edge_z;
uniform float road_x;
varying vec2 world_xz;
void vertex() { world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	float near_edge = 1.0 - smoothstep(1.0, 14.0, world_xz.y - edge_z);
	float road = 1.0 - smoothstep(1.9, 4.0, abs(world_xz.x - road_x));
	vec3 detailed = mix(texture(grass, world_xz / 4.0).rgb, texture(soil, world_xz * 0.325).rgb, road);
	ALBEDO = detailed * near_edge;
	EMISSION = texture(baked, UV).rgb * (1.0 - near_edge);
	ROUGHNESS = 0.94;
}
"""
		var transition := ShaderMaterial.new()
		transition.shader = shader
		transition.set_shader_parameter("baked", material.albedo_texture)
		transition.set_shader_parameter("grass", load(grass_path))
		transition.set_shader_parameter("soil", load(soil_path))
		transition.set_shader_parameter("edge_z", float(data.z_offset))
		transition.set_shader_parameter("road_x", float(data.walk_x))
		render.material_override = transition
	(chunk if chunk != null else self).add_child(render)
	if collision:
		render.create_trimesh_collision()


func add_landmarks() -> void:
	var names := {"gate": "Gate", "bridge": "Bridge", "smith": "Smith"}
	for id: String in names:
		var coords: Array = data.markers[id].position
		var label := Label3D.new()
		label.text = names[id]
		label.pixel_size = 0.1
		label.outline_size = 12
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.position = Vector3(coords[0], coords[1] + 4.0, coords[2])
		add_child(label)


func add_camera() -> void:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 205.0
	camera.position = Vector3(0, 180, 115)
	add_child(camera)
	camera.look_at(Vector3(0, 15, 18), Vector3.UP)
	camera.current = true
	if "--a1-shot-gate" in OS.get_cmdline_user_args():
		camera.size = 58.0
		camera.position = Vector3(47, 58, 37)
		camera.look_at(Vector3(3, 27, 13), Vector3.UP)
	if "--a1-shot-smith" in OS.get_cmdline_user_args():
		var p := as_vector(data.markers.smith_shop.position)
		camera.size = 27.0
		camera.position = p + Vector3(-18, 20, 18)
		camera.look_at(p + Vector3.UP * 2, Vector3.UP)


func test_walk(has_source_meshes: bool, test_route: bool) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var x: float = data.walk_x
	var z: float = data.walk_z[0]
	var mask := 21 if has_source_meshes else 1
	var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 60, z), Vector3(x, -200, z), mask))
	if ground.is_empty():
		push_error("A1 起点无地面碰撞")
		get_tree().quit(1)
		return
	var walker := make_walker(ground.position, mask)
	var ticks := 0
	var sampled := 0
	var max_error := 0.0
	var air_ticks := 0
	var max_air_ticks := 0
	for target: float in [data.walk_z[1], data.walk_z[0]]:
		var direction := signf(target - walker.position.z)
		var leg_ticks := 0
		while absf(target - walker.position.z) > 0.15 and leg_ticks < 900:
			await get_tree().physics_frame
			var dt := 1.0 / Engine.physics_ticks_per_second
			walker.velocity.z = direction * minf(WALK_SPEED, absf(target - walker.position.z) / dt)
			walker.velocity.y = -2.0 if walker.is_on_floor() else walker.velocity.y - 9.8 * dt
			walker.move_and_slide()
			var feet := walker.position
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.18, feet - Vector3.UP * 3, mask))
			if hit.is_empty():
				push_error("A1 路线中途丢失碰撞")
				get_tree().quit(1)
				return
			var floor_error := absf(feet.y - hit.position.y)
			max_error = maxf(max_error, floor_error)
			ticks += 1
			leg_ticks += 1
			if walker.is_on_floor():
				sampled += 1
				air_ticks = 0
			else:
				air_ticks += 1
				max_air_ticks = maxi(max_air_ticks, air_ticks)
		if absf(target - walker.position.z) > 0.15:
			push_error("A1 角色未抵达路线终点")
			get_tree().quit(1)
			return
	print("A1 terrain walk: ", ticks, " ticks, ", sampled, " grounded, max floor error ", max_error, " m, longest air gap ", max_air_ticks, " ticks")
	walker.queue_free()
	var structures_ok := true
	if has_source_meshes:
		var smith_ok := verify_smith_floor()
		var route_ok := true
		if test_route:
			route_ok = await verify_smith_route(29)
		var bridge_walk_ok := await verify_bridge_walk()
		structures_ok = smith_ok and route_ok and verify_gate_opening() and verify_bridge_collision() and bridge_walk_ok
	get_tree().quit(0 if structures_ok and max_error <= FEET_TOLERANCE and float(max_air_ticks) / Engine.physics_ticks_per_second <= MAX_AIR_TIME else 1)
