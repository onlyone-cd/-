extends RefCounted

const SUBDIVISIONS := 5
const GRID := 20
const ATLAS_CELLS := [Vector2(2, 1), Vector2(2, 0), Vector2(6, 0), Vector2(5, 0)]
var mesh: ArrayMesh
var pending: Array[Dictionary] = []
var clumps_mounted := 0
var repeat_checks := 0
var stable := true
var sample_signatures := {}


func prepare() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in [Vector3.RIGHT, Vector3.BACK]:
		var edge: Vector3 = axis * 0.41
		var tip := Vector3.UP * 0.52
		var corners := [-edge, edge, edge + tip, -edge + tip]
		var uvs := [Vector2(0.007, 0.993), Vector2(0.993, 0.993), Vector2(0.993, 0.007), Vector2(0.007, 0.007)]
		for corner in [0, 1, 2, 0, 2, 3]:
			var uv: Vector2 = uvs[corner]
			surface.set_uv(uv)
			surface.set_uv2(Vector2(0, 1.0 - uv.y))
			surface.add_vertex(corners[corner])
	surface.generate_normals()
	mesh = surface.commit()


func enqueue(parent: Node3D, chunk: Vector2i) -> void:
	for z in range(SUBDIVISIONS):
		for x in range(SUBDIVISIONS):
			pending.append({"parent": parent, "tile": chunk * SUBDIVISIONS + Vector2i(x, z)})


func advance(world: Node3D, focus: Vector2) -> void:
	var side: float = world.CELL / SUBDIVISIONS
	var limit: Vector2 = world.ember_grass_material.get_shader_parameter("fade_distance")
	var best := -1
	var distance := INF
	for index in range(pending.size() - 1, -1, -1):
		var item := pending[index]
		if not is_instance_valid(item.parent) or item.parent.is_queued_for_deletion():
			pending.remove_at(index)
			if best >= 0:
				best -= 1
			continue
		var center := (Vector2(item.tile) + Vector2.ONE * 0.5) * side
		var offset := (focus - center).abs()
		var nearest := (offset - Vector2.ONE * side * 0.5).max(Vector2.ZERO).length()
		if nearest < limit.y + 6.0 and offset.length_squared() < distance:
			distance = offset.length_squared()
			best = index
	if best >= 0:
		var item := pending.pop_at(best) as Dictionary
		mount_tile(world, item.parent, item.tile, side)


func mount_tile(world: Node3D, parent: Node3D, tile: Vector2i, side: float) -> void:
	var terrain := world.get_node("EmberTerrain3D")
	var mask_origin := Vector2(world.road_mask_bounds.x, world.road_mask_bounds.y)
	var origin := Vector2(tile) * side
	var transforms: Array[Transform3D] = []
	var variants: Array[Color] = []
	for z in range(GRID):
		for x in range(GRID):
			var cell := tile * GRID + Vector2i(x, z)
			var seed := posmod(cell.x * 73856093 ^ cell.y * 19349663, 2147483647)
			var random := RandomNumberGenerator.new()
			random.seed = seed
			var point := origin + (Vector2(x, z) + Vector2(random.randf(), random.randf())) * (side / GRID)
			var road: float = world.road_mask_image.get_pixelv(Vector2i(point - mask_origin)).r
			if road > 0.19 or world.meadow_excluded(point):
				continue
			var patch := smoothstep(-0.49, 0.48, world.meadow_noise.get_noise_2dv(point))
			if random.randf() > lerpf(0.49, 0.98, patch):
				continue
			var ground := Vector3(point.x, 0.0, point.y)
			var normal: Vector3 = terrain.data.get_normal(ground)
			if not normal.is_finite() or normal.y < 0.78:
				continue
			ground.y = terrain.data.get_height(ground) - 0.07
			if not ground.is_finite():
				continue
			var tall := random.randf() < patch * 0.33
			var height := random.randf_range(0.70, 1.44) if tall else random.randf_range(0.37, 0.74)
			var width := random.randf_range(0.95, 1.53)
			var basis := Basis(Vector3.UP, random.randf() * TAU).scaled_local(Vector3(width, height, width))
			transforms.append(Transform3D(basis, ground - Vector3(origin.x, 0, origin.y)))
			var cell_uv: Vector2 = ATLAS_CELLS[random.randi_range(0, 1) if tall else random.randi_range(2, 3)]
			variants.append(Color(cell_uv.x / 8.0, cell_uv.y / 2.0, random.randf(), 1.0 if tall else 0.0))
	if transforms.is_empty():
		return
	if not world.test_route.is_empty():
		var signature := hash([transforms, variants])
		if sample_signatures.has(tile):
			repeat_checks += 1
			stable = stable and sample_signatures[tile] == signature
		else:
			sample_signatures[tile] = signature
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.mesh = mesh
	instances.instance_count = transforms.size()
	for index in range(transforms.size()):
		instances.set_instance_transform(index, transforms[index])
		instances.set_instance_custom_data(index, variants[index])
	instances.custom_aabb = instances.get_aabb().grow(0.4)
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = instances
	batch.position = Vector3(origin.x, 0, origin.y)
	batch.material_override = world.ember_grass_material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.visibility_range_end = 65.0
	parent.add_child(batch)
	clumps_mounted += transforms.size()
