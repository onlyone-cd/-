extends Node3D

const FIELD_ID := "F_9001_01"
const LAYOUT_VERSION := "reed_hunt_1"
const FIGHT_Z := -82.0
const START_Z := 24.0
const COLUMNS_EACH_SIDE := 20
const ROWS := 25

const ROWS_PER_FRAME := 5
var scenery_stage := 0
var next_row := 0
var ground_surface: SurfaceTool
var scenery_random := RandomNumberGenerator.new()

static func contains(terrain: Dictionary, point: Vector3) -> bool:
	var seam := float(terrain.z_offset)
	return point.z < seam and point.z >= south_edge(terrain) \
		and absf(point.x - float(terrain.walk_x)) <= COLUMNS_EACH_SIDE * float(terrain.step_x)


static func south_edge(terrain: Dictionary) -> float:
	return float(terrain.z_offset) - ROWS * float(terrain.step_z)


func build_collision(terrain: Dictionary) -> void:
	var surface := new_ground_surface()
	add_ground_rows(surface, terrain, 0, ROWS, false)
	finish_ground(surface, false)
	build_boundaries(terrain)
	add_city_ramp(false)


func advance_scenery(terrain: Dictionary) -> bool:
	# 各阶段只在一帧内推进一次。途中离开时随场景树释放未完成数据。
	match scenery_stage:
		0:
			if ground_surface == null:
				ground_surface = new_ground_surface()
			var end := mini(next_row + ROWS_PER_FRAME, ROWS)
			add_ground_rows(ground_surface, terrain, next_row, end, true)
			next_row = end
			if next_row == ROWS:
				scenery_stage += 1
		1:
			finish_ground(ground_surface, true)
			ground_surface = null
			scenery_random.seed = 73831
			scenery_stage += 1
		2:
			add_rocks(terrain)
			scenery_stage += 1
		3:
			add_reeds(terrain)
			add_marker(terrain)
			scenery_stage += 1
	return scenery_stage == 4


func new_ground_surface() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface


func add_ground_rows(surface: SurfaceTool, terrain: Dictionary, start: int, end: int, visuals: bool,
		columns := COLUMNS_EACH_SIDE) -> void:
	add_ground_cells(surface, terrain, Rect2i(-columns, start, columns * 2, end - start), visuals)


func add_ground_cells(surface: SurfaceTool, terrain: Dictionary, cells: Rect2i, visuals: bool) -> void:
	for row in range(cells.position.y, cells.end.y):
		for column in range(cells.position.x, cells.end.x):
			for grid: Vector2i in [Vector2i(column, row), Vector2i(column, row + 1), Vector2i(column + 1, row),
					Vector2i(column + 1, row), Vector2i(column, row + 1), Vector2i(column + 1, row + 1)]:
				var point := ground_vertex(terrain, grid.x, grid.y)
				if visuals:
					surface.set_color(ground_color(terrain, point))
					surface.set_uv(Vector2(point.x, point.z) / 4.0)
				surface.add_vertex(point)


func ground_color(terrain: Dictionary, point: Vector3) -> Color:
	var road := 1.0 - smoothstep(1.9, 4.0, absf(point.x - float(terrain.walk_x)))
	var moss := Color("47564b").lerp(Color("788168"), 0.5 + 0.5 * sin(point.x * 0.7 + point.z * 0.37))
	return moss.lerp(Color("9f8b69"), road)


func finish_ground(surface: SurfaceTool, visuals: bool, collision := true) -> void:
	surface.generate_normals()
	surface.index()
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = surface.commit()
	if visuals:
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.roughness = 1.0
		var grass_path := "res://hunt_textures/field_grass.png"
		var path_path := "res://hunt_textures/field_path.png"
		floor_mesh.material_override = material
		if ResourceLoader.exists(grass_path) and ResourceLoader.exists(path_path):
			var detail := Shader.new()
			detail.code = """shader_type spatial;
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
void fragment() {
	float road = smoothstep(0.30, 0.58, COLOR.r);
	vec3 soil = texture(path, UV * 1.3).rgb;
	vec3 meadow = texture(grass, UV).rgb;
	ALBEDO = mix(meadow, soil, road);
	ROUGHNESS = 0.94;
}
"""
			var ground := ShaderMaterial.new()
			ground.shader = detail
			ground.set_shader_parameter("grass", load(grass_path))
			ground.set_shader_parameter("path", load(path_path))
			floor_mesh.material_override = ground
	floor_mesh.visible = visuals
	add_child(floor_mesh)
	if collision:
		floor_mesh.create_trimesh_collision()


func ground_vertex(terrain: Dictionary, offset: int, row: int) -> Vector3:
	var start_column := roundi((float(terrain.walk_x) - float(terrain.x_offset)) / float(terrain.step_x))
	var column := start_column + offset
	var x := float(terrain.x_offset) + column * float(terrain.step_x)
	var z := float(terrain.z_offset) - row * float(terrain.step_z)
	var seam_y := float(terrain.heights[column])
	var shoulders := smoothstep(2.5, 10.0, absf(x - float(terrain.walk_x)))
	var hill := 1.25 * sin(x * 0.25 + z * 0.19) + cos(x * 0.51 - z * 0.09)
	var height := lerpf(seam_y, 23.0 + shoulders * hill, smoothstep(0.0, 7.0, row))
	return Vector3(x, height, z)


func build_boundaries(terrain: Dictionary) -> void:
	var left := ground_vertex(terrain, -COLUMNS_EACH_SIDE, ROWS)
	var right := ground_vertex(terrain, COLUMNS_EACH_SIDE, ROWS)
	var seam := float(terrain.z_offset)
	var length := seam - left.z
	var edges := [
		[Vector3(left.x, 23.0, left.z + length / 2.0), Vector3(0.25, 12.0, length)],
		[Vector3(right.x, 23.0, right.z + length / 2.0), Vector3(0.25, 12.0, length)],
	]
	if not terrain.has("plains"):
		edges.append([Vector3((left.x + right.x) / 2.0, 23.0, left.z), Vector3(right.x - left.x, 12.0, 0.25)])
	for edge: Array in edges:
		add_boundary(edge[0], edge[1])


func add_boundary(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = size
	var collider := CollisionShape3D.new()
	collider.shape = box
	body.position = center
	body.add_child(collider)
	add_child(body)


func add_city_ramp(visuals: bool) -> void:
	# 工坊返程的原石阶单向易卡。铺一条贴住上下走面的窄连坡。
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for segment in [
		[Vector2(29.25, 23.108), Vector2(29.65, 23.125)],
		[Vector2(29.65, 23.125), Vector2(31.05, 22.8)],
	]:
		var north: Vector2 = segment[0]
		var south: Vector2 = segment[1]
		var a := Vector3(1.32, north.y, north.x)
		var b := Vector3(2.68, north.y, north.x)
		var c := Vector3(1.32, south.y, south.x)
		var d := Vector3(2.68, south.y, south.x)
		for point: Vector3 in [a, b, c, b, d, c]:
			surface.add_vertex(point)
	surface.generate_normals()
	var ramp := MeshInstance3D.new()
	ramp.mesh = surface.commit()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("777063")
	material.roughness = 1.0
	ramp.material_override = material
	ramp.visible = visuals
	add_child(ramp)
	ramp.create_trimesh_collision()


func add_rocks(terrain: Dictionary) -> void:
	var stone := SphereMesh.new()
	stone.radial_segments = 7
	stone.rings = 4
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("696e66")
	if ResourceLoader.exists("res://hunt_textures/field_stone.png"):
		material.albedo_texture = load("res://hunt_textures/field_stone.png") as Texture2D
		material.albedo_color = Color.WHITE
	stone.material = material
	var random := scenery_random
	var open_path := terrain.has("plains")
	var instances := make_instances(stone, COLUMNS_EACH_SIDE + 1 + 70 - (5 if open_path else 0))
	var instance := 0
	for column in range(-COLUMNS_EACH_SIDE, COLUMNS_EACH_SIDE + 1, 2):
		var size := Vector3(4.0, random.randf_range(3.0, 6.5), random.randf_range(2.0, 4.0))
		var basis := Basis(Vector3.UP, random.randf_range(-0.4, 0.4)).scaled_local(size)
		if open_path and absi(column) <= 4:
			continue
		instances.set_instance_transform(instance, Transform3D(basis, ground_vertex(terrain, column, ROWS - 1)))
		instance += 1
	for index in range(70):
		var column := random.randi_range(4, COLUMNS_EACH_SIDE - 1) * (-1 if index % 2 == 0 else 1)
		var row := random.randi_range(2, ROWS - 1)
		var size := random.randf_range(0.35, 1.6)
		var basis := Basis(Vector3.UP, random.randf_range(0.0, TAU)).scaled_local(Vector3(size * 1.6, size * 0.8, size))
		instances.set_instance_transform(instance, Transform3D(basis, ground_vertex(terrain, column, row)))
		instance += 1
	mount_instances(instances)


func add_reeds(terrain: Dictionary) -> void:
	var reed := CylinderMesh.new()
	reed.top_radius = 0.025
	reed.bottom_radius = 0.07
	reed.radial_segments = 5
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("a7a36b")
	reed.material = material
	var random := scenery_random
	var instances := make_instances(reed, 120)
	for index in range(instances.instance_count):
		var column := random.randi_range(3, 12) * (-1 if index % 2 == 0 else 1)
		var row := random.randi_range(2, ROWS - 1)
		var size := random.randf_range(0.22, 0.7)
		var point := ground_vertex(terrain, column, row) + Vector3(
			random.randf_range(-0.65, 0.65), size * 0.55, random.randf_range(-0.6, 0.6))
		var basis := Basis(Vector3.BACK, random.randf_range(-0.21, 0.21)).scaled_local(Vector3(1.0, size, 1.0))
		instances.set_instance_transform(index, Transform3D(basis, point))
	mount_instances(instances)


func make_instances(mesh: Mesh, count: int) -> MultiMesh:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh
	instances.instance_count = count
	return instances


func mount_instances(instances: MultiMesh) -> void:
	var display := MultiMeshInstance3D.new()
	display.multimesh = instances
	add_child(display)


func add_marker(terrain: Dictionary) -> void:
	var marker := Label3D.new()
	marker.text = "芦石猎场"
	marker.position = ground_vertex(terrain, -2, 2) + Vector3.UP * 2.0
	marker.font_size = 42
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.modulate = Color("efdcac")
	add_child(marker)
