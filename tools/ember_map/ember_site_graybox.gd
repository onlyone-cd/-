extends Node3D

const TerrainPreview := preload("res://terrain3d_preview.gd")
const EmberGround := preload("res://ember_ground.gd")
const SourceScenery := preload("res://source_scenery.gd")
const SIZE := 500.0
const SPEED := 5.5
const MINE := Vector2(100, 230)
const HUNT := Vector2(220, 340)
const TOWER := Vector2(400, 200)
const SMITH := Vector2(160, 240)
const START := Vector2(179, 138)
const SITE_MODELS := {
	"1": ["gate", Vector2(210, 172), 0.0, 0.54, 0.20],
	"2": ["smith_shop", Vector2(137, 240), 90.0, 0.78],
	"3": ["teress_warehouse01", Vector2(110, 253), 180.0, 0.82, 0.18],
	"4": ["teress_tent_02", Vector2(182, 283), 0.0, 0.94, 0.10],
	"5": ["ingen_house_k05", Vector2(256, 209), -90.0, 0.92, 0.16],
	"6": ["teress_house_09", Vector2(287, 216), 180.0, 0.93, 0.20],
	"7": ["rengot_cavern_k01", Vector2(91, 232), 90.0, 0.65, 0.15],
	"8": ["teress_watchtower_01", Vector2(414, 184.5), 0.0, 1.0],
}
const WALL_SECTIONS := [
	[Vector2(128, 172), Vector2(205, 172)],
	[Vector2(215, 172), Vector2(311, 172)],
	[Vector2(128, 172), Vector2(92, 197)],
	[Vector2(92, 197), Vector2(92, 213)],
	[Vector2(92, 248), Vector2(92, 270)],
	[Vector2(92, 270), Vector2(123, 300)],
	[Vector2(123, 300), Vector2(170, 313)],
	[Vector2(170, 313), Vector2(287, 313)],
	[Vector2(287, 313), Vector2(329, 294)],
	[Vector2(329, 294), Vector2(337, 281)],
	[Vector2(311, 172), Vector2(311, 246)],
	[Vector2(311, 246), Vector2(327, 254)],
]
const WALL_MODEL := "grandwall_gate_01_wall"
const WALL_COLLISION_SPAN := 26.0
const GATE_GRADE := Rect2(190, 151, 36, 46)
const GROUND_DIR := "res://../../.local/raiderz_conversion/ember_ground"
const PATHS := [
	START, Vector2(210, 150), Vector2(210, 200), Vector2(170, 250), SMITH,
	Vector2(151, 243.12), Vector2(143, 243.12), Vector2(151, 243.12),
	SMITH, Vector2(170, 250), Vector2(210, 200),
	Vector2(160, 200), Vector2(120, 220), Vector2(110, 239), Vector2(110, 243),
	Vector2(110, 239), Vector2(120, 220), MINE, Vector2(120, 220),
	Vector2(160, 200), Vector2(210, 200), Vector2(170, 250), Vector2(185, 267),
	Vector2(184, 278), Vector2(185, 267), Vector2(250, 290), Vector2(330, 270),
	Vector2(360, 240), TOWER, Vector2(410, 195), Vector2(414, 189),
]

var camera := Camera3D.new()
var player := CharacterBody3D.new()
var avatar := MeshInstance3D.new()
var ember_ground_material: ShaderMaterial
var road_mask: Image
var source_scenery := SourceScenery.new()
var test_path: Array = []
var waypoint := 0
var frames := 0
var airborne := 0
var max_gap := 0.0
var traveled := 0.0
var render_times: Array[float] = []
var last_render_usec := 0
var yaw := PI
var pitch := 0.38
var overview := false
var ground_body: StaticBody3D
var test_active := false
var capturing := false
var source_checks_ok := false
var wall_count := 0
var landscape_count := 0


func _ready() -> void:
	var layout: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://site_layout.json"))
	if not layout is Dictionary:
		push_error("烬石新址布局缺失，请使用灰盒启动器")
		get_tree().quit(1)
		return
	road_mask = draw_road_mask(layout.roads)
	add_child(camera)
	camera.current = true
	camera.far = 850.0
	if DisplayServer.get_name() != "headless":
		ember_ground_material = EmberGround.new().build(ProjectSettings.globalize_path(GROUND_DIR),
			road_mask, Vector4(0, 0, 501, 501), SIZE, MINE, HUNT, SMITH, draw_city_paving(layout))
		if ember_ground_material == null:
			get_tree().quit(1)
			return
	if not TerrainPreview.new().mount(self):
		get_tree().quit(1)
		return
	build_ground_collision()
	build_lighting()
	if not source_scenery.load_site_buildings():
		get_tree().quit(1)
		return
	for model: Array in SITE_MODELS.values():
		if not source_scenery.collisions.has(model[0]):
			push_error("烬石新址缺原碰撞：" + model[0])
			get_tree().quit(1)
			return
	for record: Array in layout.buildings:
		if not SITE_MODELS.has(record[0]):
			push_error("烬石新址建筑未绑定源模型：" + record[1])
			get_tree().quit(1)
			return
		var model: Array = SITE_MODELS[record[0]]
		source_scenery.place(self, model[0], site_transform(model))
		add_label(record[1], plan_point(record[3]), 4.0 if record[0] != "8" else 9.0)
	build_city_walls()
	build_markers(layout)
	if DisplayServer.get_name() != "headless":
		if not source_scenery.load_site_landscape():
			push_error("烬石缺少已转换树木、灌木或岩体")
			get_tree().quit(1)
			return
		build_landscape(layout)
	build_player()
	if has_node("SampleModels"):
		mount_sample_models()
	var args := OS.get_cmdline_user_args()
	if "--test-site" in args:
		test_active = true
		test_path = PATHS.slice(1)
		var reverse := PATHS.duplicate()
		reverse.reverse()
		test_path.append_array(reverse.slice(1))
	elif "--site-shots" in args:
		capturing = true
		capture_sites.call_deferred()
	else:
		var label := Label.new()
		label.text = "烬石边城 · 新址灰盒\nWASD 行走　右键拖动镜头　Tab 俯视"
		label.position = Vector2(18, 16)
		label.add_theme_constant_override("outline_size", 5)
		var ui := CanvasLayer.new()
		add_child(ui)
		ui.add_child(label)
	update_camera()


func plan_point(value: Array) -> Vector2:
	return Vector2(value[0], value[1])


func mount_sample_models() -> void:
	var samples := get_node("SampleModels")
	for model: Node3D in samples.get_children():
		var point := Vector2(model.position.x, model.position.z)
		var base_offset := 4.02 * model.scale.y if model.name == "MedievalGatehouse" else 0.0
		model.position.y = on_ground(point).y + base_offset - 0.26
		if model is MeshInstance3D:
			model.create_trimesh_collision()
		else:
			for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
				mesh.create_trimesh_collision()
		print("EMBER SAMPLE ", model.name, " position=", model.position)


func site_transform(model: Array) -> Transform3D:
	var basis := Basis(Vector3.UP, deg_to_rad(model[2])).scaled(Vector3.ONE * model[3])
	var origin := on_ground(model[1])
	if model.size() > 4:
		origin.y -= model[4]
	return Transform3D(basis, origin)


func source_hit(model: Array, from: Vector3, to: Vector3) -> Dictionary:
	var pose := site_transform(model)
	var query := PhysicsRayQueryParameters3D.create(pose * from, pose * to)
	query.exclude = [player.get_rid()]
	query.hit_back_faces = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit.collider.get_meta("source_model", "") == model[0]:
		return hit
	return {}


func check_source_collision() -> bool:
	var gate: Array = SITE_MODELS["1"]
	var opening := Vector3(0, 1.8, -12.5)
	var left := source_hit(gate, opening, opening + Vector3.LEFT * 16)
	var right := source_hit(gate, opening, opening + Vector3.RIGHT * 16)
	var top := source_hit(gate, opening, opening + Vector3.UP * 17)
	var width: float = left.position.distance_to(right.position) if not left.is_empty() and not right.is_empty() else 0.0
	var height := 0.0
	if not top.is_empty():
		var ceiling: Vector3 = top.position
		height = ceiling.y - on_ground(Vector2(ceiling.x, ceiling.z)).y
	var smith := source_hit(SITE_MODELS["2"], Vector3(6, 1.5, 15), Vector3(6, 1.5, -4))
	var porch_wall := source_hit(SITE_MODELS["2"], Vector3(-4, 1.5, 15), Vector3(-4, 1.5, -4))
	var tower := source_hit(SITE_MODELS["8"], Vector3(0, 1.5, 10), Vector3(0, 1.5, 0))
	var gate_pose := site_transform(gate)
	var support_gap := -INF
	for x: float in [-10.0, -5.0, 5.0, 10.0]:
		for z: float in [-32.0, -12.5, 4.0, 13.0, 23.0, 33.0]:
			var support := gate_pose * Vector3(x, 0, z)
			support_gap = maxf(support_gap, support.y - on_ground(Vector2(support.x, support.z)).y)
	var wall_ok := check_wall_front()
	var warehouse_ok := not source_hit(SITE_MODELS["3"], Vector3(0, 1.6, 16), Vector3(0, 1.6, 0)).is_empty()
	var ok := width > 0.7 and height > 1.8 and not smith.is_empty() \
		and not porch_wall.is_empty() and not tower.is_empty() and support_gap <= 0.02 and wall_ok and warehouse_ok
	print("EMBER SITE SOURCE COLLISION ", "PASS" if ok else "FAIL",
		" gate_clear_width=", snappedf(width, 0.01), " gate_clear_height=", snappedf(height, 0.01),
		" smith_side=", not smith.is_empty(), " smith_back=", not porch_wall.is_empty(),
		" tower_base=", not tower.is_empty(), " gate_support_gap=", snappedf(support_gap, 0.001),
		" wall=", wall_ok, " wall_sections=", wall_count, " warehouse=", warehouse_ok)
	return ok


func check_wall_front() -> bool:
	var excluded: Array[RID] = [player.get_rid()]
	for body: StaticBody3D in get_tree().get_nodes_in_group("source_prop_collision"):
		if body.get_meta("source_model", "") != WALL_MODEL:
			excluded.append(body.get_rid())
	for x in range(130, 310):
		if x > 204 and x < 216:
			continue
		var center := on_ground(Vector2(x, 172))
		var ray := PhysicsRayQueryParameters3D.create(center + Vector3(0, 1.4, -6), center + Vector3(0, 1.4, 6))
		ray.exclude = excluded
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or hit.collider.get_meta("source_model", "") != WALL_MODEL:
			print("EMBER SITE WALL GAP x=", x)
			return false
	for section: Array in WALL_SECTIONS.slice(2):
		var axis: Vector2 = section[1] - section[0]
		var perpendicular := axis.orthogonal().normalized()
		for fraction: float in [0.13, 0.37, 0.63, 0.87]:
			var p: Vector2 = section[0] + axis * fraction
			var center := on_ground(p) + Vector3.UP * 1.4
			var side := Vector3(perpendicular.x, 0, perpendicular.y) * 6.0
			var ray := PhysicsRayQueryParameters3D.create(center - side, center + side)
			ray.exclude = excluded
			var hit := get_world_3d().direct_space_state.intersect_ray(ray)
			if hit.is_empty() or hit.collider.get_meta("source_model", "") != WALL_MODEL:
				print("EMBER SITE WALL GAP point=", p)
				return false
	return true


func draw_road_mask(roads: Array) -> Image:
	var image := Image.create_empty(501, 501, false, Image.FORMAT_L8)
	for route: Array in roads:
		for index in range(1, route.size()):
			var a := plan_point(route[index - 1])
			var b := plan_point(route[index])
			var first := Vector2i((a.min(b) - Vector2.ONE * 8.0).floor().clamp(Vector2.ZERO, Vector2.ONE * SIZE))
			var last := Vector2i((a.max(b) + Vector2.ONE * 8.0).ceil().clamp(Vector2.ZERO, Vector2.ONE * SIZE))
			for z in range(first.y, last.y + 1):
				for x in range(first.x, last.x + 1):
					var p := Vector2(x, z)
					var distance := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
					var weight := 1.0 - smoothstep(2.4, 5.7, distance)
					if weight > image.get_pixel(x, z).r:
						image.set_pixel(x, z, Color(weight, 0, 0))
	return image


func draw_city_paving(layout: Dictionary) -> Image:
	var image := Image.create_empty(501, 501, false, Image.FORMAT_RGB8)
	var street: Array = layout.roads[2]
	var stone := [Rect2(221, 174, 25, 22), Rect2(200, 158, 20, 43), Rect2(145, 229, 27, 21)]
	var yards := [Rect2(100, 227, 51, 37), Rect2(161, 250, 41, 44), Rect2(242, 193, 50, 35)]
	var gravel := [Rect2(112, 211, 43, 17), Rect2(220, 194, 80, 11), Rect2(195, 269, 25, 13)]
	for z in range(151, 300):
		for x in range(94, 307):
			var p := Vector2(x, z)
			var coverage := surface_patch(p, stone)
			for index in range(1, street.size() - 1):
				var a := plan_point(street[index - 1])
				var b := plan_point(street[index])
				if index == 1:
					a = a.lerp(b, 0.18)
				var offset := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
				var edge := 3.5 + 0.6 * sin((p.x + p.y) * 0.3)
				coverage = maxf(coverage, 1.0 - smoothstep(edge, edge + 2.7, offset))
			image.set_pixel(x, z, Color(coverage, surface_patch(p, yards), surface_patch(p, gravel)))
	return image


func surface_patch(point: Vector2, regions: Array) -> float:
	var distance := INF
	for region: Rect2 in regions:
		distance = minf(distance, point.distance_to(point.clamp(region.position, region.end)))
	var edge := 4.0 + sin(point.x * 0.29 + point.y * 0.17)
	return 1.0 - smoothstep(0.0, edge, distance)


func road_sample(_point: Vector2) -> Vector2:
	# 路面跟随缓坡；灰盒高程以地理方向为约束。
	return Vector2.ZERO


func natural_height(point: Vector2) -> float:
	var ridge := 27.0 * exp(-point.distance_squared_to(Vector2(155, -28)) / 18500.0)
	var north_rock := Vector2((point.x - 125.0) / 108.0, (point.y - 32.0) / 56.0)
	ridge += 30.0 * exp(-north_rock.length_squared())
	var east_spur := Vector2((point.x - 443.0) / 85.0, (point.y - 64.0) / 57.0)
	ridge += 16.0 * exp(-east_spur.length_squared())
	var valley := 9.0 * exp(-point.distance_squared_to(HUNT) / 11000.0)
	var shoulder := 14.0 * exp(-point.distance_squared_to(Vector2(432, 164)) / 8000.0)
	var forest_rise := 12.0 * exp(-pow((point.y - 497.0) / 59.0, 2.0)) * (0.8 + 0.2 * sin(point.x / 45.0))
	return 20.0 + ridge - valley + shoulder + forest_rise + 0.65 * sin(point.x * 0.022) * cos(point.y * 0.019)


func terrain_height(point: Vector2, _road: Vector2) -> float:
	var edge := point.clamp(GATE_GRADE.position, GATE_GRADE.end)
	var blend := 1.0 - smoothstep(0.0, 18.0, point.distance_to(edge))
	return lerpf(natural_height(point), natural_height(Vector2(210, 172)), blend)


func on_ground(point: Vector2) -> Vector3:
	return Vector3(point.x, terrain_height(point, Vector2.ZERO), point.y)


func build_ground_collision() -> void:
	var heights := PackedFloat32Array()
	heights.resize(501 * 501)
	for z in range(501):
		for x in range(501):
			heights[z * 501 + x] = terrain_height(Vector2(x, z), Vector2.ZERO)
	var map := HeightMapShape3D.new()
	map.map_width = 501
	map.map_depth = 501
	map.map_data = heights
	ground_body = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = map
	ground_body.add_child(shape)
	add_child(ground_body)
	ground_body.position = Vector3(250.0, 0.0, 250.0)


func build_player() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	player.add_child(shape)
	player.floor_snap_length = 0.5
	player.floor_constant_speed = true
	add_child(player)
	player.position = on_ground(START) + Vector3.UP * 0.05
	var body := CapsuleMesh.new()
	body.radius = 0.33
	body.height = 1.8
	avatar.mesh = body
	avatar.material_override = material(Color("#66533e"))
	avatar.position.y = 0.9
	player.add_child(avatar)


func build_lighting() -> void:
	var world_environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("#728990")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("#d9e2e5")
	settings.ambient_light_energy = 0.62
	world_environment.environment = settings
	add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-49, 31, 0)
	sun.shadow_enabled = true
	add_child(sun)


func material(color: Color) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = 0.92
	return result


func place_box(center: Vector3, size: Vector3, color: Color, solid := true) -> void:
	var mesh := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = size
	mesh.mesh = cube
	mesh.material_override = material(color)
	add_child(mesh)
	mesh.position = center
	if solid:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = size
		shape.shape = bounds
		body.add_child(shape)
		mesh.add_child(body)


func build_markers(layout: Dictionary) -> void:
	for npc: Array in layout.npcs:
		var point := plan_point(npc[1])
		place_box(on_ground(point) + Vector3.UP * 0.9, Vector3(0.65, 1.8, 0.65), Color("#70a7a1"), false)
		add_label(npc[0], point, 2.65)
	for candidate: Array in layout.hunts:
		add_label(candidate[0] + "活动区", plan_point(candidate[1]), 1.7)
	for prop: Array in layout.props:
		var point := plan_point(prop[2])
		var kinds := {"A": "teress_lantern_k01", "B": "rengot_firewood_k01",
			"C": "rengot_fence_k01", "E": "ingen_street_stall_wood1"}
		if kinds.has(prop[0]):
			source_scenery.place(self, kinds[prop[0]], site_transform([kinds[prop[0]], point, 0.0, 1.0, 0.10]))
		else:
			add_label(prop[1], point, 1.6)


func build_city_walls() -> void:
	for section: Array in WALL_SECTIONS:
		var start: Vector2 = section[0]
		var end: Vector2 = section[1]
		var axis := end - start
		var count := ceili(axis.length() / 7.8)
		var length := axis.length() / count
		var yaw_degrees := -rad_to_deg(axis.angle())
		for index in range(count):
			var at := start.lerp(end, (index + 0.5) / count)
			# 按近地碰撞的实测有效宽度拼接，末端保留小重叠。
			var pose := site_transform([WALL_MODEL, at, yaw_degrees, (length + 0.40) / WALL_COLLISION_SPAN, 0.19])
			source_scenery.place(self, WALL_MODEL, pose)
			wall_count += 1


func build_landscape(layout: Dictionary) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 618047
	for z in range(10, 500, 14):
		for x in range(10, 500, 14):
			var p := Vector2(x + random.randf_range(-5, 5), z + random.randf_range(-5, 5))
			var rock_band := p.y < 75.0 and (p.x < 255.0 or p.x > 380.0)
			var forest := p.y > 400.0 + 33.0 * sin(p.x / 53.0) or (p.x < 74.0 and p.y > 210.0)
			var outer := (p.x > 352.0 and p.y > 220.0) or (p.y > 323.0 and p.x < 355.0)
			if rock_band and random.randf() < 0.39:
				place_landscape(SourceScenery.ROCK, p, random.randf_range(2.4, 6.2), random, layout)
			elif forest and random.randf() < 0.78:
				place_landscape(SourceScenery.TREES[0], p, random.randf_range(16.0, 27.0), random, layout)
			elif outer and random.randf() < 0.19:
				place_landscape("article_bush01", p, random.randf_range(0.95, 1.9), random, layout)
	for p: Vector2 in [Vector2(152, 187), Vector2(230, 231), Vector2(104, 189), Vector2(165, 296),
			Vector2(273, 270), Vector2(293, 189), Vector2(348, 225), Vector2(373, 279),
			Vector2(88, 157), Vector2(333, 161), Vector2(364, 171)]:
		place_landscape(SourceScenery.TREES[1], p, random.randf_range(17.0, 22.0), random, layout)
	for p: Vector2 in [Vector2(108, 263), Vector2(119, 260), Vector2(130, 260), Vector2(174, 291),
			Vector2(179, 291), Vector2(195, 286), Vector2(246, 223), Vector2(251, 225)]:
		place_landscape("rengot_firewood_k01", p, random.randf_range(0.9, 1.4), random, layout, 1.7)
	for p: Vector2 in [Vector2(149, 181), Vector2(162, 181), Vector2(172, 178), Vector2(265, 183),
			Vector2(273, 180), Vector2(305, 227), Vector2(305, 236), Vector2(299, 251),
			Vector2(126, 282), Vector2(136, 289), Vector2(155, 297), Vector2(248, 304), Vector2(268, 305)]:
		place_landscape("article_bush01", p, random.randf_range(1.0, 2.1), random, layout, 4.0)
	print("EMBER SITE LANDSCAPE objects=", landscape_count)


func place_landscape(kind: String, point: Vector2, scale: float,
		random: RandomNumberGenerator, layout: Dictionary, clearance := 9.0) -> void:
	for road: Array in layout.roads:
		for index in range(1, road.size()):
			if point.distance_to(Geometry2D.get_closest_point_to_segment(point,
					plan_point(road[index - 1]), plan_point(road[index]))) < clearance:
				return
	for index in range(1, PATHS.size()):
		if point.distance_to(Geometry2D.get_closest_point_to_segment(point, PATHS[index - 1], PATHS[index])) < clearance:
			return
	for edge: Array in WALL_SECTIONS:
		if point.distance_to(Geometry2D.get_closest_point_to_segment(point, edge[0], edge[1])) < 5.0:
			return
	for record: Array in layout.buildings:
		for b: Array in record[2]:
			var bounds := Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1]).grow(4.0)
			if bounds.has_point(point):
				return
	var pose := site_transform([kind, point, random.randf_range(0, 360), scale, 0.18])
	# 远处树林是背景，近处沿用已转换的模型碰撞。
	source_scenery.place(self, kind, pose, point.y > 386.0 or point.y < 80.0)
	landscape_count += 1


func add_label(caption: String, point: Vector2, height: float) -> void:
	var label := Label3D.new()
	label.text = caption
	var face := SystemFont.new()
	face.font_names = PackedStringArray(["Microsoft YaHei UI", "Segoe UI"])
	label.font = face
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 29
	label.pixel_size = 0.039
	label.add_to_group("site_labels")
	add_child(label)
	label.position = on_ground(point) + Vector3.UP * height


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		yaw -= event.relative.x * 0.006
		pitch = clampf(pitch + event.relative.y * 0.006, 0.08, 1.2)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		overview = not overview


func _process(_delta: float) -> void:
	update_camera()
	if test_active and DisplayServer.get_name() != "headless" and frames > 8:
		var now := Time.get_ticks_usec()
		if last_render_usec > 0:
			render_times.append((now - last_render_usec) / 1000.0)
		last_render_usec = now


func update_camera() -> void:
	if overview:
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 515.0
		camera.position = Vector3(250, 480, 250)
		camera.look_at(Vector3(250, 0, 250), Vector3.FORWARD)
		return
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	var focus := player.position + Vector3.UP * 1.6
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * 5.0
	var query := PhysicsRayQueryParameters3D.create(focus, focus + offset)
	query.exclude = [player.get_rid()]
	var obstruction := get_world_3d().direct_space_state.intersect_ray(query)
	camera.position = focus + offset
	if not obstruction.is_empty():
		camera.position = obstruction.position - offset.normalized() * 0.25
	camera.look_at(focus)


func _physics_process(delta: float) -> void:
	if capturing:
		return
	var before := player.position
	var flat := Vector2(before.x, before.z)
	var motion := Vector2.ZERO
	if test_active:
		if waypoint >= test_path.size() or frames >= 26000:
			finish_walk()
			return
		var remaining: Vector2 = test_path[waypoint] - flat
		if remaining.length() < 0.12:
			waypoint += 1
		motion = remaining.limit_length(SPEED * delta) / delta
		frames += 1
		if frames == 8:
			source_checks_ok = check_source_collision()
		if motion.length() > 1.0:
			yaw = lerp_angle(yaw, atan2(-motion.x, -motion.y), minf(1.0, 6.0 * delta))
	else:
		var keys := Vector2(int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
			int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W)))
		motion = keys.normalized().rotated(-yaw) * SPEED
	if not Rect2(0.7, 0.7, SIZE - 1.4, SIZE - 1.4).has_point(flat + motion * delta):
		motion = Vector2.ZERO
	player.velocity.x = motion.x
	player.velocity.z = motion.y
	player.velocity.y = -0.4 if player.is_on_floor() else player.velocity.y - 24.0 * delta
	player.move_and_slide()
	if test_active and frames > 8:
		traveled += Vector2(player.position.x - before.x, player.position.z - before.z).length()
		airborne += int(not player.is_on_floor())
		var terrain := get_node("EmberTerrain3D")
		var height: float = terrain.data.get_surface_height(player.position)
		max_gap = maxf(max_gap, absf(player.position.y - height))


func finish_walk() -> void:
	var intended := 0.0
	for index in range(1, PATHS.size()):
		intended += PATHS[index - 1].distance_to(PATHS[index]) * 2.0
	var passed := source_checks_ok and waypoint == test_path.size() and airborne == 0 \
		and max_gap <= 0.18 and absf(traveled - intended) < 6.0
	render_times.sort()
	var p95 := 0.0 if render_times.is_empty() else render_times[floori((render_times.size() - 1) * 0.95)]
	print("EMBER SITE GRAYBOX ", "PASS" if passed else "FAIL", " waypoints=", waypoint, "/", test_path.size(),
		" distance=", snappedf(traveled, 0.1), " floorless=", airborne, " visual_gap=", snappedf(max_gap, 0.001),
		" frame_p95_ms=", snappedf(p95, 0.01), " position=", player.position)
	get_tree().quit(0 if passed else 1)


func capture_sites() -> void:
	var output := ProjectSettings.globalize_path("res://../../.local/ember_map/site_enclosure")
	DirAccess.make_dir_recursive_absolute(output)
	for label: Label3D in get_tree().get_nodes_in_group("site_labels"):
		label.hide()
	var views := [["overview", START, PI], ["gate", Vector2(210, 141), PI],
		["gate_base", Vector2(210, 163), PI], ["street", Vector2(211, 190), 2.60],
		["smith", Vector2(162, 243.12), PI * 0.5], ["warehouse", Vector2(110, 237), PI],
		["yard", Vector2(189, 266), PI], ["shops", Vector2(230, 191), -2.03],
		["mine", Vector2(110, 226), PI * 0.5], ["tower", Vector2(373, 227), -0.8],
		["south_exit", Vector2(269, 285), -1.32], ["north_ridge", Vector2(182, 135), 0.0],
		["forest_edge", Vector2(272, 338), PI]]
	if has_node("SampleModels"):
		output = ProjectSettings.globalize_path("res://../../.local/ember_map/site_samples")
		DirAccess.make_dir_recursive_absolute(output)
		views = [["overview", START, PI], ["gatehouse", Vector2(249, 145), 0.0],
			["house", Vector2(214, 247), -PI * 0.5]]
	var ok := true
	for view: Array in views:
		overview = view[0] == "overview"
		player.position = on_ground(view[1]) + Vector3.UP * 0.03
		yaw = view[2]
		pitch = 0.18 if view[0] in ["north_ridge", "forest_edge"] else 0.38
		for frame in range(15):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		ok = get_viewport().get_texture().get_image().save_png(output.path_join(view[0] + ".png")) == OK and ok
	print("EMBER SITE SHOTS ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)
